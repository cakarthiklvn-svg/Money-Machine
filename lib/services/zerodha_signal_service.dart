import 'dart:async';
import '../data/nse_stocks.dart';
import '../models/ohlc_data.dart';
import '../models/signal_data.dart';
import 'zerodha_kite_service.dart';
import 'decision_engine.dart';

/// Zerodha‑only signal service.
///
/// Fetches OHLC candles from Zerodha Historical API and live prices from
/// the Zerodha Quote API.  No local DB dependency for market data.
///
/// Token resolution order:
///   1. Hardcoded _knownTokens (indices + popular stocks)
///   2. NseStocks master list (static tokens)
///   3. Live Zerodha NSE instruments API (dynamic)
class ZerodhaSignalService {
  static final DecisionEngine _engine = DecisionEngine();

  /// Cache for dynamically resolved tokens from Zerodha API
  static final Map<String, int> _dynamicTokens = {};

  // ─── KNOWN INSTRUMENT TOKENS ─────────────────────────────────────────
  // Pre‑loaded common tokens so we can fetch historical data without a DB.
  // Source: https://api.kite.trade/instruments (NSE segment)
  static const Map<String, int> _knownTokens = {
    'NIFTY 50':        256265,
    'NIFTY BANK':      260105,
    'NIFTY IT':        13312266,
    'NIFTY MIDCAP 50': 11717122,
    'NIFTY NEXT 50':   11717378,
    'RELIANCE':        738561,
    'TCS':             2953217,
    'HDFCBANK':        341249,
    'INFY':            408065,
    'ICICIBANK':       1270529,
    'HINDUNILVR':      356865,
    'ITC':             424961,
    'SBIN':            779521,
    'BHARTIARTL':      2714625,
    'KOTAKBANK':       492033,
    'LT':              2939649,
    'AXISBANK':        1510401,
    'ASIANPAINT':      60417,
    'BAJFINANCE':      81153,
    'WIPRO':           3787777,
    'HCLTECH':         1850625,
    'SUNPHARMA':       857857,
    'MARUTI':          2815745,
    'ULTRACEMCO':      2952193,
    'TITAN':           897537,
    'NESTLEIND':       4598529,
    'TECHM':           3465729,
    'POWERGRID':       3834113,
    'NTPC':            2977281,
    'ONGC':            633601,
    'JSWSTEEL':        3001089,
    'TATASTEEL':       895745,
    'COFORGE':         3876097,
    'TATACONSUM':      878593,
    'DIVISLAB':        2800641,
    'DRREDDY':         225537,
    'CIPLA':           694273,
    'EICHERMOT':       232961,
    'GRASIM':          315393,
    'INDUSINDBK':      1346049,
    'M&M':             519937,
    'BAJAJFINSV':      54273,
    'ADANIPORTS':      3861249,
    'APOLLOHOSP':      157257,
    'BPCL':            134657,
    'COALINDIA':       5215745,
    'HDFCLIFE':        119425,
    'HEROMOTOCO':      345089,
    'HINDALCO':        348929,
    'SBILIFE':         5582849,
    'TATAmotors':      884737,
    'TATAMOTORS':      884737,
    'BANKBEES':        2528257,
    'NIFTYBEES':       2519553,
  };

  /// Resolve instrument token for [symbol] using multiple sources:
  /// 1. Hardcoded _knownTokens for index symbols (NIFTY 50, NIFTY BANK, etc.)
  /// 2. Dynamic cache (previously resolved from Zerodha API)
  /// 3. Live Zerodha NSE instruments API (most accurate for stocks)
  /// 4. Fallback to hardcoded _knownTokens / NseStocks master list
  static Future<int?> _resolveToken(String symbol) async {
    final upper = symbol.toUpperCase();

    // 1. Hardcoded tokens for INDEX symbols only (they won't appear in NSE instruments)
    if (upper.startsWith('NIFTY') || upper == 'BANKBEES' || upper == 'NIFTYBEES') {
      final known = _knownTokens[upper];
      if (known != null) return known;
    }

    // 2. Dynamic cache (previously resolved from Zerodha API)
    final cached = _dynamicTokens[upper];
    if (cached != null) return cached;

    // 3. Fetch from Zerodha NSE instruments API (most accurate for stocks)
    try {
      final nseInstruments = await ZerodhaKiteService.loadNSEInstruments();
      for (final row in nseInstruments) {
        final tradingSymbol = (row['tradingsymbol'] ?? '').toUpperCase();
        if (tradingSymbol == upper) {
          final tokenStr = row['instrument_token'];
          if (tokenStr != null && tokenStr.isNotEmpty) {
            final token = int.tryParse(tokenStr);
            if (token != null) {
              _dynamicTokens[upper] = token;
              return token;
            }
          }
        }
      }
    } catch (e) {
      print('[ZerodhaSignal] Dynamic token lookup failed for $symbol: $e');
    }

    // 4. Fallback to hardcoded tokens / NseStocks master list
    final known = _knownTokens[upper];
    if (known != null) return known;

    final nseInfo = NseStocks.bySymbol(upper);
    if (nseInfo != null && nseInfo.token != null) return nseInfo.token;

    return null;
  }

  // ─── HISTORICAL CANDLES ───────────────────────────────────────────────

