/**
 * Local NSE Proxy Server
 * 
 * Fetches live data from NSE India APIs, bypassing CORS for Flutter web.
 * Handles NSE's cookie-based authentication automatically.
 * 
 * Usage:  node proxy/server.js
 * Runs on: http://localhost:8080
 * 
 * Endpoints:
 *   GET /api/indices          → Live index data (NIFTY 50, BANK, IT, etc.)
 *   GET /api/stocks?index=X   → Live stock prices for an index
 *   GET /api/advanceDecline   → Advance/Decline numbers
 *   GET /api/ohlc?symbol=X&days=90 → Historical OHLC data
 *   GET /api/quote?symbol=X   → Single stock quote/detail
 */

const http = require("http");
const https = require("https");
const url = require("url");

const PORT = 8080;
let nseCookies = "";
let cookieExpiry = 0;

// ─── NSE Cookie Management ───
// NSE requires cookies from the main page before API calls work
async function refreshCookies() {
    if (Date.now() < cookieExpiry && nseCookies) return;

    return new Promise((resolve, reject) => {
        const req = https.get(
            "https://www.nseindia.com",
            {
                headers: {
                    "User-Agent":
                        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                    Accept:
                        "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                    "Accept-Language": "en-US,en;q=0.9",
                    "Accept-Encoding": "identity",
                },
            },
            (res) => {
                const cookies = res.headers["set-cookie"];
                if (cookies) {
                    nseCookies = cookies.map((c) => c.split(";")[0]).join("; ");
                    cookieExpiry = Date.now() + 90000; // 90 seconds
                    console.log("[NSE] Cookies refreshed");
                }
                res.resume(); // drain the response
                res.on("end", resolve);
            }
        );
        req.on("error", (e) => {
            console.error("[NSE] Cookie refresh failed:", e.message);
            reject(e);
        });
        req.setTimeout(10000, () => {
            req.destroy();
            reject(new Error("Cookie timeout"));
        });
    });
}

// ─── Fetch from NSE with cookies ───
function fetchNSE(apiPath) {
    return new Promise(async (resolve, reject) => {
        try {
            await refreshCookies();
        } catch (e) {
            return reject(e);
        }

        const req = https.get(
            `https://www.nseindia.com${apiPath}`,
            {
                headers: {
                    "User-Agent":
                        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                    Accept: "application/json",
                    "Accept-Language": "en-US,en;q=0.9",
                    "Accept-Encoding": "identity",
                    Cookie: nseCookies,
                    Referer: "https://www.nseindia.com/",
                },
            },
            (res) => {
                let data = "";
                res.on("data", (chunk) => (data += chunk));
                res.on("end", () => {
                    try {
                        resolve(JSON.parse(data));
                    } catch (e) {
                        // If we got HTML instead of JSON, cookies may be stale
                        nseCookies = "";
                        cookieExpiry = 0;
                        reject(new Error("Invalid JSON from NSE — cookie may have expired"));
                    }
                });
            }
        );

        req.on("error", reject);
        req.setTimeout(15000, () => {
            req.destroy();
            reject(new Error("NSE request timeout"));
        });
    });
}

// ─── Helpers ───

function istNow() {
    return new Date().toLocaleString("en-IN", { timeZone: "Asia/Kolkata" });
}

function istISO() {
    // Return ISO string adjusted to IST for display
    const now = new Date();
    const ist = new Date(now.getTime() + 5.5 * 60 * 60 * 1000);
    return ist.toISOString().replace("Z", "+05:30");
}

// ─── API Handlers ───

