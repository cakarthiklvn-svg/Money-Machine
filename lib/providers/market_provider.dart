import 'dart:async';
import 'package:flutter/material.dart';
import '../models/index_data.dart';
import '../services/zerodha_kite_service.dart';

class MarketProvider extends ChangeNotifier {
  List<IndexData> _indices = [];
  bool _isLoading = false;
  String? _error;
  String _dataSource = 'Loading...';

  // Timer for live index quotes
  Timer? _indexPriceTimer;
  bool _indexRefreshing = false;
  bool _kiteConfigured = false;

  List<IndexData> get indices => _indices;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String get dataSource => _dataSource;

  MarketProvider() {
    _init();
  }

  Future<void> _init() async {
    _isLoading = true;
    notifyListeners();

    _kiteConfigured = await ZerodhaKiteService.isConfigured();

    try {
      await refreshIndices();
    } catch (e) {
      _error = e.toString();
      _dataSource = 'Error';
    }

    _isLoading = false;
    notifyListeners();

    _startTimer();
  }

  void _startTimer() {
    _indexPriceTimer?.cancel();
    _indexPriceTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (_indexRefreshing) return;
      _indexRefreshing = true;
      await refreshIndices();
      _indexRefreshing = false;
    });
  }

  /// Reload config (called after user changes Zerodha settings)
  Future<void> reloadConfig() async {
    _kiteConfigured = await ZerodhaKiteService.isConfigured();
    await refreshIndices();
    _startTimer();
  }

  Future<void> refreshIndices() async {
    if (!_kiteConfigured) {
      _kiteConfigured = await ZerodhaKiteService.isConfigured();
    }

    if (_kiteConfigured) {
      try {
        final quotes = await ZerodhaKiteService.fetchQuotes([
          'NSE:NIFTY 50',
          'NSE:NIFTY BANK',
        ]);

        if (quotes.isNotEmpty) {
          final liveIndices = <IndexData>[];
          quotes.forEach((key, value) {
            final ohlc = value['ohlc'] as Map<String, dynamic>?;
            final lastPrice = (value['last_price'] as num?)?.toDouble() ?? 0;
            final prevClose = (ohlc?['close'] as num?)?.toDouble() ?? lastPrice;
            final change = lastPrice - prevClose;
            final pctChange = prevClose > 0 ? (change / prevClose * 100) : 0.0;

            liveIndices.add(IndexData(
              name: key.replaceFirst('NSE:', ''),
              lastPrice: lastPrice,
              change: double.parse(change.toStringAsFixed(2)),
              pctChange: double.parse(pctChange.toStringAsFixed(2)),
              updatedAt: DateTime.now(),
            ));
          });

          _indices = liveIndices;
          _dataSource = 'Zerodha Kite (Live)';
          notifyListeners();
          return;
        }
      } catch (_) {}
    }

    // Not configured or API failed — show placeholder zeros
    if (_indices.isEmpty) {
      _indices = [
        IndexData(name: 'NIFTY 50', lastPrice: 0, change: 0, pctChange: 0, updatedAt: DateTime.now()),
        IndexData(name: 'NIFTY BANK', lastPrice: 0, change: 0, pctChange: 0, updatedAt: DateTime.now()),
      ];
      _dataSource = _kiteConfigured ? 'Zerodha (No Data)' : 'Not Configured';
      notifyListeners();
    }
  }

  // Kept for backward compatibility (called from DashboardScreen)
  void startDashboardRefresh() {}

  @override
  void dispose() {
    _indexPriceTimer?.cancel();
    super.dispose();
  }
}
