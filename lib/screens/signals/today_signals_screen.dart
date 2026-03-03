import 'dart:async';
import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../config/routes.dart';
import '../../models/ohlc_data.dart';
import '../../models/signal_data.dart';
import '../../services/decision_engine.dart';
import '../../services/zerodha_signal_service.dart';
import '../../utils/formatters.dart';
import '../../utils/csv_exporter.dart';

/// Today's Signals — shows stocks with actionable signals, filtered by date.
/// Candles from Zerodha Historical API. Live P/L updates every 1 second.
class TodaySignalsScreen extends StatefulWidget {
  const TodaySignalsScreen({super.key});

  @override
  State<TodaySignalsScreen> createState() => _TodaySignalsScreenState();
}

class _TodaySignalsScreenState extends State<TodaySignalsScreen> {
  bool _isGenerating = false;
  List<_TodayEntry> _todaySignals = [];
  final DecisionEngine _engine = DecisionEngine();
  String _filterDecision = 'All';
  Timer? _priceTimer;
  bool _priceRefreshing = false;

  @override
  void initState() {
    super.initState();
    _scanForSignals();
    _priceTimer = Timer.periodic(const Duration(seconds: 1), (_) => _refreshPrices());
  }

  @override
  void dispose() {
    _priceTimer?.cancel();
    super.dispose();
  }