async function handleIndices(res) {
    try {
        const data = await fetchNSE("/api/allIndices");
        const targetIndices = [
            "NIFTY 50", "NIFTY BANK", "NIFTY IT", "NIFTY MIDCAP 50", "NIFTY NEXT 50",
        ];

        const indices = (data.data || [])
            .filter((i) => targetIndices.includes(i.index))
            .map((i) => ({
                name: i.index,
                lastPrice: i.last || 0,
                change: parseFloat((i.variation || 0).toFixed(2)),
                pctChange: parseFloat((i.percentChange || 0).toFixed(2)),
                updatedAt: istISO(),
            }));

        sendJSON(res, { indices });
    } catch (e) {
        sendError(res, e.message);
    }
}

async function handleStocks(res, indexName) {
    const urlMap = {
        "NIFTY 50": "/api/equity-stockIndices?index=NIFTY%2050",
        "NIFTY BANK": "/api/equity-stockIndices?index=NIFTY%20BANK",
        "NIFTY IT": "/api/equity-stockIndices?index=NIFTY%20IT",
        "NIFTY MIDCAP 50": "/api/equity-stockIndices?index=NIFTY%20MIDCAP%2050",
        "NIFTY NEXT 50": "/api/equity-stockIndices?index=NIFTY%20NEXT%2050",
    };

    try {
        const data = await fetchNSE(urlMap[indexName] || urlMap["NIFTY 50"]);
        const stocks = (data.data || [])
            .filter((s) => s.symbol && s.symbol !== indexName)
            .map((s) => ({
                symbol: s.symbol,
                name: s.meta?.companyName || s.symbol,
                open: s.open || 0,
                high: s.dayHigh || 0,
                low: s.dayLow || 0,
                prevClose: s.previousClose || 0,
                lastPrice: s.lastPrice || 0,
                pctChange: parseFloat((s.pChange || 0).toFixed(2)),
                volume: s.totalTradedVolume || 0,
                series: s.series || "EQ",
            }));

        // Also extract advance/decline from this data
        const advanceDecline = data.advance
            ? {
                advance: data.advance.advances || 0,
                decline: data.advance.declines || 0,
                unchanged: data.advance.unchanged || 0,
            }
            : null;

        sendJSON(res, { stocks, advanceDecline });
    } catch (e) {
        sendError(res, e.message);
    }
}

async function handleAdvanceDecline(res) {
    try {
        // Fetch pre-open data from NSE pre-open market API
        let preOpen = { advances: 0, declines: 0, unchanged: 0 };
        try {
            const preOpenData = await fetchNSE("/api/market-data-pre-open?key=NIFTY");
            const preOpenList = preOpenData.data || [];
            let adv = 0, dec = 0, unc = 0;
            for (const item of preOpenList) {
                const chg = item.metadata?.pChange || 0;
                if (chg > 0) adv++;
                else if (chg < 0) dec++;
                else unc++;
            }
            preOpen = { advances: adv, declines: dec, unchanged: unc };
        } catch (_) { }

        // Fetch regular market A/D from equity index API
        const data = await fetchNSE("/api/equity-stockIndices?index=NIFTY%2050");
        const ad = data.advance || {};

        sendJSON(res, {
            preOpenAdvance: preOpen.advances,
            preOpenDecline: preOpen.declines,
            preOpenUnchanged: preOpen.unchanged,
            marketAdvance: ad.advances || 0,
            marketDecline: ad.declines || 0,
            unchanged: ad.unchanged || 0,
            updatedAt: istISO(),
        });
    } catch (e) {
        sendError(res, e.message);
    }
}

