/**
 * Cloudflare Worker — Zerodha Kite API Proxy
 * Bypasses CORS restrictions for the Money Machine AI web app.
 *
 * Routes (matching Flutter zerodha_kite_service.dart proxy calls):
 *   POST /kiteSessionToken             → api.kite.trade/session/token
 *   GET  /kiteQuote?i=NSE:RELIANCE     → api.kite.trade/quote?i=...
 *   GET  /kiteInstruments?exchange=NFO → api.kite.trade/instruments/NFO
 *   GET  /kiteHistorical?token=...     → api.kite.trade/instruments/historical/...
 *   GET  /health                       → health check
 */

const KITE_BASE = "https://api.kite.trade";

function corsHeaders() {
    return {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
        "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Kite-Version",
        "Access-Control-Max-Age": "86400",
    };
}

function jsonResponse(data, status = 200) {
    return new Response(JSON.stringify(data), {
        status,
        headers: { "Content-Type": "application/json", ...corsHeaders() },
    });
}

export default {
    async fetch(request) {
        const url = new URL(request.url);
        const path = url.pathname;

        // Handle CORS preflight
        if (request.method === "OPTIONS") {
            return new Response(null, { status: 204, headers: corsHeaders() });
        }

        try {
            // ─── Health check ───────────────────────────────────────
            if (path === "/" || path === "/health") {
                return jsonResponse({ status: "ok", service: "kite-proxy" });
            }

            // ─── POST /kiteSessionToken ──────────────────────────────
            // Flutter sends JSON body: { api_key, request_token, checksum }
            if (path === "/kiteSessionToken" && request.method === "POST") {
                const body = await request.json();
                const formData = new URLSearchParams();
                formData.set("api_key", body.api_key || "");
                formData.set("request_token", body.request_token || "");
                formData.set("checksum", body.checksum || "");

                const resp = await fetch(`${KITE_BASE}/session/token`, {
                    method: "POST",
                    headers: {
                        "X-Kite-Version": "3",
                        "Content-Type": "application/x-www-form-urlencoded",
                    },
                    body: formData.toString(),
                });

                const text = await resp.text();
                return new Response(text, {
                    status: resp.status,
                    headers: { "Content-Type": "application/json", ...corsHeaders() },
                });
            }

            // ─── GET /kiteQuote?i=NSE:RELIANCE&i=NSE:TCS ────────────
            if (path === "/kiteQuote") {
                const auth = request.headers.get("Authorization") || "";
                const qs = url.search; // includes the ?

                const resp = await fetch(`${KITE_BASE}/quote${qs}`, {
                    headers: { "X-Kite-Version": "3", Authorization: auth },
                });

                const text = await resp.text();
                return new Response(text, {
                    status: resp.status,
                    headers: { "Content-Type": "application/json", ...corsHeaders() },
                });
            }

            // ─── GET /kiteInstruments?exchange=NFO ──────────────────
            if (path === "/kiteInstruments") {
                const auth = request.headers.get("Authorization") || "";
                const exchange = url.searchParams.get("exchange") || "NSE";

                const resp = await fetch(`${KITE_BASE}/instruments/${exchange}`, {
                    headers: { "X-Kite-Version": "3", Authorization: auth },
                });

                const text = await resp.text();
                return new Response(text, {
                    status: resp.status,
                    headers: {
                        "Content-Type": resp.headers.get("content-type") || "text/csv",
                        ...corsHeaders(),
                    },
                });
            }

            // ─── GET /kiteHistorical?token=256265&interval=day&from=...&to=... ───
            if (path === "/kiteHistorical") {
                const auth = request.headers.get("Authorization") || "";
                const token = url.searchParams.get("token");
                const interval = url.searchParams.get("interval");
                const from = url.searchParams.get("from");
                const to = url.searchParams.get("to");

                const kitePath = `/instruments/historical/${token}/${interval}?from=${encodeURIComponent(from)}&to=${encodeURIComponent(to)}`;

                const resp = await fetch(`${KITE_BASE}${kitePath}`, {
                    headers: { "X-Kite-Version": "3", Authorization: auth },
                });

                const text = await resp.text();
                return new Response(text, {
                    status: resp.status,
                    headers: { "Content-Type": "application/json", ...corsHeaders() },
                });
            }

            // ─── 404 ─────────────────────────────────────────────────
            return jsonResponse({ error: "Not found", path }, 404);

        } catch (err) {
            return jsonResponse({ error: err.message }, 500);
        }
    },
};
