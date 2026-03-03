import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../data/nse_stocks.dart';
import '../../models/ohlc_data.dart';
import '../../models/signal_data.dart';
import '../../services/decision_engine.dart';
import '../../services/zerodha_signal_service.dart';
import '../../utils/formatters.dart';

// ─── Interval Model (same as Dashboard) ─────────────────────────────────────

class _Interval {
  final String label;
  final String kiteInterval;
  final int lookbackDays;

  const _Interval({
    required this.label,
    required this.kiteInterval,
    required this.lookbackDays,
  });
}

const _intervals = [
  _Interval(label: '1m',  kiteInterval: 'minute',   lookbackDays: 60),
  _Interval(label: '3m',  kiteInterval: '3minute',  lookbackDays: 100),
  _Interval(label: '5m',  kiteInterval: '5minute',  lookbackDays: 100),
  _Interval(label: '15m', kiteInterval: '15minute', lookbackDays: 200),
  _Interval(label: '30m', kiteInterval: '30minute', lookbackDays: 200),
  _Interval(label: '1D',  kiteInterval: 'day',      lookbackDays: 1095),
  _Interval(label: '1W',  kiteInterval: 'week',     lookbackDays: 1095),
];

const _defaultIntervalIndex = 5; // 1D
/// Stock Signal Detail Screen
///
/// Shows detailed signal information for a single stock when opened
/// from the Stocks watchlist hyperlink.
///
/// Layout matches screenshot:
///   Stock Name:
///   LTP: XXX.XX | BUY X/7
///   ┌───────────────┬────────────┬──────┬──────┬──────┬──────┬──────┬──────┐
///   │ Indicator     │ SuperTrend │  HA  │ MACD │ SAR  │ TSI  │ SMA  │ Swing│
///   ├───────────────┼────────────┼──────┼──────┼──────┼──────┼──────┼──────┤
///   │ Alert         │   Buy      │ Buy  │ Buy  │ Buy  │ Buy  │ Sell │ Buy  │
///   │ Sig.Price     │  111.75    │117.5 │106.6 │ 98.8 │100.4 │120.45│111.75│
///   │ Sig.Date      │ dd-mm-yyyy │  ..  │  ..  │  ..  │  ..  │  ..  │  ..  │
///   │ P/L           │   9.25     │ 3.5  │ 14.4 │ 22.2 │ 20.6 │-0.55 │ 9.25 │
///   └───────────────┴────────────┴──────┴──────┴──────┴──────┴──────┴──────┘
///
/// Dynamic: LTP (1s), P/L (recalculated on LTP change)
/// Signals: recomputed every 30 seconds
class StockDetailScreen extends StatefulWidget {
  const StockDetailScreen({super.key});

  @override
  State<StockDetailScreen> createState() => _StockDetailScreenState();
}

class _StockDetailScreenState extends State<StockDetailScreen> {
  String _symbol = '';
  String _stockName = '';
  StockSignalSummary? _signal;
  bool _isLoading = true;
  Timer? _priceTimer;
  Timer? _signalTimer;
  bool _priceRefreshing = false;

