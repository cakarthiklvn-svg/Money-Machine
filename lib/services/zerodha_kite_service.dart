import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/ohlc_data.dart';


/// Zerodha Kite Connect API Service
///
/// Handles authentication, live quotes, and historical data fetching.
/// Credentials are stored in SharedPreferences — enter them via the Settings UI.
///
/// Setup steps:
/// 1. Create a Kite Connect app at https://developers.kite.trade/
/// 2. Enter your API Key and API Secret in the app's Settings screen
/// 3. Click "Login to Zerodha" to authenticate
/// 4. After login, paste the request_token from the redirect URL
/// 5. Click "Generate Access Token" to complete setup
/// 6. Use "Sync Daily Data" to pull today's candles into the local DB
class ZerodhaKiteService {
  static const String _baseUrl = 'https://api.kite.trade';
  static const String _loginUrl = 'https://kite.zerodha.com/connect/login';

  /// Cloud Function proxy base URL (bypasses CORS for web)
  static const String _proxyBase = 'https://kite-proxy.karthiklvn.workers.dev';

  // SharedPreferences keys
  static const String _keyApiKey = 'kite_api_key';
  static const String _keyApiSecret = 'kite_api_secret';
  static const String _keyAccessToken = 'kite_access_token';
  static const String _keyLastSync = 'kite_last_sync';

  /// Per-user Firestore doc for Zerodha credentials: users/{uid}/config/zerodha
  static DocumentReference<Map<String, dynamic>>? get _userConfigDoc {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('config')
        .doc('zerodha');
  }

  // ─── CONFIGURATION ────────────────────────────────────────────────

  /// Check if Kite API credentials are configured
  static Future<bool> isConfigured() async {
    final apiKey = await getApiKey();
    final accessToken = await getAccessToken();
    return apiKey != null &&
        apiKey.isNotEmpty &&
        accessToken != null &&
        accessToken.isNotEmpty;
  }