  Future<void> _scanForSignals() async {
    if (!mounted) return;
    setState(() { _isGenerating = true; _todaySignals = []; });

    try {
      final symbols = ZerodhaSignalService.knownSymbols;
      final livePrices = await ZerodhaSignalService.fetchLivePrices(symbols);

      final ohlcMap = await ZerodhaSignalService.fetchCandlesBulk(symbols, days: 365);

      final today = DateTime.now();
      final allEntries = <_TodayEntry>[];

      for (final sym in symbols) {
        var candles = ohlcMap[sym] ?? [];
        if (candles.length < 30) {
          candles = OhlcData.generateDemoData(basePrice: livePrices[sym] ?? 1000);
        }

        final price = livePrices[sym] ?? 0.0;
        final signal = _engine.generateSignal(
          symbol: sym,
          name: sym,
          ohlcData: candles,
          currentPrice: price,
        );

        // Find indicators whose signalDate is today (most recent trading day)
        final latestDate = candles.isNotEmpty ? candles.last.date : today;
        final todayInds = signal.allIndicators.where((ind) {
          if (ind.signalDate == null) return false;
          return ind.signalDate!.year == latestDate.year &&
              ind.signalDate!.month == latestDate.month &&
              ind.signalDate!.day == latestDate.day;
        }).toList();

        if (todayInds.isNotEmpty &&
            (signal.decision == 'Strong Buy' ||
             signal.decision == 'Buy' ||
             signal.decision == 'Sell' ||
             signal.decision == 'Strong Sell')) {
          allEntries.add(_TodayEntry(signal: signal, todayIndicators: todayInds));
        }
      }

      allEntries.sort((a, b) => b.signal.totalScore.compareTo(a.signal.totalScore));

      if (mounted) setState(() { _todaySignals = allEntries; _isGenerating = false; });
    } catch (e) {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _refreshPrices() async {
    if (_priceRefreshing || _todaySignals.isEmpty) return;
    _priceRefreshing = true;
    try {
      final symbols = _todaySignals.map((e) => e.signal.symbol).toList();
      final prices = await ZerodhaSignalService.fetchLivePrices(symbols);
      if (mounted && prices.isNotEmpty) {
        setState(() {
          for (final e in _todaySignals) {
            final p = prices[e.signal.symbol];
            if (p != null) e.signal.currentPrice = p;
          }
        });
      }
    } catch (_) {}
    _priceRefreshing = false;
  }

  List<_TodayEntry> get _filtered {
    if (_filterDecision == 'All') return _todaySignals;
    return _todaySignals.where((e) => e.signal.decision == _filterDecision).toList();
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

  Color _signalColor(String s) {
    if (s == 'Buy') return AppColors.profit;
    if (s == 'Sell') return AppColors.loss;
    return AppColors.neutral;
  }

  Color _plColor(double pl) {
    if (pl > 0) return AppColors.profit;
    if (pl < 0) return AppColors.loss;
    return AppColors.neutral;
  }

  Future<void> _export() async {
    final data = _filtered.expand((e) {
      return e.todayIndicators.map((ind) {
        final pl = ind.profitLoss(e.signal.currentPrice);
        return {
          'symbol': e.signal.symbol,
          'indicator': ind.name,
          'signal': ind.signal,
          'signalPrice': ind.signalPrice ?? 0,
          'signalDate': ind.signalDate != null ? Formatters.date(ind.signalDate!) : '',
          'signalTime': ind.signalTime ?? '',
          'currentPrice': e.signal.currentPrice,
          'pl': pl,
          'score': e.signal.totalScore,
          'decision': e.signal.decision,
        };
      });
    }).toList();
    await CsvExporter.exportSignals(data, filename: 'today_signals');
  }

  // Column widths
  static const double _wNum   = 36;
  static const double _wStock = 100;
  static const double _wInd   = 100;
  static const double _wSig   = 60;
  static const double _wSPr   = 85;
  static const double _wDate  = 85;
  static const double _wTime  = 75;
  static const double _wCurr  = 85;
  static const double _wPL    = 70;
  static const double _wDec   = 90;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _filtered;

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
                  Text("Today's Signals",
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('Zerodha live • ${Formatters.date(DateTime.now())}',
                    style: TextStyle(fontSize: 12,
                        color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext)),
                ],
              ),
              if (filtered.isNotEmpty)
                ElevatedButton.icon(
                  onPressed: _export,
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Export CSV'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Filter chips + Refresh
          Row(
            children: [
              _FilterChip(label: 'All', count: _todaySignals.length,
                isSelected: _filterDecision == 'All',
                onTap: () => setState(() => _filterDecision = 'All'),
                color: isDark ? AppColors.accent : AppColors.neon),
              const SizedBox(width: 8),
              _FilterChip(label: 'Strong Buy',
                count: _todaySignals.where((e) => e.signal.decision == 'Strong Buy').length,
                isSelected: _filterDecision == 'Strong Buy',
                onTap: () => setState(() => _filterDecision = 'Strong Buy'),
                color: AppColors.profit),
              const SizedBox(width: 8),
              _FilterChip(label: 'Buy',
                count: _todaySignals.where((e) => e.signal.decision == 'Buy').length,
                isSelected: _filterDecision == 'Buy',
                onTap: () => setState(() => _filterDecision = 'Buy'),
                color: const Color(0xFF4CAF50)),
              const SizedBox(width: 8),
              _FilterChip(label: 'Sell',
                count: _todaySignals.where((e) => e.signal.decision == 'Sell').length,
                isSelected: _filterDecision == 'Sell',
                onTap: () => setState(() => _filterDecision = 'Sell'),
                color: AppColors.loss),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _isGenerating ? null : _scanForSignals,
                icon: _isGenerating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh, size: 18),
                label: Text(_isGenerating ? 'Scanning...' : 'Scan All'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Table
          Expanded(
            child: _isGenerating
                ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(), SizedBox(height: 16),
                    Text('Fetching Zerodha candles & scanning signals...'),
                  ]))
                : filtered.isEmpty
                    ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.info_outline, size: 48,
                            color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext),
                        const SizedBox(height: 12),
                        Text('No new signals today', style: TextStyle(fontSize: 16,
                            color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext)),
                      ]))
                    : Container(
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.darkCard : AppColors.lightCard,
                          borderRadius: BorderRadius.circular(16),
                          border: isDark ? Border.all(color: AppColors.darkCardBorder) : null,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Column(children: [
                            // Frozen header
                            Container(
                              color: isDark ? AppColors.darkBg.withOpacity(0.8) : AppColors.lightBg,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(children: [
                                  _hCell('#',           _wNum),
                                  _hCell('Stock',       _wStock),
                                  _hCell('Indicator',   _wInd),
                                  _hCell('Signal',      _wSig),
                                  _hCell('Sig. Price',  _wSPr),
                                  _hCell('Sig. Date',   _wDate),
                                  _hCell('Sig. Time',   _wTime),
                                  _hCell('Current',     _wCurr),
                                  _hCell('P/L',         _wPL),
                                  _hCell('Decision',    _wDec),
                                ]),
                              ),
                            ),
                            const Divider(height: 1),
                            // Rows — one row per (stock × today-indicator)
                            Expanded(
                              child: SingleChildScrollView(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Column(
                                    children: filtered.asMap().entries.expand((entry) {
                                      final rowIdx = entry.key;
                                      final e = entry.value;
                                      final dc = _decisionColor(e.signal.decision);

                                      return e.todayIndicators.asMap().entries.map((indEntry) {
                                        final indIdx = indEntry.key;
                                        final ind = indEntry.value;
                                        final pl = ind.profitLoss(e.signal.currentPrice);
                                        final plStr = pl == 0 ? '--' : '${pl > 0 ? '+' : ''}${pl.toStringAsFixed(2)}';
                                        final sc = _signalColor(ind.signal);

                                        return GestureDetector(
                                          onTap: () => Navigator.pushNamed(context, AppRoutes.stockDetail,
                                              arguments: e.signal.symbol),
                                          child: Container(
                                            decoration: BoxDecoration(border: Border(bottom: BorderSide(
                                              color: isDark ? AppColors.darkCardBorder : Colors.grey[200]!,
                                              width: 0.5,
                                            ))),
                                            child: Row(children: [
                                              _dCell(indIdx == 0 ? '${rowIdx + 1}' : '', _wNum),
                                              // Stock (only on first indicator row for this stock)
                                              SizedBox(width: _wStock, height: 42,
                                                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
                                                  child: Align(alignment: Alignment.centerLeft,
                                                    child: indIdx == 0
                                                        ? Text(e.signal.symbol,
                                                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                                                              color: isDark ? AppColors.neon : AppColors.accent,
                                                              decoration: TextDecoration.underline))
                                                        : const SizedBox.shrink(),
                                                  ),
                                                ),
                                              ),
                                              _dCell(ind.name, _wInd, bold: true),
                                              // Signal badge
                                              SizedBox(width: _wSig, height: 42,
                                                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6),
                                                    decoration: BoxDecoration(
                                                      color: sc.withOpacity(0.12),
                                                      borderRadius: BorderRadius.circular(5),
                                                    ),
                                                    child: Text(ind.signal, style: TextStyle(color: sc, fontWeight: FontWeight.w700, fontSize: 11),
                                                        textAlign: TextAlign.center),
                                                  ),
                                                ),
                                              ),
                                              _dCell(ind.signalPrice != null ? '₹${Formatters.number(ind.signalPrice!)}' : '--', _wSPr),
                                              _dCell(ind.signalDate != null ? Formatters.signalDate(ind.signalDate!) : '--', _wDate),
                                              _dCell(ind.signalTime ?? '--', _wTime),
                                              _dCell(e.signal.currentPrice > 0 ? Formatters.currency(e.signal.currentPrice) : '--', _wCurr),
                                              SizedBox(width: _wPL, height: 42,
                                                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
                                                  child: Align(alignment: Alignment.centerLeft,
                                                    child: Text(plStr, style: TextStyle(color: _plColor(pl), fontWeight: FontWeight.w700, fontSize: 12)),
                                                  ),
                                                ),
                                              ),
                                              SizedBox(width: _wDec, height: 42,
                                                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6),
                                                  child: Align(alignment: Alignment.centerLeft,
                                                    child: indIdx == 0 ? Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                      decoration: BoxDecoration(
                                                        color: dc.withOpacity(0.12),
                                                        borderRadius: BorderRadius.circular(5),
                                                        border: Border.all(color: dc.withOpacity(0.3)),
                                                      ),
                                                      child: Text(e.signal.decision,
                                                          style: TextStyle(color: dc, fontWeight: FontWeight.w700, fontSize: 11)),
                                                    ) : const SizedBox.shrink(),
                                                  ),
                                                ),
                                              ),
                                            ]),
                                          ),
                                        );
                                      });
                                    }).toList(),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _hCell(String text, double width) => SizedBox(
    width: width,
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))));

  Widget _dCell(String text, double width, {bool bold = false}) => SizedBox(
    width: width, height: 42,
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Align(alignment: Alignment.centerLeft,
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: bold ? FontWeight.w600 : FontWeight.w400)))));
}

class _TodayEntry {
  final StockSignalSummary signal;
  final List<IndicatorSignal> todayIndicators;
  _TodayEntry({required this.signal, required this.todayIndicators});
}

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool isSelected;
  final VoidCallback onTap;
  final Color color;

  const _FilterChip({required this.label, required this.count, required this.isSelected,
    required this.onTap, required this.color});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? color : Colors.grey.withOpacity(0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: TextStyle(fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 12, color: isSelected ? color : null)),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected ? color.withOpacity(0.3) : Colors.grey.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('$count', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                  color: isSelected ? color : null)),
            ),
          ],
        ),
      ),
    );
  }
}
