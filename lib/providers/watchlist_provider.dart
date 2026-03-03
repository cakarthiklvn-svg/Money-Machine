import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/watchlist.dart';

/// Nifty watchlist provider — shared across all users.
/// Only admin can modify watchlists. All users read the same data.
class WatchlistProvider extends ChangeNotifier {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final List<Watchlist> _watchlists = [];
  final _uuid = const Uuid();
  bool _loaded = false;

  List<Watchlist> get watchlists => _watchlists;

  WatchlistProvider() {
    _loadFromFirestore();
  }

  /// Common collection for Nifty watchlists
  CollectionReference<Map<String, dynamic>> get _collection =>
      _db.collection('common_nifty_watchlists');

  /// Check if current user is admin
  bool get _isAdmin {
    final email = _auth.currentUser?.email?.toLowerCase() ?? '';
    return email == 'meekarthik143@gmail.com';
  }

  Future<void> _loadFromFirestore() async {
    if (_loaded) return;

    try {
      final snapshot = await _collection.get();
      _watchlists.clear();
      for (var doc in snapshot.docs) {
        _watchlists.add(Watchlist.fromMap(doc.data()));
      }
      _loaded = true;
    } catch (e) {
      // If Firestore fails, add a default watchlist
      if (_watchlists.isEmpty) {
        _watchlists.add(Watchlist(
          id: _uuid.v4(),
          name: 'My Watchlist',
          stockSymbols: ['RELIANCE', 'TCS', 'HDFCBANK', 'INFY', 'SBIN'],
          createdAt: DateTime.now(),
        ));
      }
    }
    notifyListeners();
  }

  Future<void> _saveToFirestore(Watchlist watchlist) async {
    if (!_isAdmin) return;
    try {
      await _collection.doc(watchlist.id).set(watchlist.toMap());
    } catch (_) {}
  }

  Future<void> _deleteFromFirestore(String id) async {
    if (!_isAdmin) return;
    try {
      await _collection.doc(id).delete();
    } catch (_) {}
  }

  /// Reload watchlists when user logs in
  Future<void> reload() async {
    _loaded = false;
    _watchlists.clear();
    await _loadFromFirestore();
  }

  void createWatchlist(String name) {
    if (!_isAdmin) return;
    final watchlist = Watchlist(
      id: _uuid.v4(),
      name: name,
      stockSymbols: [],
      createdAt: DateTime.now(),
    );
    _watchlists.add(watchlist);
    _saveToFirestore(watchlist);
    notifyListeners();
  }

  void renameWatchlist(String id, String newName) {
    if (!_isAdmin) return;
    final idx = _watchlists.indexWhere((w) => w.id == id);
    if (idx != -1) {
      _watchlists[idx].name = newName;
      _saveToFirestore(_watchlists[idx]);
      notifyListeners();
    }
  }

  void deleteWatchlist(String id) {
    if (!_isAdmin) return;
    _watchlists.removeWhere((w) => w.id == id);
    _deleteFromFirestore(id);
    notifyListeners();
  }

  void addStock(String watchlistId, String symbol) {
    if (!_isAdmin) return;
    final idx = _watchlists.indexWhere((w) => w.id == watchlistId);
    if (idx != -1 && !_watchlists[idx].stockSymbols.contains(symbol)) {
      _watchlists[idx].stockSymbols.add(symbol);
      _saveToFirestore(_watchlists[idx]);
      notifyListeners();
    }
  }

  void removeStock(String watchlistId, String symbol) {
    if (!_isAdmin) return;
    final idx = _watchlists.indexWhere((w) => w.id == watchlistId);
    if (idx != -1) {
      _watchlists[idx].stockSymbols.remove(symbol);
      _saveToFirestore(_watchlists[idx]);
      notifyListeners();
    }
  }
}