  /// Save API Key — writes to both Firestore (per-user) and local
  static Future<void> setApiKey(String apiKey) async {
    final val = apiKey.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyApiKey, val);
    try {
      await _userConfigDoc?.set({'apiKey': val}, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Save API Secret — writes to both Firestore (per-user) and local
  static Future<void> setApiSecret(String apiSecret) async {
    final val = apiSecret.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyApiSecret, val);
    try {
      await _userConfigDoc?.set({'apiSecret': val}, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Save Access Token — writes to both Firestore (per-user) and local
  static Future<void> setAccessToken(String token) async {
    final val = token.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAccessToken, val);
    try {
      await _userConfigDoc?.set({'accessToken': val}, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Get stored API Key — Firestore (per-user) first, falls back to local
  static Future<String?> getApiKey() async {
    try {
      final ref = _userConfigDoc;
      if (ref != null) {
        final doc = await ref.get();
        final val = doc.data()?['apiKey'] as String?;
        if (val != null && val.isNotEmpty) return val;
      }
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyApiKey);
  }

  /// Get stored API Secret — Firestore (per-user) first, falls back to local
  static Future<String?> getApiSecret() async {
    try {
      final ref = _userConfigDoc;
      if (ref != null) {
        final doc = await ref.get();
        final val = doc.data()?['apiSecret'] as String?;
        if (val != null && val.isNotEmpty) return val;
      }
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyApiSecret);
  }

  /// Get stored Access Token — Firestore (per-user) first, falls back to local
  static Future<String?> getAccessToken() async {
    try {
      final ref = _userConfigDoc;
      if (ref != null) {
        final doc = await ref.get();
        final val = doc.data()?['accessToken'] as String?;
        if (val != null && val.isNotEmpty) return val;
      }
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAccessToken);
  }

  /// Get last sync timestamp
  static Future<String?> getLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLastSync);
  }

  /// Clear all Kite credentials (both Firestore and local)
  static Future<void> clearCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyApiKey);
    await prefs.remove(_keyApiSecret);
    await prefs.remove(_keyAccessToken);
    await prefs.remove(_keyLastSync);
    try {
      await _userConfigDoc?.delete();
    } catch (_) {}
  }

  // ─── AUTHENTICATION ───────────────────────────────────────────────

  /// Generate the Kite login URL for user authentication
  static Future<String?> generateLoginUrl() async {
    final apiKey = await getApiKey();
    if (apiKey == null || apiKey.isEmpty) return null;
    return '$_loginUrl?v=3&api_key=$apiKey';
  }

  /// Exchange request token for access token
  /// Call this after the user logs in and gets redirected with a request_token
  static Future<Map<String, dynamic>> generateAccessToken(
      String requestToken) async {
    final apiKey = await getApiKey();
    final apiSecret = await getApiSecret();

    if (apiKey == null || apiSecret == null) {
      return {'success': false, 'error': 'API Key or Secret not configured'};
    }

    try {
      // Compute checksum: SHA-256 of (api_key + request_token + api_secret)
      final checksumInput = '$apiKey$requestToken$apiSecret';
      final response = await http.post(
        Uri.parse('$_proxyBase/kiteSessionToken'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'api_key': apiKey,
          'request_token': requestToken,
          'checksum': _sha256Hex(checksumInput),
        }),
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json['status'] == 'success' && json['data'] != null) {
          final accessToken = json['data']['access_token'] as String;
          await setAccessToken(accessToken);
          return {'success': true, 'access_token': accessToken};
        }
      }

      return {
        'success': false,
        'error': 'Failed to generate token: ${response.body}'
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ─── LIVE QUOTES ──────────────────────────────────────────────────

  /// Fetch live quote for a single instrument
  static Future<Map<String, dynamic>?> fetchQuote(String tradingsymbol) async {
    final quotes = await fetchQuotes(['NSE:$tradingsymbol']);
    return quotes['NSE:$tradingsymbol'];
  }

  /// Fetch live quotes for multiple instruments
  static Future<Map<String, Map<String, dynamic>>> fetchQuotes(
      List<String> instruments) async {
    final apiKey = await getApiKey();
    final accessToken = await getAccessToken();
    if (apiKey == null || accessToken == null) return {};

    try {
      final instrumentsParam = instruments.join('&i=');
      final response = await http.get(
        Uri.parse('$_proxyBase/kiteQuote?i=$instrumentsParam'),
        headers: _authHeaders(apiKey, accessToken),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json['status'] == 'success') {
          final data = json['data'] as Map<String, dynamic>;
          return data.map((key, value) =>
              MapEntry(key, Map<String, dynamic>.from(value)));
        }
      }
    } catch (_) {}

    return {};
  }

  // ─── NFO INSTRUMENTS (cached per session) ─────────────────────────────────
  /// Raw instrument rows for NFO. Fetched once and cached for 6 hours.
  static List<Map<String, String>> _nfoRows = [];
  static DateTime? _nfoCacheTime;

  /// Fetch and cache the full NFO instruments CSV from Zerodha.
  /// Parses into a list of column-name → value maps.
  static Future<List<Map<String, String>>> _loadNFOInstruments() async {
    if (_nfoRows.isNotEmpty && _nfoCacheTime != null &&
        DateTime.now().difference(_nfoCacheTime!).inHours < 6) {
      return _nfoRows;
    }
    final apiKey      = await getApiKey();
    final accessToken = await getAccessToken();
    if (apiKey == null || accessToken == null) {
      print('[ZerodhaKite] NFO load skipped — API key or token is null');
      return [];
    }

    try {
      final resp = await http.get(
        Uri.parse('$_proxyBase/kiteInstruments?exchange=NFO'),
        headers: _authHeaders(apiKey, accessToken),
      ).timeout(const Duration(seconds: 30));

      print('[ZerodhaKite] NFO instruments HTTP ${resp.statusCode}, body length=${resp.body.length}');

      if (resp.statusCode == 200) {
        final lines   = const LineSplitter().convert(resp.body);
        if (lines.length < 2) return [];
        final headers = lines[0].split(',').map((h) => h.trim()).toList();
        final rows    = <Map<String, String>>[];
        for (int i = 1; i < lines.length; i++) {
          final parts = lines[i].split(',');
          if (parts.length < headers.length) continue;
          final row = <String, String>{};
          for (int j = 0; j < headers.length; j++) {
            row[headers[j]] = parts[j].trim();
          }
          rows.add(row);
        }
        _nfoRows    = rows;
        _nfoCacheTime = DateTime.now();
        print('[ZerodhaKite] NFO instruments loaded: ${rows.length} rows, headers: $headers');
        // Log sample NIFTY option rows for debugging
        final sampleNifty = rows.where((r) => r['name'] == 'NIFTY' && (r['instrument_type'] == 'CE' || r['instrument_type'] == 'PE')).take(5).toList();
        for (final s in sampleNifty) {
          print('[ZerodhaKite] Sample NIFTY row: tradingsymbol=${s['tradingsymbol']}, expiry=${s['expiry']}, strike=${s['strike']}, type=${s['instrument_type']}, token=${s['instrument_token']}');
        }
      }
    } catch (e) {
      print('[ZerodhaKite] NFO instruments error: $e');
    }
    return _nfoRows;
  }

  // ─── NSE INSTRUMENTS (cached per session, 24h) ────────────────────────────
  /// Raw instrument rows for NSE. Fetched once and cached for 24 hours.
  static List<Map<String, String>> _nseRows = [];
  static DateTime? _nseCacheTime;

  /// Fetch and cache all NSE instruments CSV from Zerodha.
  /// Returns only EQ-series instruments (stocks, not derivatives).
  /// Each map has keys: instrument_token, tradingsymbol, name, exchange, etc.
  static Future<List<Map<String, String>>> loadNSEInstruments() async {
    if (_nseRows.isNotEmpty && _nseCacheTime != null &&
        DateTime.now().difference(_nseCacheTime!).inHours < 24) {
      return _nseRows;
    }
    final apiKey      = await getApiKey();
    final accessToken = await getAccessToken();
    if (apiKey == null || accessToken == null) {
      print('[ZerodhaKite] NSE instruments load skipped — API key or token is null');
      return [];
    }

    try {
      final resp = await http.get(
        Uri.parse('$_proxyBase/kiteInstruments?exchange=NSE'),
        headers: _authHeaders(apiKey, accessToken),
      ).timeout(const Duration(seconds: 30));

      print('[ZerodhaKite] NSE instruments HTTP ${resp.statusCode}, body length=${resp.body.length}');

      if (resp.statusCode == 200) {
        final lines   = const LineSplitter().convert(resp.body);
        if (lines.length < 2) return [];
        final headers = lines[0].split(',').map((h) => h.trim()).toList();
        final rows    = <Map<String, String>>[];
        for (int i = 1; i < lines.length; i++) {
          final parts = lines[i].split(',');
          if (parts.length < headers.length) continue;
          final row = <String, String>{};
          for (int j = 0; j < headers.length; j++) {
            row[headers[j]] = parts[j].trim();
          }
          // Only include EQ-segment stocks
          if (row['segment'] == 'NSE' &&
              (row['instrument_type'] == 'EQ' || row['instrument_type'] == '')) {
            rows.add(row);
          }
        }
        _nseRows      = rows;
        _nseCacheTime  = DateTime.now();
        print('[ZerodhaKite] NSE instruments loaded: ${rows.length} EQ stocks');
      }
    } catch (e) {
      print('[ZerodhaKite] NSE instruments error: $e');
    }
    return _nseRows;
  }

  // ─── NSE HOLIDAYS 2026 (Tuesday holidays only for weekly expiry shift) ─────
  // When a Tuesday is an NSE holiday, NIFTY weekly options expire on Monday.
  // Full list from NSE circulars — add/update yearly.
  static final Set<DateTime> _nseHolidays2026 = {
    DateTime(2026, 1, 26),  // Republic Day (Mon)
    DateTime(2026, 2, 17),  // Mahashivratri (Tue)
    DateTime(2026, 3, 3),   // Holi (Tue)
    DateTime(2026, 3, 17),  // Id-Ul-Fitr (Tue) — may shift
    DateTime(2026, 3, 30),  // Ram Navami (Mon)
    DateTime(2026, 4, 14),  // Dr. Ambedkar Jayanti / Tamil New Year (Tue)
    DateTime(2026, 5, 1),   // Maharashtra Day (Fri)
    DateTime(2026, 5, 25),  // Buddha Purnima (Mon)
    DateTime(2026, 6, 23),  // Bakrid (Tue) — may shift
    DateTime(2026, 7, 23),  // Muharram (Thu)
    DateTime(2026, 8, 15),  // Independence Day (Sat)
    DateTime(2026, 8, 18),  // Janmashtami (Tue)
    DateTime(2026, 10, 2),  // Gandhi Jayanti (Fri)
    DateTime(2026, 10, 20), // Dussehra (Tue)
    DateTime(2026, 10, 22), // Milad un-Nabi (Thu)
    DateTime(2026, 11, 9),  // Diwali-Laxmi Pujan (Mon)
    DateTime(2026, 11, 10), // Diwali-Balipratipada (Tue)
    DateTime(2026, 11, 24), // Guru Nanak Jayanti (Tue)
    DateTime(2026, 12, 25), // Christmas (Fri)
  };

  /// Check if [date] is an NSE holiday
  static bool _isNseHoliday(DateTime date) {
    return _nseHolidays2026.contains(DateTime(date.year, date.month, date.day));
  }

  /// Returns upcoming NIFTY option expiry dates.
  ///
  /// **Strategy**: Try to load real expiries from Zerodha NFO instruments CSV.
  /// If that returns fewer than 4 dates, fall back to generating upcoming
  /// Tuesdays (or Monday if that Tuesday is an NSE holiday).
  /// Always returns at least 4 dates.
  static Future<List<DateTime>> fetchNiftyOptionExpiries() async {
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // ── Try Zerodha NFO instruments first ─────────────────────────────
    final rows = await _loadNFOInstruments();
    final seen = <DateTime>{};
    for (final r in rows) {
      if (r['name'] != 'NIFTY') continue;
      final t = r['instrument_type'];
      if (t != 'CE' && t != 'PE') continue;
      final dateStr = r['expiry'] ?? '';
      if (dateStr.isEmpty) continue;
      try {
        final d = DateTime.parse(dateStr);
        if (!d.isBefore(today)) seen.add(d);
      } catch (_) {}
    }

    List<DateTime> sorted = seen.toList()..sort();
    print('[ZerodhaKite] NFO expiries from Zerodha: ${sorted.length}');

    // ── Fallback: generate upcoming Tuesdays if Zerodha < 4 ──────────
    if (sorted.length < 4) {
      print('[ZerodhaKite] Fewer than 4 expiries from NFO — generating Tuesday/Monday fallback');
      final generated = <DateTime>{...sorted};

      // Start from today, find the next 6 candidate Tuesdays
      DateTime candidate = today;
      // Move to the next Tuesday (or today if it's already Tuesday)
      while (candidate.weekday != DateTime.tuesday) {
        candidate = candidate.add(const Duration(days: 1));
      }

      for (int i = 0; i < 6 && generated.length < 4; i++) {
        // Check if this Tuesday is an NSE holiday → use Monday instead
        DateTime expiry = candidate;
        if (_isNseHoliday(candidate)) {
          expiry = candidate.subtract(const Duration(days: 1)); // Monday
        }
        // Only add if it's today or in the future
        if (!expiry.isBefore(today)) {
          generated.add(expiry);
        }
        candidate = candidate.add(const Duration(days: 7)); // next Tuesday
      }

      sorted = generated.toList()..sort();
    }

    print('[ZerodhaKite] NIFTY expiries final: ${sorted.length} — '
        '${sorted.map((d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}').toList()}');
    return sorted;
  }

  // ─── NIFTY OPTION TRADINGSYMBOL BUILDER ───────────────────────────────────
  // Zerodha uses different naming for weekly vs monthly expiries:
  //   Weekly : NIFTY{YY}{M}{DD}{strike}{CE/PE}  e.g. NIFTY2630225450CE
  //            M = 1-9 for Jan-Sep, O=Oct, N=Nov, D=Dec
  //   Monthly: NIFTY{YY}{MON}{strike}{CE/PE}    e.g. NIFTY26MAR25450CE
  //            MON = JAN, FEB, MAR, etc.

  /// Month code for weekly expiry tradingsymbol (single char/digit)
  static String _weeklyMonthCode(int month) {
    const codes = ['1','2','3','4','5','6','7','8','9','O','N','D'];
    return codes[month - 1];
  }

  /// Build the Zerodha tradingsymbol for a NIFTY option.
  /// [monthly] = true → NIFTY26MAR25450CE; false → NIFTY2630225450CE
  static String buildNiftyOptionSymbol({
    required DateTime expiry,
    required int strike,
    required String type,
    bool monthly = false,
  }) {
    final yy = (expiry.year % 100).toString().padLeft(2, '0');
    if (monthly) {
      const months = ['JAN','FEB','MAR','APR','MAY','JUN',
                       'JUL','AUG','SEP','OCT','NOV','DEC'];
      return 'NIFTY$yy${months[expiry.month - 1]}$strike$type';
    }
    final m  = _weeklyMonthCode(expiry.month);
    final dd = expiry.day.toString().padLeft(2, '0');
    return 'NIFTY$yy$m$dd$strike$type';
  }

  /// Find the exact instrument token for a NIFTY option given expiry date,
  /// strike, and type (CE/PE).
  ///
  /// Strategy:
  /// 1. Build the expected tradingsymbol and search by that (most reliable).
  /// 2. Try both weekly and monthly symbol formats.
  /// 3. Fall back to matching individual CSV fields if the above fail.
  static Future<int?> findNiftyOptionToken({
    required DateTime expiry,
    required int strike,
    required String type,
  }) async {
    final rows = await _loadNFOInstruments();
    if (rows.isEmpty) {
      print('[ZerodhaKite] findNiftyOptionToken: NFO instrument list is EMPTY');
      return null;
    }

    final expiryStr =
        '${expiry.year}-${expiry.month.toString().padLeft(2, '0')}-${expiry.day.toString().padLeft(2, '0')}';

    // ── Strategy 1: Match by tradingsymbol (try weekly first, then monthly)
    final weeklySymbol  = buildNiftyOptionSymbol(expiry: expiry, strike: strike, type: type, monthly: false);
    final monthlySymbol = buildNiftyOptionSymbol(expiry: expiry, strike: strike, type: type, monthly: true);

    print('[ZerodhaKite] findNiftyOptionToken: trying weekly=$weeklySymbol, monthly=$monthlySymbol in ${rows.length} rows');

    for (final r in rows) {
      final ts = r['tradingsymbol'] ?? '';
      if (ts == weeklySymbol || ts == monthlySymbol) {
        final token = int.tryParse(r['instrument_token'] ?? '');
        print('[ZerodhaKite] FOUND by tradingsymbol: $ts → token=$token');
        return token;
      }
    }

    // ── Strategy 2: Fall back to matching individual fields
    print('[ZerodhaKite] tradingsymbol match failed; trying field match: name=NIFTY, expiry=$expiryStr, strike=$strike, type=$type');

    // Log all distinct NIFTY expiries for debugging
    final niftyExpiries = <String>{};
    int niftyCount = 0;
    for (final r in rows) {
      if (r['name'] == 'NIFTY' && (r['instrument_type'] == 'CE' || r['instrument_type'] == 'PE')) {
        niftyCount++;
        niftyExpiries.add(r['expiry'] ?? 'null');
      }
    }
    print('[ZerodhaKite] Found $niftyCount NIFTY option rows, distinct expiries: $niftyExpiries');

    for (final r in rows) {
      if (r['name'] != 'NIFTY') continue;
      if (r['instrument_type'] != type) continue;
      if (r['expiry'] != expiryStr) continue;
      final rowStrike = (double.tryParse(r['strike'] ?? '') ?? -1).round();
      if (rowStrike == strike) {
        final token = int.tryParse(r['instrument_token'] ?? '');
        print('[ZerodhaKite] FOUND by fields: tradingsymbol=${r['tradingsymbol']} → token=$token');
        return token;
      }
    }

    // Log near-misses for debugging
    final nearMiss = rows.where((r) =>
        r['name'] == 'NIFTY' && r['instrument_type'] == type && r['expiry'] == expiryStr).take(3).toList();
    if (nearMiss.isNotEmpty) {
      print('[ZerodhaKite] Near-miss (same expiry+type): ${nearMiss.map((r) => 'strike=${r['strike']} sym=${r['tradingsymbol']}').join(', ')}');
    } else {
      // Try to find ANY NIFTY row with the same tradingsymbol prefix for even more debugging
      final prefix = 'NIFTY${(expiry.year % 100)}';
      final anyMatch = rows.where((r) => (r['tradingsymbol'] ?? '').startsWith(prefix) && r['instrument_type'] == type).take(3).toList();
      if (anyMatch.isNotEmpty) {
        print('[ZerodhaKite] Sample NIFTY$type rows starting with $prefix: ${anyMatch.map((r) => '${r['tradingsymbol']} exp=${r['expiry']} strike=${r['strike']}').join(', ')}');
      } else {
        print('[ZerodhaKite] NO NIFTY option rows found at all');
      }
    }

    return null;
  }

  /// Build tradingsymbol and fetch the live quote for a NIFTY option directly
  /// from the Zerodha Quote API (NFO exchange).
  /// Returns the last_price, or null if not found.
  static Future<double?> fetchNiftyOptionLTP({
    required DateTime expiry,
    required int strike,
    required String type,
  }) async {
    // Try weekly symbol first, then monthly
    final weeklySymbol  = buildNiftyOptionSymbol(expiry: expiry, strike: strike, type: type, monthly: false);
    final monthlySymbol = buildNiftyOptionSymbol(expiry: expiry, strike: strike, type: type, monthly: true);

    final quotes = await fetchQuotes(['NFO:$weeklySymbol', 'NFO:$monthlySymbol']);

    final wq = quotes['NFO:$weeklySymbol'];
    if (wq != null) {
      final ltp = (wq['last_price'] as num?)?.toDouble();
      if (ltp != null && ltp > 0) {
        print('[ZerodhaKite] fetchNiftyOptionLTP: $weeklySymbol → LTP=$ltp');
        return ltp;
      }
    }

    final mq = quotes['NFO:$monthlySymbol'];
    if (mq != null) {
      final ltp = (mq['last_price'] as num?)?.toDouble();
      if (ltp != null && ltp > 0) {
        print('[ZerodhaKite] fetchNiftyOptionLTP: $monthlySymbol → LTP=$ltp');
        return ltp;
      }
    }

    print('[ZerodhaKite] fetchNiftyOptionLTP: no quote for $weeklySymbol or $monthlySymbol');
    return null;
  }

  /// Fetch historical OHLC for a NIFTY option identified by expiry+strike+type.
  /// Completely independent of spot data.
  static Future<List<OhlcData>> fetchNiftyOptionHistoricalData({
    required DateTime expiry,
    required int strike,
    required String type,
    required DateTime from,
    required DateTime to,
    String interval = 'day',
  }) async {
    final token = await findNiftyOptionToken(expiry: expiry, strike: strike, type: type);
    if (token == null) {
      print('[ZerodhaKite] fetchNiftyOptionHistoricalData: token is NULL for expiry=$expiry strike=$strike type=$type — returning empty');
      return [];
    }
    print('[ZerodhaKite] fetchNiftyOptionHistoricalData: fetching historical for token=$token, interval=$interval, from=$from, to=$to');
    final data = await fetchHistoricalData(
      instrumentToken: token,
      from: from,
      to: to,
      interval: interval,
    );
    print('[ZerodhaKite] fetchNiftyOptionHistoricalData: got ${data.length} candles for token=$token');
    return data;
  }

  /// Returns true if [interval] is an intraday Zerodha interval.
  static bool _isIntraday(String interval) {
    const intraday = {'minute', '3minute', '5minute', '15minute', '30minute', '60minute'};
    return intraday.contains(interval);
  }

  /// Formats a DateTime to `YYYY-MM-DD HH:MM:SS` (required by Kite for intraday)
  /// or `YYYY-MM-DD` for daily/weekly.
  static String _fmtDate(DateTime dt, {bool intraday = false}) {
    final d =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    if (!intraday) return d;
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$d $h:$m:$s';
  }

  /// Fetch historical OHLC data for an instrument.
  ///
  /// For intraday intervals the Kite API requires full datetime strings
  /// (`YYYY-MM-DD HH:MM:SS`). This method handles that automatically.
  static Future<List<OhlcData>> fetchHistoricalData({
    required int instrumentToken,
    required DateTime from,
    required DateTime to,
    String interval = 'day',
  }) async {
    final apiKey = await getApiKey();
    final accessToken = await getAccessToken();
    if (apiKey == null || accessToken == null) return [];

    try {
      final intraday = _isIntraday(interval);

      // For intraday, anchor 'from' at market open (09:15) and 'to' at
      // market close (15:30) — or the actual current time if 'to' is today.
      DateTime fromDt = from;
      DateTime toDt   = to;
      if (intraday) {
        fromDt = DateTime(from.year, from.month, from.day, 9, 15, 0);
        final now = DateTime.now();
        final isToday = toDt.year == now.year &&
            toDt.month == now.month &&
            toDt.day == now.day;
        toDt = isToday
            ? now
            : DateTime(toDt.year, toDt.month, toDt.day, 15, 30, 0);
      }

      final fromStr = _fmtDate(fromDt, intraday: intraday);
      final toStr   = _fmtDate(toDt,   intraday: intraday);

      final response = await http.get(
        Uri.parse(
            '$_proxyBase/kiteHistorical?token=$instrumentToken&interval=$interval&from=$fromStr&to=$toStr'),
        headers: _authHeaders(apiKey, accessToken),
      ).timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json['status'] == 'success') {
          final candles = json['data']['candles'] as List<dynamic>;
          return candles.map((c) {
            final candle = c as List<dynamic>;
            return OhlcData(
              date: DateTime.parse(candle[0] as String),
              open: (candle[1] as num).toDouble(),
              high: (candle[2] as num).toDouble(),
              low: (candle[3] as num).toDouble(),
              close: (candle[4] as num).toDouble(),
              volume: (candle[5] as num).toDouble(),
            );
          }).toList();
        }
      }
    } catch (_) {}

