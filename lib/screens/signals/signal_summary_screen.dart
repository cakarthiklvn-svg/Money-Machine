import 'dart:async';
import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../config/constants.dart';
import '../../models/ohlc_data.dart';
import '../../models/stock_data.dart';
import '../../models/signal_data.dart';
import '../../services/decision_engine.dart';
import '../../services/zerodha_signal_service.dart';
import '../../utils/formatters.dart';
import '../../utils/csv_exporter.dart';

class SignalSummaryScreen extends StatefulWidget {
  const SignalSummaryScreen({super.key});

  @override
  State<SignalSummaryScreen> createState() => _SignalSummaryScreenState();
}

class _SignalSummaryScreenState extends State<SignalSummaryScreen> {
  bool _isGenerating = false;
  List<StockSignalSummary> _signals = [];
  final DecisionEngine _engine = DecisionEngine();
  String _selectedIndex = AppConstants.supportedIndices.first;
  Timer? _priceTimer;
  bool _priceRefreshing = false;

  @override
  void initState() {
    super.initState();
    _generateSignals();
    _priceTimer = Timer.periodic(const Duration(seconds: 1), (_) => _refreshPrices());
  }

  @override
  void dispose() {
    _priceTimer?.cancel();
    super.dispose();
  }

  Future<void> _generateSignals() async {
    if (!mounted) return;
    setState(() => _isGenerating = true);

    try {
      // Decide which symbols to analyse
      List<String> symbols;
      if (_selectedIndex == 'ALL STOCKS') {
        symbols = ZerodhaSignalService.knownSymbols;
      } else {
        final indexStocks = StockData.demoIndexStocks[_selectedIndex] ?? [];
        symbols = indexStocks.map((s) => s.symbol).toList();
        if (symbols.isEmpty) symbols = ZerodhaSignalService.knownSymbols;
      }

      // Fetch current prices first (fast)
      final livePrices = await ZerodhaSignalService.fetchLivePrices(symbols);

      // Fetch candles and compute signals (may take time for many symbols)
      final stockInfo = symbols.map((sym) => {
        'symbol': sym,
        'name': sym,
        'price': livePrices[sym] ?? 0.0,
      }).toList();

      final signals = await ZerodhaSignalService.generateAllSignalsFromZerodha(
        stockInfoList: stockInfo,
        days: 365,
      );

      signals.sort((a, b) => b.totalScore.compareTo(a.totalScore));

      if (!mounted) return;
      setState(() {
        _signals = signals;
        _isGenerating = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _refreshPrices() async {
    if (_priceRefreshing || _signals.isEmpty) return;
    _priceRefreshing = true;
    try {
      final symbols = _signals.map((s) => s.symbol).toList();
      final prices = await ZerodhaSignalService.fetchLivePrices(symbols);
      if (mounted && prices.isNotEmpty) {
        setState(() {
          for (final s in _signals) {
            final p = prices[s.symbol];
            if (p != null) s.currentPrice = p;
          }
        });
      }
    } catch (_) {}
    _priceRefreshing = false;
  }

  Future<void> _exportSignals() async {
    final exportData = _signals.map((s) => {
      'symbol': s.symbol,
      'price': s.currentPrice,
      'supertrend': s.supertrend.signal,
      'stPrice': s.supertrend.signalPrice ?? 0,
      'stDate': s.supertrend.signalDate != null ? Formatters.date(s.supertrend.signalDate!) : '',
      'stTime': s.supertrend.signalTime ?? '',
      'haMA': s.haMovingAvg.signal,
      'macd': s.macd.signal,
      'sar': s.sar.signal,
      'tsi': s.tsi.signal,
      'sma50': s.sma50.signal,
      'swing': s.swing.signal,
      'score': s.totalScore,
      'decision': s.decision,
    }).toList();
    await CsvExporter.exportSignals(exportData,
        filename: 'signals_${_selectedIndex.replaceAll(' ', '_')}');
  }

  Color _decisionColor(String d) {
    switch (d) {
      case 'Strong Buy': return AppColors.profit;
      case 'Buy': return const Color(0xFF4CAF50);
      case 'Neutral': return AppColors.neutral;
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

  // Column widths
  static const double _wNum      = 36;
  static const double _wStock    = 120;
  static const double _wIndicator= 100;
  static const double _wSignal   = 60;
  static const double _wSPrice   = 85;
  static const double _wDate     = 85;
  static const double _wTime     = 75;
  static const double _wCurrent  = 85;
  static const double _wPL       = 70;
  static const double _wScore    = 55;
  static const double _wDecision = 90;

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
                  Text('Multi Indicator Signals',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                    'Zerodha live data • ${StockSignalSummary.indicatorCount} indicators • P/L updates every second',
                    style: TextStyle(fontSize: 12,
                        color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext),
                  ),
                ],
              ),
              if (_signals.isNotEmpty)
                ElevatedButton.icon(
                  onPressed: _exportSignals,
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

          // Controls
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkCard : AppColors.lightCard,
                    borderRadius: BorderRadius.circular(12),
                    border: isDark ? Border.all(color: AppColors.darkCardBorder) : null,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedIndex,
                      isExpanded: true,
                      dropdownColor: isDark ? AppColors.darkCard : AppColors.lightCard,
                      items: AppConstants.supportedIndices.map((i) =>
                          DropdownMenuItem(value: i, child: Text(i))).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedIndex = value);
                          _generateSignals();
                        }
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: _isGenerating ? null : _generateSignals,
                icon: _isGenerating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh, size: 18),
                label: Text(_isGenerating ? 'Generating...' : 'Generate'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Table
          Expanded(
            child: _isGenerating
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text('Fetching Zerodha candles & computing ${StockSignalSummary.indicatorCount} indicators...'),
                      ],
                    ),
                  )
                : Container(
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkCard : AppColors.lightCard,
                      borderRadius: BorderRadius.circular(16),
                      border: isDark ? Border.all(color: AppColors.darkCardBorder) : null,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                        children: [
                          // Frozen header
                          Container(
                            color: isDark ? AppColors.darkBg.withOpacity(0.8) : AppColors.lightBg,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(children: [
                                _hCell('#', _wNum),
                                _hCell('Stock', _wStock),
                                _hCell('Indicator', _wIndicator),
                                _hCell('Signal', _wSignal),
                                _hCell('Sig. Price', _wSPrice),
                                _hCell('Sig. Date', _wDate),
                                _hCell('Sig. Time', _wTime),
                                _hCell('Current', _wCurrent),
                                _hCell('P/L', _wPL),
                                _hCell('Score', _wScore),
                                _hCell('Decision', _wDecision),
                              ]),
                            ),
                          ),
                          const Divider(height: 1),
                          // Data
                          Expanded(
                            child: SingleChildScrollView(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Column(
                                  children: _signals.asMap().entries.expand((entry) {
                                    final i = entry.key;
                                    final s = entry.value;
                                    final dc = _decisionColor(s.decision);
                                    // Best indicator = one with most recent signalDate  
                                    final bestInd = s.allIndicators.reduce((a, b) {
                                      if (a.signalDate == null) return b;
                                      if (b.signalDate == null) return a;
                                      return a.signalDate!.isAfter(b.signalDate!) ? a : b;
                                    });
                                    final ind = bestInd;
                                    final pl = ind.profitLoss(s.currentPrice);
                                    final plStr = pl == 0 ? '--' : '${pl > 0 ? '+' : ''}${pl.toStringAsFixed(2)}';

                                    return [
                                      Container(
                                        decoration: BoxDecoration(
                                          border: Border(bottom: BorderSide(
                                            color: isDark ? AppColors.darkCardBorder : Colors.grey[200]!,
                                            width: 0.5,
                                          )),
                                        ),
                                        child: Row(
                                          children: [
                                            _dCell('${i + 1}', _wNum),
                                            // Stock name (tappable)
                                            SizedBox(width: _wStock, height: 44,
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                                child: Align(alignment: Alignment.centerLeft,
                                                  child: Column(
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(s.symbol,
                                                          style: TextStyle(
                                                            fontSize: 12, fontWeight: FontWeight.w600,
                                                            color: isDark ? AppColors.neon : AppColors.accent,
                                                            decoration: TextDecoration.underline,
                                                          )),
                                                      Text(Formatters.currency(s.currentPrice),
                                                          style: TextStyle(fontSize: 10,
                                                            color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext)),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                            _dCell(ind.name, _wIndicator, bold: true),
                                            // Signal badge
                                            _signalBadge(ind.signal, _wSignal),
                                            _dCell(ind.signalPrice != null ? '₹${Formatters.number(ind.signalPrice!)}' : '--', _wSPrice),
                                            _dCell(ind.signalDate != null ? Formatters.signalDate(ind.signalDate!) : '--', _wDate),
                                            _dCell(ind.signalTime ?? '--', _wTime),
                                            _dCell(s.currentPrice > 0 ? Formatters.currency(s.currentPrice) : '--', _wCurrent),
                                            // P/L
                                            SizedBox(width: _wPL, height: 44,
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                                child: Align(alignment: Alignment.centerLeft,
                                                  child: Text(plStr, style: TextStyle(
                                                    color: _plColor(pl), fontWeight: FontWeight.w700, fontSize: 12)),
                                                ),
                                              ),
                                            ),
                                            // Score
                                            SizedBox(width: _wScore, height: 44,
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                                child: Align(alignment: Alignment.centerLeft,
                                                  child: Text('${s.totalScore}', style: TextStyle(
                                                    fontWeight: FontWeight.w800, fontSize: 14, color: dc)),
                                                ),
                                              ),
                                            ),
                                            // Decision
                                            SizedBox(width: _wDecision, height: 44,
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                                child: Align(alignment: Alignment.centerLeft,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: dc.withOpacity(0.12),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(color: dc.withOpacity(0.3)),
                                                    ),
                                                    child: Text(s.decision, style: TextStyle(
                                                        color: dc, fontWeight: FontWeight.w700, fontSize: 11)),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ];
                                  }).toList(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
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

  Widget _dCell(String text, double width, {bool bold = false}) {
    return SizedBox(
      width: width, height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Align(alignment: Alignment.centerLeft,
          child: Text(text, style: TextStyle(
              fontSize: 12, fontWeight: bold ? FontWeight.w600 : FontWeight.w400))),
      ),
    );
  }

  Widget _signalBadge(String signal, double width) {
    final c = _signalColor(signal);
    return SizedBox(
      width: width, height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: c.withOpacity(0.12),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(signal, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 11),
              textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
