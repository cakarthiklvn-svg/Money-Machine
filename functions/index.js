const functions = require("firebase-functions");
const admin = require("firebase-admin");
const https = require("https");

admin.initializeApp();
const db = admin.firestore();

// ─────────────────────────────────────────────────
// HELPER: Fetch data from NSE with proper headers
// ─────────────────────────────────────────────────
function fetchFromNSE(path) {
  return new Promise((resolve, reject) => {
    const options = {
      hostname: "www.nseindia.com",
      path: path,
      method: "GET",
      headers: {
        "User-Agent":
          "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
        Accept: "application/json",
        "Accept-Language": "en-US,en;q=0.9",
        "Accept-Encoding": "identity",
        Connection: "keep-alive",
      },
    };

    const req = https.request(options, (res) => {
      let data = "";
      res.on("data", (chunk) => (data += chunk));
      res.on("end", () => {
        try {
          resolve(JSON.parse(data));
        } catch (e) {
          reject(new Error("Failed to parse NSE response"));
        }
      });
    });

    req.on("error", reject);
    req.setTimeout(10000, () => {
      req.destroy();
      reject(new Error("NSE request timeout"));
    });
    req.end();
  });
}

// ─────────────────────────────────────────────────
// FUNCTION 1: Fetch Indices Data
// Scheduled to run every 1 minute during market hours
// ─────────────────────────────────────────────────
exports.fetchIndices = functions.pubsub
  .schedule("every 1 minutes")
  .timeZone("Asia/Kolkata")
  .onRun(async (context) => {
    try {
      const data = await fetchFromNSE("/api/allIndices");
      if (!data || !data.data) {
        console.log("No index data received");
        return null;
      }

      const targetIndices = [
        "NIFTY 50",
        "NIFTY BANK",
        "NIFTY IT",
        "NIFTY MIDCAP 50",
        "NIFTY NEXT 50",
      ];

      const batch = db.batch();

      for (const index of data.data) {
        if (targetIndices.includes(index.index)) {
          const ref = db
            .collection("market_cache")
            .doc("indices")
            .collection("data")
            .doc(index.index.replace(/ /g, "_"));

          batch.set(ref, {
            name: index.index,
            lastPrice: index.last || 0,
            change: index.variation || 0,
            pctChange: index.percentChange || 0,
            updatedAt: new Date().toISOString(),
          });
        }
      }

      await batch.commit();
      console.log("Indices updated successfully");
      return null;
    } catch (error) {
      console.error("Error fetching indices:", error);
      return null;
    }
  });

// ─────────────────────────────────────────────────
// FUNCTION 2: Fetch Stocks for an Index
// Callable function
// ─────────────────────────────────────────────────
exports.fetchIndexStocks = functions.https.onCall(async (data, context) => {
  // Verify authentication
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "User must be logged in"
    );
  }

  const indexName = data.indexName || "NIFTY 50";
  const urlMap = {
    "NIFTY 50": "/api/equity-stockIndices?index=NIFTY%2050",
    "NIFTY BANK": "/api/equity-stockIndices?index=NIFTY%20BANK",
    "NIFTY IT": "/api/equity-stockIndices?index=NIFTY%20IT",
    "NIFTY MIDCAP 50": "/api/equity-stockIndices?index=NIFTY%20MIDCAP%2050",
    "NIFTY NEXT 50": "/api/equity-stockIndices?index=NIFTY%20NEXT%2050",
  };

  try {
    const nseData = await fetchFromNSE(urlMap[indexName] || urlMap["NIFTY 50"]);
    if (!nseData || !nseData.data) {
      return { stocks: [] };
    }

    const stocks = nseData.data
      .filter((s) => s.symbol)
      .map((s) => ({
        symbol: s.symbol,
        name: s.meta?.companyName || s.symbol,
        open: s.open || 0,
        high: s.dayHigh || 0,
        low: s.dayLow || 0,
        prevClose: s.previousClose || 0,
        lastPrice: s.lastPrice || 0,
        pctChange: s.pChange || 0,
        volume: s.totalTradedVolume || 0,
      }));

    // Cache in Firestore
    await db
      .collection("market_cache")
      .doc("indices")
      .collection("stocks")
      .doc(indexName.replace(/ /g, "_"))
      .set({
        stocks: stocks,
        updatedAt: new Date().toISOString(),
      });

    return { stocks };
  } catch (error) {
    console.error("Error fetching index stocks:", error);
    throw new functions.https.HttpsError("internal", "Failed to fetch stocks");
  }
});

