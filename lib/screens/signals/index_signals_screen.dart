import 'dart:async';
import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../config/constants.dart';
import '../../models/ohlc_data.dart';
import '../../models/signal_data.dart';
import '../../services/decision_engine.dart';
import '../../services/zerodha_signal_service.dart';
import '../../utils/formatters.dart';

/// Index Signals screen — per-indicator table with live Current Price + P/L
class IndexSignalsScreen extends StatefulWidget {
  const IndexSignalsScreen({super.key});

  @override
  State<IndexSignalsScreen> createState() => _IndexSignalsScreenState();
}

class _IndexSignalsScreenState extends State<IndexSignalsScreen> {
  final DecisionEngine _engine = DecisionEngine();
  bool _isGenerating = false;
  final List<_IndexResult> _results = [];
  Timer? _priceTimer;
  bool _priceRefreshing = false;

  // Map of indexName → live LTP
  final Map<String, double> _livePrices = {};

  // NSE exchange symbols for live quote
  static const Map<String, String> _indexQuoteSymbol = {
    'NIFTY 50':       'NSE:NIFTY 50',
    'NIFTY BANK':     'NSE:NIFTY BANK',
    'NIFTY IT':       'NSE:NIFTY IT',
    'NIFTY MIDCAP 50':'NSE:NIFTY MIDCAP 50',
    'NIFTY NEXT 50':  'NSE:NIFTY NEXT 50',
  };

  @override
  void initState() {
    super.initState();
    _generateIndexSignals();
    _priceTimer = Timer.periodic(const Duration(seconds: 1), (_) => _refreshPrices());
  }

  @override
  void dispose() {
    _priceTimer?.cancel();
    super.dispose();
  }

  Future<void> _generateIndexSignals() async {
    if (!mounted) return;
    setState(() => _isGenerating = true);
    _results.clear();

    final indices = AppConstants.supportedIndices.where((n) => n != 'ALL STOCKS').toList();

    for (final indexName in indices) {
      // Fetch historical candles from Zerodha
      var ohlcData = await ZerodhaSignalService.fetchCandles(indexName, days: 365);
      if (ohlcData.length < 30) {
        ohlcData = OhlcData.generateDemoData(basePrice: 20000);
      }

      final ltp = _livePrices[indexName] ?? 0.0;
      final signal = _engine.generateSignal(
        symbol: indexName,
        name: indexName,
        ohlcData: ohlcData,
        currentPrice: ltp,
      );

      _results.add(_IndexResult(indexName: indexName, signal: signal));
    }

    if (mounted) setState(() => _isGenerating = false);
  }

  Future<void> _refreshPrices() async {
    if (_priceRefreshing || _results.isEmpty) return;
    _priceRefreshing = true;
    try {
      final livePrices = await ZerodhaSignalService.fetchLivePrices(
        _results.map((r) => r.indexName).toList(),
      );
      if (mounted && livePrices.isNotEmpty) {
        setState(() {
          for (final r in _results) {
            final ltp = livePrices[r.indexName];
            if (ltp != null) {
              _livePrices[r.indexName] = ltp;
              r.signal.currentPrice = ltp;
            }
          }
        });
      }
    } catch (_) {}
    _priceRefreshing = false;
  }

  Color _signalColor(String signal) {
    if (signal == 'Buy') return AppColors.profit;
    if (signal == 'Sell') return AppColors.loss;
    return AppColors.neutral;
  }

  Color _plColor(double pl) {
    if (pl > 0) return AppColors.profit;
    if (pl < 0) return AppColors.loss;
    return AppColors.neutral;
  }