    return [];
  }



  // ─── HELPERS ──────────────────────────────────────────────────────

  static Map<String, String> _authHeaders(String apiKey, String accessToken) {
    return {
      'X-Kite-Version': '3',
      'Authorization': 'token $apiKey:$accessToken',
    };
  }

  /// Simple SHA-256 hex digest (pure Dart, no external crypto package)
  static String _sha256Hex(String input) {
    // Use Dart's built-in SHA-256 from dart:convert + dart:typed_data
    // For production, consider using the 'crypto' package
    final bytes = utf8.encode(input);
    // Dart doesn't have a built-in SHA-256 in dart:convert, so we use
    // a minimal implementation or the crypto package.
    // Since we already have http package, let's use a simple approach:
    // The checksum will be computed server-side if we use the crypto package.
    // For now, return a placeholder — the user will need to add 'crypto' package
    // or we compute it properly.

    // Minimal SHA-256 implementation using dart's internal
    int h0 = 0x6a09e667, h1 = 0xbb67ae85, h2 = 0x3c6ef372, h3 = 0xa54ff53a;
    int h4 = 0x510e527f, h5 = 0x9b05688c, h6 = 0x1f83d9ab, h7 = 0x5be0cd19;

    final k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
      0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
      0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
      0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
      0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
      0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
      0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
      0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
      0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];

    // Pre-processing
    final msgLen = bytes.length;
    final bitLen = msgLen * 8;
    final padded = List<int>.from(bytes);
    padded.add(0x80);
    while ((padded.length % 64) != 56) {
      padded.add(0);
    }
    // Append length as 64-bit big-endian
    for (int i = 56; i >= 0; i -= 8) {
      padded.add((bitLen >> i) & 0xff);
    }

    int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;

    // Process each 512-bit block
    for (int offset = 0; offset < padded.length; offset += 64) {
      final w = List<int>.filled(64, 0);
      for (int i = 0; i < 16; i++) {
        w[i] = (padded[offset + i * 4] << 24) |
            (padded[offset + i * 4 + 1] << 16) |
            (padded[offset + i * 4 + 2] << 8) |
            padded[offset + i * 4 + 3];
      }
      for (int i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      int a = h0, b = h1, c = h2, d = h3;
      int e = h4, f = h5, g = h6, hh = h7;

      for (int i = 0; i < 64; i++) {
        final s1i = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (hh + s1i + ch + k[i] + w[i]) & 0xffffffff;
        final s0i = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0i + maj) & 0xffffffff;

        hh = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + hh) & 0xffffffff;
    }

    String hex(int v) => v.toRadixString(16).padLeft(8, '0');
    return '${hex(h0)}${hex(h1)}${hex(h2)}${hex(h3)}${hex(h4)}${hex(h5)}${hex(h6)}${hex(h7)}';
  }
}