// ─────────────────────────────────────────────────
// FUNCTION 3: Fetch Advance/Decline Data
// Scheduled every 2 minutes
// ─────────────────────────────────────────────────
exports.fetchAdvanceDecline = functions.pubsub
  .schedule("every 2 minutes")
  .timeZone("Asia/Kolkata")
  .onRun(async (context) => {
    try {
      const data = await fetchFromNSE(
        "/api/equity-stockIndices?index=NIFTY%2050"
      );

      if (!data || !data.advance) {
        console.log("No advance/decline data");
        return null;
      }

      await db
        .collection("market_cache")
        .doc("advance_decline")
        .set({
          preOpenAdvance: data.advance?.advances || 0,
          preOpenDecline: data.advance?.declines || 0,
          marketAdvance: data.advance?.advances || 0,
          marketDecline: data.advance?.declines || 0,
          unchanged: data.advance?.unchanged || 0,
          updatedAt: new Date().toISOString(),
        });

      console.log("Advance/Decline updated");
      return null;
    } catch (error) {
      console.error("Error fetching A/D:", error);
      return null;
    }
  });

// ─────────────────────────────────────────────────
// FUNCTION 4: Fetch Stock Detail
// Callable function
// ─────────────────────────────────────────────────
exports.fetchStockDetail = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "User must be logged in"
    );
  }

  const symbol = data.symbol;
  if (!symbol) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "Symbol is required"
    );
  }

  try {
    const quoteData = await fetchFromNSE(
      `/api/quote-equity?symbol=${encodeURIComponent(symbol)}`
    );

    if (!quoteData || !quoteData.priceInfo) {
      throw new functions.https.HttpsError("not-found", "Stock not found");
    }

    const info = quoteData.info || {};
    const priceInfo = quoteData.priceInfo || {};
    const securityInfo = quoteData.securityInfo || {};

    const result = {
      symbol: info.symbol || symbol,
      name: info.companyName || symbol,
      sector: info.industry || "N/A",
      week52High: securityInfo.week52High || 0,
      week52Low: securityInfo.week52Low || 0,
      todayOpen: priceInfo.open || 0,
      todayHigh: priceInfo.intraDayHighLow?.max || 0,
      todayLow: priceInfo.intraDayHighLow?.min || 0,
      currentPrice: priceInfo.lastPrice || 0,
      prevClose: priceInfo.previousClose || 0,
      pe: securityInfo.pdSymbolPe || 0,
      sectorPe: securityInfo.pdSectorPe || 0,
      change: priceInfo.change || 0,
      pctChange: priceInfo.pChange || 0,
    };

    // Cache
    await db
      .collection("market_cache")
      .doc("stock_detail")
      .collection("data")
      .doc(symbol)
      .set({
        ...result,
        updatedAt: new Date().toISOString(),
      });

    return result;
  } catch (error) {
    console.error("Error fetching stock detail:", error);
    throw new functions.https.HttpsError(
      "internal",
      "Failed to fetch stock detail"
    );
  }
});

// ─────────────────────────────────────────────────
// FUNCTION 5: Health Check
// ─────────────────────────────────────────────────
exports.healthCheck = functions.https.onRequest((req, res) => {
  res.json({
    status: "ok",
    timestamp: new Date().toISOString(),
    message: "Money Machine AI API is running",
  });
});

// ─────────────────────────────────────────────────
// ZERODHA KITE API PROXY
// Proxies requests to api.kite.trade to bypass CORS
// ─────────────────────────────────────────────────

/**
 * Helper: Make HTTPS request to Zerodha Kite API
 */
function kiteRequest(method, path, headers, postData) {
  return new Promise((resolve, reject) => {
    const options = {
      hostname: "api.kite.trade",
      path: path,
      method: method,
      headers: {
        ...headers,
        "X-Kite-Version": "3",
      },
    };

    const req = https.request(options, (res) => {
      const chunks = [];
      res.on("data", (chunk) => chunks.push(chunk));
      res.on("end", () => {
        const body = Buffer.concat(chunks).toString("utf8");
        resolve({ statusCode: res.statusCode, body, headers: res.headers });
      });
    });

    req.on("error", reject);
    req.setTimeout(30000, () => {
      req.destroy();
      reject(new Error("Kite API request timeout"));
    });

    if (postData) {
      req.write(postData);
    }
    req.end();
  });
}