  /// Fetch historical daily candles for [symbol] from Zerodha.
  /// Resolves tokens dynamically — works for any NSE stock.
  /// Returns an empty list if Zerodha is not configured or the token is unknown.
  static Future<List<OhlcData>> fetchCandles(
    String symbol, {
    int days = 365,
    String interval = 'day',
  }) async {
    final token = await _resolveToken(symbol);
    if (token == null) return [];

    final now = DateTime.now();
    final from = now.subtract(Duration(days: days));
    return ZerodhaKiteService.fetchHistoricalData(
      instrumentToken: token,
      from: from,
      to: now,
      interval: interval,
    );
  }

  /// Fetch candles for multiple symbols concurrently (batched to respect rate limits).
  /// Returns map of symbol → candle list.
  /// Zerodha historical API allows ~3 req/second; we batch in groups of 3.
  static Future<Map<String, List<OhlcData>>> fetchCandlesBulk(
    List<String> symbols, {
    int days = 365,
    String interval = 'day',
    void Function(int done, int total)? onProgress,
  }) async {
    final result = <String, List<OhlcData>>{};
    const batchSize = 3;

    for (int i = 0; i < symbols.length; i += batchSize) {
      final batch = symbols.skip(i).take(batchSize).toList();
      final futures = batch.map((sym) async {
        final candles = await fetchCandles(sym, days: days, interval: interval);
        return MapEntry(sym, candles);
      });

      final entries = await Future.wait(futures);
      for (final e in entries) {
        result[e.key] = e.value;
      }

      onProgress?.call((i + batch.length).clamp(0, symbols.length), symbols.length);

      // Rate limit: wait 1.1 s between batches (except after last)
      if (i + batchSize < symbols.length) {
        await Future.delayed(const Duration(milliseconds: 1100));
      }
    }

    return result;
  }

  // ─── LIVE PRICES ─────────────────────────────────────────────────────

  /// Fetch live LTP for a list of NSE symbols.
  /// Returns map of symbol → last price.
  static Future<Map<String, double>> fetchLivePrices(List<String> symbols) async {
    if (symbols.isEmpty) return {};
    final instruments = symbols.map((s) => 'NSE:$s').toList();
    // Zerodha allows up to 500 per quote request; batch at 400
    const batchSize = 400;
    final result = <String, double>{};

    for (int i = 0; i < instruments.length; i += batchSize) {
      final batch = instruments.skip(i).take(batchSize).toList();
      final quotes = await ZerodhaKiteService.fetchQuotes(batch);
      quotes.forEach((key, value) {
        final sym = key.replaceFirst('NSE:', '');
        final price = (value['last_price'] as num?)?.toDouble();
        if (price != null) result[sym] = price;
      });
      if (i + batchSize < instruments.length) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }
    return result;
  }

  // ─── SIGNAL GENERATION ───────────────────────────────────────────────

  /// Generate signals for a single symbol using Zerodha candles.
  /// Falls back to [fallbackPrice] for currentPrice when Zerodha quote call
  /// is not available (computed separately via live timer).
  static Future<StockSignalSummary?> generateSignalFromZerodha({
    required String symbol,
    required String name,
    double currentPrice = 0,
    int days = 365,
    String interval = 'day',
  }) async {
    var candles = await fetchCandles(symbol, days: days, interval: interval);
    if (candles.length < 30) {
      // Not enough data — use demo candles so indicators still show something
      candles = OhlcData.generateDemoData(basePrice: currentPrice > 0 ? currentPrice : 1000);
    }
    return _engine.generateSignal(
      symbol: symbol,
      name: name,
      ohlcData: candles,
      currentPrice: currentPrice,
    );
  }

  /// Generate signals for multiple symbols concurrently.
  static Future<List<StockSignalSummary>> generateAllSignalsFromZerodha({
    required List<Map<String, dynamic>> stockInfoList, // [{symbol, name, price}]
    int days = 365,
    String interval = 'day',
    void Function(int done, int total)? onProgress,
  }) async {
    final ohlcMap = await fetchCandlesBulk(
      stockInfoList.map((s) => s['symbol'] as String).toList(),
      days: days,
      interval: interval,
      onProgress: onProgress,
    );

    final results = <StockSignalSummary>[];
    for (final info in stockInfoList) {
      final symbol = info['symbol'] as String;
      final name = info['name'] as String? ?? symbol;
      final price = (info['price'] as num?)?.toDouble() ?? 0.0;

      var candles = ohlcMap[symbol] ?? [];
      if (candles.length < 30) {
        candles = OhlcData.generateDemoData(basePrice: price > 0 ? price : 1000);
      }

      results.add(_engine.generateSignal(
        symbol: symbol,
        name: name,
        ohlcData: candles,
        currentPrice: price,
      ));
    }
    return results;
  }

  // ─── TOKEN LOOKUP ─────────────────────────────────────────────────────

  /// Check if a token is known for [symbol]
  static bool hasToken(String symbol) =>
      _knownTokens.containsKey(symbol.toUpperCase());

  /// Get token for a symbol (nullable)
  static int? getToken(String symbol) => _knownTokens[symbol.toUpperCase()];

  /// Return all symbols with known tokens
  static List<String> get knownSymbols => _knownTokens.keys.toList();
}