  Color _decisionColor(String d) {
    switch (d) {
      case 'Strong Buy': return AppColors.profit;
      case 'Buy': return const Color(0xFF4CAF50);
      case 'Sell': return AppColors.loss;
      case 'Strong Sell': return AppColors.loss;
      default: return AppColors.neutral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Index Signals',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                    'Live data from Zerodha • Price updates every second',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _isGenerating ? null : _generateIndexSignals,
                icon: _isGenerating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh, size: 18),
                label: Text(_isGenerating ? 'Analyzing...' : 'Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Expanded(
            child: _isGenerating
                ? const Center(child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [CircularProgressIndicator(), SizedBox(height: 12), Text('Fetching Zerodha candles...')],
                  ))
                : ListView.builder(
                    itemCount: _results.length,
                    itemBuilder: (context, idx) {
                      final r = _results[idx];
                      return _IndexCard(
                        result: r,
                        isDark: isDark,
                        livePrices: _livePrices,
                        signalColor: _signalColor,
                        plColor: _plColor,
                        decisionColor: _decisionColor,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _IndexResult {
  final String indexName;
  final StockSignalSummary signal;
  _IndexResult({required this.indexName, required this.signal});
}

class _IndexCard extends StatelessWidget {
  final _IndexResult result;
  final bool isDark;
  final Map<String, double> livePrices;
  final Color Function(String) signalColor;
  final Color Function(double) plColor;
  final Color Function(String) decisionColor;

  const _IndexCard({
    required this.result,
    required this.isDark,
    required this.livePrices,
    required this.signalColor,
    required this.plColor,
    required this.decisionColor,
  });

  // Column widths
  static const double _wIndicator = 110;
  static const double _wSignal    = 70;
  static const double _wPrice     = 90;
  static const double _wDate      = 90;
  static const double _wTime      = 80;
  static const double _wCurrent   = 90;
  static const double _wPL        = 80;

  @override
  Widget build(BuildContext context) {
    final s = result.signal;
    final dc = decisionColor(s.decision);
    final ltp = livePrices[result.indexName] ?? s.currentPrice;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dc.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Index header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(result.indexName,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        ltp > 0 ? '₹${Formatters.number(ltp)}' : '--',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: dc.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: dc.withOpacity(0.4)),
                      ),
                      child: Text(s.decision,
                          style: TextStyle(color: dc, fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                    const SizedBox(height: 4),
                    Text('Score: ${s.totalScore}/${StockSignalSummary.indicatorCount}',
                        style: TextStyle(fontSize: 11, color: dc, fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Frozen table header
          _tableHeader(),
          const Divider(height: 1),

          // Data rows — 7 indicators
          ...s.allIndicators.map((ind) => _indicatorRow(ind, ltp)),
        ],
      ),
    );
  }

  Widget _tableHeader() {
    return Container(
      color: Colors.black.withOpacity(0.04),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _hCell('Indicator',    _wIndicator),
            _hCell('Signal',       _wSignal),
            _hCell('Signal Price', _wPrice),
            _hCell('Signal Date',  _wDate),
            _hCell('Signal Time',  _wTime),
            _hCell('Current Price',_wCurrent),
            _hCell('P/L',          _wPL),
          ],
        ),
      ),
    );
  }

  Widget _hCell(String text, double width) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
      ),
    );
  }

  Widget _indicatorRow(IndicatorSignal ind, double ltp) {
    final sc = signalColor(ind.signal);
    final pl = ind.profitLoss(ltp);
    final plStr = pl == 0 ? '--' : '${pl > 0 ? '+' : ''}${pl.toStringAsFixed(2)}';
    final plCol = plColor(pl);
    final dateStr = ind.signalDate != null ? Formatters.signalDate(ind.signalDate!) : '--';
    final timeStr = (ind.signalTime != null && ind.signalTime!.isNotEmpty) ? ind.signalTime! : '--';
    final priceStr = ind.signalPrice != null ? '₹${Formatters.number(ind.signalPrice!)}' : '--';
    final currentStr = ltp > 0 ? '₹${Formatters.number(ltp)}' : '--';

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.1), width: 0.5)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _dCell(ind.name, _wIndicator, bold: true),
            // Signal badge
            SizedBox(
              width: _wSignal,
              height: 40,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: sc.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(ind.signal, style: TextStyle(color: sc, fontWeight: FontWeight.w700, fontSize: 11),
                      textAlign: TextAlign.center),
                ),
              ),
            ),
            _dCell(priceStr, _wPrice),
            _dCell(dateStr, _wDate),
            _dCell(timeStr, _wTime),
            _dCell(currentStr, _wCurrent),
            // P/L
            SizedBox(
              width: _wPL,
              height: 40,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    plStr,
                    style: TextStyle(color: plCol, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dCell(String text, double width, {bool bold = false}) {
    return SizedBox(
      width: width,
      height: 40,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(text,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.w400)),
        ),
      ),
    );
  }
}