  // Interval / timeframe state
  int _selectedIntervalIndex = _defaultIntervalIndex;
  _Interval get _currentInterval => _intervals[_selectedIntervalIndex];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final symbol = ModalRoute.of(context)?.settings.arguments as String?;
      if (symbol != null) {
        _symbol = symbol;
        _stockName = NseStocks.bySymbol(symbol)?.name ?? symbol;
        _loadSignal();

        // Live price refresh every 1 second
        _priceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) _refreshPrice();
        });
        // Signal recompute every 30 seconds
        _signalTimer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (mounted) _loadSignal();
        });
      }
    });
  }

  @override
  void dispose() {
    _priceTimer?.cancel();
    _signalTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadSignal() async {
    try {
      // Fetch live price
      final prices = await ZerodhaSignalService.fetchLivePrices([_symbol]);
      final ltp = prices[_symbol] ?? 0.0;

      // Fetch candles and compute signal
      final interval = _currentInterval;
      var candles = await ZerodhaSignalService.fetchCandles(
        _symbol,
        days: interval.lookbackDays,
        interval: interval.kiteInterval,
      );
      if (candles.length < 30) {
        candles = OhlcData.generateDemoData(basePrice: ltp > 0 ? ltp : 1000);
      }

      final engine = DecisionEngine();
      final signal = engine.generateSignal(
        symbol: _symbol,
        name: _stockName,
        ohlcData: candles,
        currentPrice: ltp,
      );

      if (mounted) {
        setState(() {
          _signal = signal;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshPrice() async {
    if (_priceRefreshing || _signal == null) return;
    _priceRefreshing = true;
    try {
      final prices = await ZerodhaSignalService.fetchLivePrices([_symbol]);
      final p = prices[_symbol];
      if (p != null && mounted) {
        setState(() => _signal!.currentPrice = p);
      }
    } catch (_) {}
    _priceRefreshing = false;
  }

  Color _signalColor(String sig) {
    if (sig == 'Buy') return AppColors.profit;
    if (sig == 'Sell') return AppColors.loss;
    return AppColors.neutral;
  }

  Color _plColor(double pl) {
    if (pl > 0) return AppColors.profit;
    if (pl < 0) return AppColors.loss;
    return AppColors.neutral;
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '—';
    return DateFormat('dd-MM-yyyy').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(_symbol.isNotEmpty ? _symbol : 'Stock Detail'),
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Loading stock signals...'),
                ],
              ),
            )
          : _signal == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline, size: 48,
                          color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext),
                      const SizedBox(height: 16),
                      const Text('Unable to load signal data'),
                    ],
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(isDark),
                      const SizedBox(height: 16),
                      // Interval selector
                      Row(
                        children: [
                          Text(
                            'Interval:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: List.generate(_intervals.length, (i) {
                                  final selected = i == _selectedIntervalIndex;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: GestureDetector(
                                      onTap: () {
                                        if (_selectedIntervalIndex == i) return;
                                        setState(() {
                                          _selectedIntervalIndex = i;
                                          _isLoading = true;
                                        });
                                        _loadSignal();
                                      },
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? AppColors.accent
                                              : (isDark ? AppColors.darkCard : AppColors.lightCard),
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(
                                            color: selected
                                                ? AppColors.accent
                                                : (isDark ? AppColors.darkCardBorder : Colors.grey.shade300),
                                          ),
                                        ),
                                        child: Text(
                                          _intervals[i].label,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: selected
                                                ? Colors.white
                                                : (isDark ? AppColors.darkText : AppColors.lightText),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _buildSignalTable(isDark),
                    ],
                  ),
                ),
    );
  }

  /// Build the header section:
  /// Stock Name:
  /// LTP: 121.00 | BUY 5/7
  Widget _buildHeader(bool isDark) {
    final sig = _signal!;
    final buyCount = sig.allIndicators.where((i) => i.signal == 'Buy').length;
    final sellCount = 7 - buyCount;
    final isBullish = buyCount > sellCount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(16),
        border: isDark ? Border.all(color: AppColors.darkCardBorder) : null,
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stock Name
          Text(
            'Stock Name:',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _stockName,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          // LTP: XXX.XX | BUY/SELL count/7
          Row(
            children: [
              Text(
                'LTP: ${sig.currentPrice > 0 ? Formatters.number(sig.currentPrice) : "—"}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: (isBullish ? AppColors.profit : AppColors.loss)
                      .withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${isBullish ? "BUY" : "SELL"} ${isBullish ? buyCount : sellCount}/7',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: isBullish ? AppColors.profit : AppColors.loss,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Build horizontal signal table matching screenshot layout
  Widget _buildSignalTable(bool isDark) {
    final sig = _signal!;
    final indicators = sig.allIndicators;
    final names = ['SuperTrend', 'HA', 'MACD', 'SAR', 'TSI', 'SMA', 'Swing'];

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(16),
        border: isDark ? Border.all(color: AppColors.darkCardBorder) : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateColor.resolveWith(
              (states) => isDark
                  ? AppColors.darkBg.withOpacity(0.7)
                  : AppColors.lightBg,
            ),
            columnSpacing: 16,
            horizontalMargin: 12,
            dataRowMinHeight: 36,
            dataRowMaxHeight: 40,
            headingRowHeight: 40,
            columns: [
              const DataColumn(
                label: Text('Indicator',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
              ),
              ...List.generate(
                indicators.length,
                (i) => DataColumn(
                  label: Text(
                    names[i],
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
              ),
            ],
            rows: [
              // Row 1: Alert (Buy/Sell badge)
              DataRow(cells: [
                const DataCell(Text('Alert',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                ...indicators.map((ind) => DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: _signalColor(ind.signal).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      ind.signal,
                      style: TextStyle(
                        color: _signalColor(ind.signal),
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                )),
              ]),
              // Row 2: Sig.Price
              DataRow(cells: [
                const DataCell(Text('Sig.Price',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                ...indicators.map((ind) => DataCell(
                  Text(
                    ind.signalPrice != null
                        ? Formatters.number(ind.signalPrice!)
                        : '—',
                    style: const TextStyle(fontSize: 12),
                  ),
                )),
              ]),
              // Row 3: Sig.Date
              DataRow(cells: [
                const DataCell(Text('Sig.Date',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                ...indicators.map((ind) => DataCell(
                  Text(
                    _formatDate(ind.signalDate),
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
                    ),
                  ),
                )),
              ]),
              // Row 4: Sig.Time
              DataRow(cells: [
                const DataCell(Text('Sig.Time',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                ...indicators.map((ind) => DataCell(
                  Text(
                    ind.signalTime?.isNotEmpty == true
                        ? ind.signalTime!
                        : '—',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
                    ),
                  ),
                )),
              ]),
              // Row 5: P/L (dynamically computed from LTP)
              DataRow(cells: [
                const DataCell(Text('P/L',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                ...indicators.map((ind) {
                  final pl = ind.profitLoss(sig.currentPrice);
                  final plStr = pl == 0
                      ? '—'
                      : '${pl > 0 ? '+' : ''}${pl.toStringAsFixed(2)}';
                  return DataCell(
                    Text(
                      plStr,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _plColor(pl),
                      ),
                    ),
                  );
                }),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