async function handleOHLC(res, symbol, days) {
    try {
        const to = new Date();
        const from = new Date();
        from.setDate(from.getDate() - (days || 365));

        const fmt = (d) =>
            `${String(d.getDate()).padStart(2, "0")}-${String(d.getMonth() + 1).padStart(2, "0")}-${d.getFullYear()}`;

        const apiPath =
            `/api/historical/cm/equity?symbol=${encodeURIComponent(symbol)}` +
            `&series=[%22EQ%22]&from=${fmt(from)}&to=${fmt(to)}`;

        const data = await fetchNSE(apiPath);
        const ohlc = (data.data || []).map((d) => ({
            date: d.CH_TIMESTAMP || d.mTIMESTAMP,
            open: d.CH_OPENING_PRICE || 0,
            high: d.CH_TRADE_HIGH_PRICE || 0,
            low: d.CH_TRADE_LOW_PRICE || 0,
            close: d.CH_CLOSING_PRICE || 0,
            volume: d.CH_TOT_TRADED_QTY || 0,
        }));

        // Sort ascending by date
        ohlc.sort((a, b) => new Date(a.date) - new Date(b.date));

        sendJSON(res, { ohlc, symbol, days });
    } catch (e) {
        sendError(res, e.message);
    }
}

async function handleQuote(res, symbol) {
    try {
        const data = await fetchNSE(
            `/api/quote-equity?symbol=${encodeURIComponent(symbol)}`
        );

        const info = data.info || {};
        const priceInfo = data.priceInfo || {};
        const securityInfo = data.securityInfo || {};

        sendJSON(res, {
            symbol: info.symbol || symbol,
            name: info.companyName || symbol,
            sector: info.industry || "N/A",
            week52High: securityInfo.week52High || priceInfo.weekHighLow?.max || 0,
            week52Low: securityInfo.week52Low || priceInfo.weekHighLow?.min || 0,
            todayOpen: priceInfo.open || 0,
            todayHigh: priceInfo.intraDayHighLow?.max || 0,
            todayLow: priceInfo.intraDayHighLow?.min || 0,
            currentPrice: priceInfo.lastPrice || 0,
            prevClose: priceInfo.previousClose || 0,
            pe: securityInfo.pdSymbolPe || 0,
            sectorPe: securityInfo.pdSectorPe || 0,
            change: priceInfo.change || 0,
            pctChange: priceInfo.pChange || 0,
        });
    } catch (e) {
        sendError(res, e.message);
    }
}

// ─── Response Helpers ───

function sendJSON(res, data) {
    res.writeHead(200, {
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "GET, OPTIONS",
        "Access-Control-Allow-Headers": "Content-Type",
    });
    res.end(JSON.stringify(data));
}

function sendError(res, message) {
    res.writeHead(500, {
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": "*",
    });
    res.end(JSON.stringify({ error: message }));
}

// ─── HTTP Server ───

const server = http.createServer(async (req, res) => {
    // Handle CORS preflight
    if (req.method === "OPTIONS") {
        res.writeHead(204, {
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Methods": "GET, OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type",
        });
        return res.end();
    }

    const parsed = url.parse(req.url, true);
    const path = parsed.pathname;
    const query = parsed.query;

    console.log(`[${new Date().toLocaleTimeString()}] ${path}`, query);

    switch (path) {
        case "/api/indices":
            return handleIndices(res);
        case "/api/stocks":
            return handleStocks(res, query.index || "NIFTY 50");
        case "/api/advanceDecline":
            return handleAdvanceDecline(res);
        case "/api/ohlc":
            return handleOHLC(res, query.symbol, parseInt(query.days || "365"));
        case "/api/quote":
            return handleQuote(res, query.symbol);
        case "/health":
            return sendJSON(res, { status: "ok", cookies: !!nseCookies });
        default:
            res.writeHead(404);
            return res.end("Not found");
    }
});

server.listen(PORT, () => {
    console.log(`\n🚀 NSE Proxy running at http://localhost:${PORT}`);
    console.log(`\nEndpoints:`);
    console.log(`  GET /api/indices            → Live index values`);
    console.log(`  GET /api/stocks?index=X     → Stocks for an index`);
    console.log(`  GET /api/advanceDecline     → Advance/Decline data`);
    console.log(`  GET /api/ohlc?symbol=X&days=365  → Historical OHLC`);
    console.log(`  GET /api/quote?symbol=X     → Stock quote/detail`);
    console.log(`  GET /health                 → Health check\n`);
});