/**
 * CORS headers for all proxy responses
 */
function setCorsHeaders(res) {
  res.set("Access-Control-Allow-Origin", "*");
  res.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  res.set("Access-Control-Allow-Headers", "Content-Type, Authorization, X-Kite-Version");
  res.set("Access-Control-Max-Age", "3600");
}

// ─────────────────────────────────────────────────
// PROXY 1: Exchange request token for access token
// POST /kiteProxy/session/token
// ─────────────────────────────────────────────────
exports.kiteSessionToken = functions.https.onRequest(async (req, res) => {
  setCorsHeaders(res);
  if (req.method === "OPTIONS") { res.status(204).send(""); return; }

  try {
    const { api_key, request_token, checksum } = req.body;
    const postData = `api_key=${encodeURIComponent(api_key)}&request_token=${encodeURIComponent(request_token)}&checksum=${encodeURIComponent(checksum)}`;

    const result = await kiteRequest("POST", "/session/token", {
      "Content-Type": "application/x-www-form-urlencoded",
      "Content-Length": Buffer.byteLength(postData),
    }, postData);

    res.status(result.statusCode).send(result.body);
  } catch (error) {
    console.error("kiteSessionToken error:", error);
    res.status(500).json({ status: "error", message: error.message });
  }
});

// ─────────────────────────────────────────────────
// PROXY 2: Fetch live quotes
// GET /kiteQuote?i=NSE:RELIANCE&i=NSE:TCS
// ─────────────────────────────────────────────────
exports.kiteQuote = functions.https.onRequest(async (req, res) => {
  setCorsHeaders(res);
  if (req.method === "OPTIONS") { res.status(204).send(""); return; }

  try {
    const authorization = req.headers["authorization"] || "";
    const queryString = req.url.includes("?") ? req.url.split("?")[1] : "";

    const result = await kiteRequest("GET", `/quote?${queryString}`, {
      Authorization: authorization,
    });

    res.status(result.statusCode).send(result.body);
  } catch (error) {
    console.error("kiteQuote error:", error);
    res.status(500).json({ status: "error", message: error.message });
  }
});

// ─────────────────────────────────────────────────
// PROXY 3: Fetch instruments CSV (NFO or NSE)
// GET /kiteInstruments?exchange=NFO
// ─────────────────────────────────────────────────
exports.kiteInstruments = functions
  .runWith({ timeoutSeconds: 60, memory: "256MB" })
  .https.onRequest(async (req, res) => {
    setCorsHeaders(res);
    if (req.method === "OPTIONS") { res.status(204).send(""); return; }

    try {
      const authorization = req.headers["authorization"] || "";
      const exchange = req.query.exchange || "NSE";

      const result = await kiteRequest("GET", `/instruments/${exchange}`, {
        Authorization: authorization,
      });

      res.set("Content-Type", result.headers["content-type"] || "text/csv");
      res.status(result.statusCode).send(result.body);
    } catch (error) {
      console.error("kiteInstruments error:", error);
      res.status(500).json({ status: "error", message: error.message });
    }
  });

// ─────────────────────────────────────────────────
// PROXY 4: Fetch historical OHLC data
// GET /kiteHistorical?token=256265&interval=day&from=2026-01-01&to=2026-03-01
// ─────────────────────────────────────────────────
exports.kiteHistorical = functions.https.onRequest(async (req, res) => {
  setCorsHeaders(res);
  if (req.method === "OPTIONS") { res.status(204).send(""); return; }

  try {
    const authorization = req.headers["authorization"] || "";
    const { token, interval, from, to } = req.query;

    const path = `/instruments/historical/${token}/${interval}?from=${encodeURIComponent(from)}&to=${encodeURIComponent(to)}`;

    const result = await kiteRequest("GET", path, {
      Authorization: authorization,
    });

    res.status(result.statusCode).send(result.body);
  } catch (error) {
    console.error("kiteHistorical error:", error);
    res.status(500).json({ status: "error", message: error.message });
  }
});

