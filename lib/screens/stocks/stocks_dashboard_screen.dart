import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../config/routes.dart';
import '../../data/nse_stocks.dart';
import '../../models/ohlc_data.dart';
import '../../models/signal_data.dart';
import '../../providers/auth_provider.dart';
import '../../providers/stocks_watchlist_provider.dart';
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

// ─── Stocks Dashboard Screen ────────────────────────────────────────────────

class StocksDashboardScreen extends StatefulWidget {
  const StocksDashboardScreen({super.key});

  @override
  State<StocksDashboardScreen> createState() => _StocksDashboardScreenState();
}

class _StocksDashboardScreenState extends State<StocksDashboardScreen>
    with TickerProviderStateMixin {
  TabController? _tabController;

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  void _syncTabController(int length) {
    if (_tabController == null || _tabController!.length != length) {
      _tabController?.dispose();
      _tabController = TabController(length: length, vsync: this);
    }
  }

  void _showAddStockDialog(int watchlistIndex) {
    final provider = context.read<StocksWatchlistProvider>();
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        String filter = '';
        return StatefulBuilder(builder: (ctx, setDialogState) {
          final filtered = NseStocks.search(filter);

          // Already selected symbols for this watchlist
          final existing = provider.watchlists[watchlistIndex].stockSymbols;

          // Check if the typed text is a valid custom symbol (not in predefined list)
          final typedSymbol = filter.trim().toUpperCase();
          final isCustomSymbol = typedSymbol.isNotEmpty &&
              typedSymbol.length >= 2 &&
              !existing.contains(typedSymbol) &&
              NseStocks.bySymbol(typedSymbol) == null &&
              RegExp(r'^[A-Z0-9&\-]+$').hasMatch(typedSymbol);

          void addSymbolAndClose(String symbol) {
            final error = provider.addStock(watchlistIndex, symbol);
            if (error != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(error),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.loss,
                ),
              );
            } else {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('$symbol added'),
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 1),
                ),
              );
            }
          }

          return AlertDialog(
            title: Row(
              children: [
                const Expanded(child: Text('Add Stock')),
                Text(
                  '${existing.length}/${StocksWatchlistProvider.maxPerWatchlist}',
                  style: TextStyle(
                    fontSize: 14,
                    color: existing.length >= StocksWatchlistProvider.maxPerWatchlist
                        ? AppColors.loss
                        : AppColors.profit,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 400,
              height: 500,
              child: Column(
                children: [
                  TextField(
                    controller: controller,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      hintText: 'Search or type any NSE symbol...',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setDialogState(() => filter = v),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Total across all watchlists: ${provider.totalStockCount}/${StocksWatchlistProvider.maxTotal}',
                    style: TextStyle(
                      fontSize: 12,
                      color: provider.totalStockCount >= StocksWatchlistProvider.maxTotal
                          ? AppColors.loss
                          : Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Custom symbol add button
                  if (isCustomSymbol)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.accent.withOpacity(0.3)),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: AppColors.accent.withOpacity(0.15),
                          child: const Icon(Icons.add, size: 18, color: AppColors.accent),
                        ),
                        title: Text(
                          'Add "$typedSymbol"',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.accent,
                          ),
                        ),
                        subtitle: const Text(
                          'Add custom NSE symbol',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.accent),
                        onTap: () => addSymbolAndClose(typedSymbol),
                      ),
                    ),

                  // Also show if exact match exists but is already added
                  if (typedSymbol.isNotEmpty && existing.contains(typedSymbol) && NseStocks.bySymbol(typedSymbol) == null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle, color: AppColors.profit, size: 18),
                          const SizedBox(width: 8),
                          Text('$typedSymbol already in watchlist',
                              style: const TextStyle(fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                    ),

                  // Predefined stock list
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final stock = filtered[i];
                        final alreadyAdded = existing.contains(stock.symbol);

                        return ListTile(
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: alreadyAdded
                                ? Colors.grey.withOpacity(0.3)
                                : AppColors.accent.withOpacity(0.1),
                            child: Text(
                              stock.symbol[0],
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: alreadyAdded ? Colors.grey : AppColors.accent,
                              ),
                            ),
                          ),
                          title: Text(
                            stock.symbol,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: alreadyAdded ? Colors.grey : null,
                            ),
                          ),
                          subtitle: Text(
                            stock.name,
                            style: TextStyle(
                              fontSize: 12,
                              color: alreadyAdded ? Colors.grey : null,
                            ),
                          ),
                          trailing: alreadyAdded
                              ? const Icon(Icons.check, color: AppColors.profit, size: 18)
                              : const Icon(Icons.add_circle_outline, size: 18),
                          enabled: !alreadyAdded,
                          onTap: () => addSymbolAndClose(stock.symbol),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          );
        });
      },
    );
  }


  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StocksWatchlistProvider>();
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final watchlists = provider.watchlists;
    final isAdmin = auth.isAdmin;

    if (watchlists.length >= 3) _syncTabController(watchlists.length);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Stock Watchlists',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkCard : AppColors.lightBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDark ? AppColors.darkCardBorder : Colors.grey[300]!,
                      ),
                    ),
                    child: Text(
                      'Total: ${provider.totalStockCount}/${StocksWatchlistProvider.maxTotal}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: provider.totalStockCount >= StocksWatchlistProvider.maxTotal
                            ? AppColors.loss
                            : (isDark ? AppColors.darkSubtext : AppColors.lightSubtext),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (watchlists.length >= 3 && _tabController != null) ...[
            // Tab bar for 3 watchlists
            Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkCard : AppColors.lightBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabController,
                isScrollable: false,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: isDark ? AppColors.accent : AppColors.neon,
                ),
                labelColor: Colors.white,
                unselectedLabelColor:
                    isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
                tabs: watchlists.map((wl) {
                  final count = wl.stockSymbols.length;
                  return Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(wl.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$count',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),

            // Tab content
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: List.generate(watchlists.length, (idx) {
                  return _StocksSignalTable(
                    watchlistIndex: idx,
                    watchlist: watchlists[idx],
                    onAddStock: () => _showAddStockDialog(idx),
                    onRemoveStock: (symbol) => provider.removeStock(idx, symbol),
                    isDark: isDark,
                    isAdmin: isAdmin,
                  );
                }),
              ),
            ),
          ] else ...[
            const Expanded(
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Signal Table per Watchlist ──────────────────────────────────────────────

class _StocksSignalTable extends StatefulWidget {
  final int watchlistIndex;
  final dynamic watchlist;
  final VoidCallback onAddStock;
  final Function(String) onRemoveStock;
  final bool isDark;
  final bool isAdmin;

  const _StocksSignalTable({
    required this.watchlistIndex,
    required this.watchlist,
    required this.onAddStock,
    required this.onRemoveStock,
    required this.isDark,
    this.isAdmin = false,
  });

  @override
  State<_StocksSignalTable> createState() => _StocksSignalTableState();
}

class _StocksSignalTableState extends State<_StocksSignalTable> {
  final DecisionEngine _engine = DecisionEngine();
  final Map<String, StockSignalSummary> _signals = {};
  bool _isLoading = false;
  Timer? _signalTimer;
  Timer? _priceTimer;
  bool _priceRefreshing = false;

  // Sorting state
  String _sortBy = 'default'; // 'default', 'rating_asc', 'rating_desc', 'date_asc', 'date_desc'

  // Interval / timeframe state
  int _selectedIntervalIndex = _defaultIntervalIndex;
  _Interval get _currentInterval => _intervals[_selectedIntervalIndex];

  @override
  void initState() {
    super.initState();
    _computeSignals();
    _signalTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _computeSignals();
    });
    _priceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _refreshPrices();
    });
  }

  @override
  void didUpdateWidget(_StocksSignalTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldSym = (oldWidget.watchlist.stockSymbols as List<String>);
    final newSym = (widget.watchlist.stockSymbols as List<String>);
    if (oldSym.length != newSym.length) _computeSignals();
  }

  @override
  void dispose() {
    _signalTimer?.cancel();
    _priceTimer?.cancel();
    super.dispose();
  }

  Future<void> _computeSignals() async {
    final symbols = (widget.watchlist.stockSymbols as List<String>);
    if (symbols.isEmpty) return;
    if (mounted) setState(() => _isLoading = true);

    try {
      final interval = _currentInterval;
      final livePrices = await ZerodhaSignalService.fetchLivePrices(symbols);
      final ohlcMap = await ZerodhaSignalService.fetchCandlesBulk(
        symbols,
        days: interval.lookbackDays,
        interval: interval.kiteInterval,
      );

      final newSignals = <String, StockSignalSummary>{};
      for (final sym in symbols) {
        var candles = ohlcMap[sym] ?? [];
        final price = livePrices[sym] ?? 0.0;
        if (candles.length < 30) {
          candles = OhlcData.generateDemoData(basePrice: price > 0 ? price : 1000);
        }
        newSignals[sym] = _engine.generateSignal(
          symbol: sym,
          name: NseStocks.bySymbol(sym)?.name ?? sym,
          ohlcData: candles,
          currentPrice: price,
        );
      }

      if (mounted) {
        setState(() {
          _signals
            ..clear()
            ..addAll(newSignals);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshPrices() async {
    if (_priceRefreshing || _signals.isEmpty) return;
    _priceRefreshing = true;
    try {
      final symbols = _signals.keys.toList();
      final prices = await ZerodhaSignalService.fetchLivePrices(symbols);
      if (mounted && prices.isNotEmpty) {
        setState(() {
          for (final sym in symbols) {
            final p = prices[sym];
            if (p != null && _signals.containsKey(sym)) {
              _signals[sym]!.currentPrice = p;
            }
          }
        });
      }
    } catch (_) {}
    _priceRefreshing = false;
  }

  Color _signalColor(String s) {
    if (s == 'Buy') return AppColors.profit;
    if (s == 'Sell') return AppColors.loss;
    return AppColors.neutral;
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



  /// Get the latest signal date across all indicators for a signal summary
  DateTime? _latestSignalDate(StockSignalSummary sig) {
    DateTime? latest;
    for (final ind in sig.allIndicators) {
      if (ind.signalDate != null) {
        if (latest == null || ind.signalDate!.isAfter(latest)) {
          latest = ind.signalDate;
        }
      }
    }
    return latest;
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '—';
    return DateFormat('dd-MM-yyyy').format(dt);
  }

  // Column widths
  static const double _wSl     = 40;
  static const double _wStock  = 100;
  static const double _wLTP    = 80;
  static const double _wInd    = 70;   // for each indicator column
  static const double _wRating = 55;
  static const double _wDec    = 85;
  static const double _wDate   = 90;
  static const double _wDel    = 36;

  @override
  Widget build(BuildContext context) {
    final rawSymbols = widget.watchlist.stockSymbols as List<String>;

    // Apply sorting
    final symbols = List<String>.from(rawSymbols);
    if (_sortBy != 'default' && _signals.isNotEmpty) {
      symbols.sort((a, b) {
        final sigA = _signals[a];
        final sigB = _signals[b];
        if (sigA == null && sigB == null) return 0;
        if (sigA == null) return 1;
        if (sigB == null) return -1;

        switch (_sortBy) {
          case 'rating_asc':
            return sigA.totalScore.compareTo(sigB.totalScore);
          case 'rating_desc':
            return sigB.totalScore.compareTo(sigA.totalScore);
          case 'date_asc':
          case 'date_desc':
            final dateA = _latestSignalDate(sigA);
            final dateB = _latestSignalDate(sigB);
            if (dateA == null && dateB == null) return 0;
            if (dateA == null) return 1;
            if (dateB == null) return -1;
            return _sortBy == 'date_asc'
                ? dateA.compareTo(dateB)
                : dateB.compareTo(dateA);
          default:
            return 0;
        }
      });
    }

    return Column(
      children: [
        // Actions bar
        Row(
          children: [
            Text(
              '${symbols.length} / ${StocksWatchlistProvider.maxPerWatchlist} stocks',
              style: TextStyle(
                color: widget.isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
              ),
            ),
            const SizedBox(width: 12),
            // Sort dropdown
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: widget.isDark ? AppColors.darkCard : AppColors.lightBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: widget.isDark ? AppColors.darkCardBorder : Colors.grey[300]!,
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _sortBy,
                  isDense: true,
                  dropdownColor: widget.isDark ? AppColors.darkCard : AppColors.lightCard,
                  style: TextStyle(
                    fontSize: 12,
                    color: widget.isDark ? Colors.white : Colors.black87,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'default', child: Text('Sort: Default')),
                    DropdownMenuItem(value: 'rating_desc', child: Text('Rating: High → Low')),
                    DropdownMenuItem(value: 'rating_asc', child: Text('Rating: Low → High')),
                    DropdownMenuItem(value: 'date_desc', child: Text('Signal Date: Recent')),
                    DropdownMenuItem(value: 'date_asc', child: Text('Signal Date: Oldest')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _sortBy = v);
                  },
                ),
              ),
            ),
            const Spacer(),
            if (widget.isAdmin)
              ElevatedButton.icon(
                onPressed: widget.onAddStock,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Stock'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  textStyle: const TextStyle(fontSize: 13),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        // Interval selector
        Row(
          children: [
            Text(
              'Interval:',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: widget.isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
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
                          setState(() => _selectedIntervalIndex = i);
                          _computeSignals();
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.accent
                                : (widget.isDark ? AppColors.darkCard : AppColors.lightCard),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: selected
                                  ? AppColors.accent
                                  : (widget.isDark ? AppColors.darkCardBorder : Colors.grey.shade300),
                            ),
                          ),
                          child: Text(
                            _intervals[i].label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? Colors.white
                                  : (widget.isDark ? AppColors.darkText : AppColors.lightText),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
            if (_isLoading) ...[
              const SizedBox(width: 6),
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),

        if (symbols.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.candlestick_chart_outlined, size: 64,
                      color: widget.isDark ? AppColors.darkSubtext : AppColors.lightSubtext),
                  const SizedBox(height: 16),
                  const Text('No stocks in this watchlist',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: widget.onAddStock,
                    child: const Text('Add Stock'),
                  ),
                ],
              ),
            ),
          )
        else if (_isLoading)
          const Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Computing signals from Zerodha...'),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: widget.isDark ? AppColors.darkCard : AppColors.lightCard,
                borderRadius: BorderRadius.circular(16),
                border: widget.isDark
                    ? Border.all(color: AppColors.darkCardBorder)
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  children: [
                    // Frozen header
                    Container(
                      color: widget.isDark
                          ? AppColors.darkBg.withOpacity(0.7)
                          : AppColors.lightBg,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          _hCell('Sl.No',       _wSl),
                          _hCell('Stock',       _wStock),
                          _hCell('LTP',         _wLTP),
                          _hCell('SuperTrend',  _wInd),
                          _hCell('HA',          _wInd),
                          _hCell('MACD',        _wInd),
                          _hCell('SAR',         _wInd),
                          _hCell('TSI',         _wInd),
                          _hCell('SMA',         _wInd),
                          _hCell('Swing',       _wInd),
                          _hCell('Rating',      _wRating),
                          _hCell('Decision',    _wDec),
                          _hCell('Latest Signal Date', _wDate + 10),
                          if (widget.isAdmin) _hCell('',            _wDel),
                        ]),
                      ),
                    ),
                    const Divider(height: 1),
                    // Data rows
                    Expanded(
                      child: SingleChildScrollView(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Column(
                            children: List.generate(symbols.length, (i) {
                              final symbol = symbols[i];
                              final sig = _signals[symbol];

                              // Find the latest signal date across all indicators
                              final latestDate = sig != null ? _latestSignalDate(sig) : null;

                              final dc = sig != null
                                  ? _decisionColor(sig.decision)
                                  : AppColors.neutral;

                              return Container(
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: widget.isDark
                                          ? AppColors.darkCardBorder
                                          : Colors.grey[200]!,
                                      width: 0.5,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    // Sl.No
                                    _dCell('${i + 1}', _wSl),
                                    // Stock (hyperlink)
                                    SizedBox(
                                      width: _wStock,
                                      height: 44,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: InkWell(
                                            onTap: () => Navigator.pushNamed(
                                              context,
                                              AppRoutes.stockSignalDetail,
                                              arguments: symbol,
                                            ),
                                            child: Text(
                                              symbol,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: widget.isDark
                                                    ? AppColors.neon
                                                    : AppColors.accent,
                                                decoration: TextDecoration.underline,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    // LTP
                                    _dCell(
                                      sig != null && sig.currentPrice > 0
                                          ? Formatters.currency(sig.currentPrice)
                                          : '—',
                                      _wLTP,
                                    ),
                                    // Indicator columns: SuperTrend, HA, MACD, SAR, EMA, TSI, SMA, Swing
                                    // EMA maps to sma50 (closest EMA-like in the model)
                                    ..._buildIndicatorCells(sig),
                                    // Rating
                                    SizedBox(
                                      width: _wRating,
                                      height: 44,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 6),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: sig != null
                                              ? Builder(builder: (_) {
                                                  final buyCount = sig.allIndicators.where((i) => i.signal == 'Buy').length;
                                                  final sellCount = 7 - buyCount;
                                                  final isBuy = buyCount > sellCount;
                                                  return Text(
                                                    '${isBuy ? buyCount : sellCount}/7',
                                                    style: TextStyle(
                                                      fontWeight: FontWeight.w800,
                                                      fontSize: 13,
                                                      color: dc,
                                                    ),
                                                  );
                                                })
                                              : const Text('—', style: TextStyle(fontSize: 11)),
                                        ),
                                      ),
                                    ),
                                    // Decision
                                    SizedBox(
                                      width: _wDec,
                                      height: 44,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: sig != null
                                              ? Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 7, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: dc.withOpacity(0.12),
                                                    borderRadius: BorderRadius.circular(5),
                                                  ),
                                                  child: Text(
                                                    sig.decision,
                                                    style: TextStyle(
                                                      color: dc,
                                                      fontWeight: FontWeight.w700,
                                                      fontSize: 11,
                                                    ),
                                                  ),
                                                )
                                              : const Text('—', style: TextStyle(fontSize: 11)),
                                        ),
                                      ),
                                    ),
                                    // Latest Signal Date
                                    _dCell(_formatDate(latestDate), _wDate + 10),
                                    // Remove button (admin only)
                                    if (widget.isAdmin)
                                      SizedBox(
                                        width: _wDel,
                                        height: 44,
                                        child: IconButton(
                                          icon: const Icon(Icons.close, size: 16),
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(),
                                          onPressed: () => widget.onRemoveStock(symbol),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            }),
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
    );
  }

  /// Build the 7 indicator cells for a row
  /// Maps: SuperTrend, HA, MACD, SAR, TSI, SMA, Swing
  List<Widget> _buildIndicatorCells(StockSignalSummary? sig) {
    if (sig == null) {
      return List.generate(7, (_) => _dCell('—', _wInd));
    }

    // Order: SuperTrend, HA, MACD, SAR, TSI, SMA, Swing
    final indicators = [
      sig.supertrend,
      sig.haMovingAvg,
      sig.macd,
      sig.sar,
      sig.tsi,
      sig.sma50,
      sig.swing,
    ];

    return indicators.map((ind) {
      return SizedBox(
        width: _wInd,
        height: 44,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: _signalColor(ind.signal).withOpacity(0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              ind.signal,
              style: TextStyle(
                color: _signalColor(ind.signal),
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }).toList();
  }

  Widget _hCell(String text, double width) => SizedBox(
    width: width,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
      ),
    ),
  );

  Widget _dCell(String text, double width, {bool bold = false}) => SizedBox(
    width: width,
    height: 44,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    ),
  );
}
