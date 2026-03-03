import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/watchlist.dart';

/// Provider for the Stocks dashboard watchlists.
///
/// Manages exactly 3 watchlists with limits:
/// - Max 20 stocks per watchlist
/// - Max 60 stocks total across all 3 watchlists
/// - Only the selected stocks will have data pulled from Zerodha
///
/// **Common watchlists**: All users share the same watchlists.
/// Only admin can modify. Regular users get read-only access.
class StocksWatchlistProvider extends ChangeNotifier {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final _uuid = const Uuid();
  bool _loaded = false;

  static const String _localKey = 'stocks_watchlists_data';

  /// Exactly 3 watchlists
  final List<Watchlist> _watchlists = [];

  List<Watchlist> get watchlists => _watchlists;

  /// Max stocks per individual watchlist
  static const int maxPerWatchlist = 20;

  /// Max stocks across all 3 watchlists combined
  static const int maxTotal = 60;

  /// Total stocks currently across all watchlists
  int get totalStockCount =>
      _watchlists.fold<int>(0, (total, w) => total + w.stockSymbols.length);

  /// All selected stock symbols (de-duplicated)
  List<String> get allSelectedSymbols {
    final set = <String>{};
    for (final w in _watchlists) {
      set.addAll(w.stockSymbols);
    }
    return set.toList();
  }

  StocksWatchlistProvider() {
    _loadWatchlists();
  }

  /// Common watchlists collection — shared across all users
  CollectionReference<Map<String, dynamic>> get _collection =>
      _db.collection('common_watchlists');

  /// Check if current user is admin
  bool get _isAdmin {
    final email = _auth.currentUser?.email?.toLowerCase() ?? '';
    return email == 'meekarthik143@gmail.com';
  }

  // ─── LOAD ─────────────────────────────────────────────────────────────

  Future<void> _loadWatchlists() async {
    if (_loaded) return;

    // Try Firebase first, fall back to local
    bool loadedFromFirebase = false;
    try {
      final snapshot = await _collection.orderBy('name').get();
      if (snapshot.docs.isNotEmpty) {
        _watchlists.clear();
        for (var doc in snapshot.docs) {
          _watchlists.add(Watchlist.fromMap(doc.data()));
        }
        loadedFromFirebase = true;
      }
    } catch (e) {
      print('[StocksWatchlist] Firebase load failed: $e');
    }

    // If Firebase didn't provide data, load from SharedPreferences
    if (!loadedFromFirebase) {
      await _loadFromLocal();
    }

    // Ensure exactly 3 watchlists always exist
    while (_watchlists.length < 3) {
      final idx = _watchlists.length + 1;
      final wl = Watchlist(
        id: _uuid.v4(),
        name: 'Watchlist $idx',
        stockSymbols: [],
        createdAt: DateTime.now(),
      );
      _watchlists.add(wl);
    }

    _loaded = true;
    notifyListeners();

    // Persist initial state (saves the 3 empty watchlists if first run)
    if (_isAdmin) {
      _saveAll();
    }
  }

  // ─── LOCAL PERSISTENCE (SharedPreferences) ────────────────────────────

  Future<void> _loadFromLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_localKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final List<dynamic> list = jsonDecode(jsonStr);
        _watchlists.clear();
        for (final item in list) {
          _watchlists.add(Watchlist.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    } catch (e) {
      print('[StocksWatchlist] Local load failed: $e');
    }
  }

  Future<void> _saveToLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _watchlists.map((w) => w.toMap()).toList();
      await prefs.setString(_localKey, jsonEncode(list));
    } catch (e) {
      print('[StocksWatchlist] Local save failed: $e');
    }
  }

  // ─── FIREBASE PERSISTENCE ─────────────────────────────────────────────

  Future<void> _saveToFirestore(Watchlist watchlist) async {
    if (!_isAdmin) return; // Only admin can write
    try {
      await _collection.doc(watchlist.id).set(watchlist.toMap());
    } catch (_) {}
  }

  // ─── SAVE ALL ─────────────────────────────────────────────────────────

  void _saveAll() {
    _saveToLocal();
    if (_isAdmin) {
      for (final wl in _watchlists) {
        _saveToFirestore(wl);
      }
    }
  }

  /// Save a single watchlist to both local and Firebase
  void _saveWatchlist(Watchlist wl) {
    _saveToLocal();
    _saveToFirestore(wl);
  }

  // ─── PUBLIC API ───────────────────────────────────────────────────────

  /// Reload watchlists when user logs in
  Future<void> reload() async {
    _loaded = false;
    _watchlists.clear();
    await _loadWatchlists();
  }

  /// Rename a watchlist (admin only)
  void renameWatchlist(int index, String newName) {
    if (!_isAdmin) return;
    if (index < 0 || index >= _watchlists.length) return;
    _watchlists[index].name = newName;
    _saveWatchlist(_watchlists[index]);
    notifyListeners();
  }

  /// Add a stock to a watchlist (admin only).
  /// Returns null on success or an error message on failure.
  String? addStock(int watchlistIndex, String symbol) {
    if (!_isAdmin) return 'Only admin can modify watchlists';

    if (watchlistIndex < 0 || watchlistIndex >= _watchlists.length) {
      return 'Invalid watchlist';
    }

    final wl = _watchlists[watchlistIndex];

    if (wl.stockSymbols.contains(symbol)) {
      return '$symbol is already in ${wl.name}';
    }

    if (wl.stockSymbols.length >= maxPerWatchlist) {
      return '${wl.name} already has $maxPerWatchlist stocks (max limit)';
    }

    if (totalStockCount >= maxTotal) {
      return 'Total stocks across all watchlists is $maxTotal (max limit)';
    }

    wl.stockSymbols.add(symbol);
    _saveWatchlist(wl);
    notifyListeners();
    return null; // success
  }

  /// Remove a stock from a watchlist (admin only)
  void removeStock(int watchlistIndex, String symbol) {
    if (!_isAdmin) return;
    if (watchlistIndex < 0 || watchlistIndex >= _watchlists.length) return;
    _watchlists[watchlistIndex].stockSymbols.remove(symbol);
    _saveWatchlist(_watchlists[watchlistIndex]);
    notifyListeners();
  }
}
