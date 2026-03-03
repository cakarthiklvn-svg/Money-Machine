import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../config/routes.dart';
import '../../models/stock_data.dart';
import '../../models/ohlc_data.dart';
import '../../models/signal_data.dart';
import '../../services/decision_engine.dart';
import '../../services/zerodha_signal_service.dart';
import '../../providers/watchlist_provider.dart';
import '../../utils/formatters.dart';
import '../../utils/csv_exporter.dart';

class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({super.key});

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen>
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

  void _showCreateDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Watchlist'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'Watchlist name'),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (controller.text.isNotEmpty) {
                context.read<WatchlistProvider>().createWatchlist(controller.text);
                Navigator.pop(ctx);
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showAddStockDialog(String watchlistId) {
    final controller = TextEditingController();
    final allStocks = StockData.demoData;

    showDialog(
      context: context,
      builder: (ctx) {
        String filter = '';
        return StatefulBuilder(builder: (ctx, setDialogState) {
          final filtered = allStocks.where((s) {
            final q = filter.toLowerCase();
            return s.symbol.toLowerCase().contains(q) || s.name.toLowerCase().contains(q);
          }).toList();

          return AlertDialog(
            title: const Text('Add Stock'),
            content: SizedBox(
              width: 300,
              height: 400,
              child: Column(
                children: [
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      hintText: 'Search stocks...',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setDialogState(() => filter = v),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final stock = filtered[i];
                        return ListTile(
                          title: Text(stock.symbol),
                          subtitle: Text(stock.name, style: const TextStyle(fontSize: 12)),
                          trailing: Text(Formatters.percent(stock.pctChange),
                              style: TextStyle(
                                  color: stock.isPositive ? AppColors.profit : AppColors.loss,
                                  fontWeight: FontWeight.w600)),
                          onTap: () {
                            context.read<WatchlistProvider>().addStock(watchlistId, stock.symbol);
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final wlProvider = context.watch<WatchlistProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final watchlists = wlProvider.watchlists;

    if (watchlists.isNotEmpty) _syncTabController(watchlists.length);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Watchlists',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              ElevatedButton.icon(
                onPressed: _showCreateDialog,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (watchlists.isNotEmpty && _tabController != null) ...[
            Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkCard : AppColors.lightBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: isDark ? AppColors.accent : AppColors.neon,
                ),
                labelColor: Colors.white,
                unselectedLabelColor: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
                tabs: watchlists.map((wl) => Tab(text: wl.name)).toList(),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: watchlists.map((wl) {
                  return _WatchlistSignalTable(
                    watchlist: wl,
                    onAddStock: () => _showAddStockDialog(wl.id),
                    onRemoveStock: (symbol) => wlProvider.removeStock(wl.id, symbol),
                    onDelete: () => wlProvider.deleteWatchlist(wl.id),
                    isDark: isDark,
                  );
                }).toList(),
              ),
            ),
          ] else ...[
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bookmark_outline, size: 64,
                        color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext),
                    const SizedBox(height: 16),
                    const Text('No watchlists yet',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    const Text('Tap "New" to create one'),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Watchlist signal table — uses Zerodha API for candles + live prices
class _WatchlistSignalTable extends StatefulWidget {
  final dynamic watchlist;
  final VoidCallback onAddStock;
  final Function(String) onRemoveStock;
  final VoidCallback onDelete;
  final bool isDark;

  const _WatchlistSignalTable({
    required this.watchlist,
    required this.onAddStock,
    required this.onRemoveStock,
    required this.onDelete,
    required this.isDark,
  });

  @override
  State<_WatchlistSignalTable> createState() => _WatchlistSignalTableState();
}

class _WatchlistSignalTableState extends State<_WatchlistSignalTable> {
  final DecisionEngine _engine = DecisionEngine();
  final Map<String, StockSignalSummary> _signals = {};
  bool _isLoading = false;
  Timer? _signalTimer;  // every 30s — recompute signals
  Timer? _priceTimer;   // every 1s  — update live prices only
  bool _priceRefreshing = false;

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
  void didUpdateWidget(_WatchlistSignalTable oldWidget) {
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
      // Fetch live prices first
      final livePrices = await ZerodhaSignalService.fetchLivePrices(symbols);

      // Fetch candles from Zerodha
      final ohlcMap = await ZerodhaSignalService.fetchCandlesBulk(symbols, days: 365);

      final newSignals = <String, StockSignalSummary>{};
      for (final sym in symbols) {
        var candles = ohlcMap[sym] ?? [];
        final price = livePrices[sym] ?? 0.0;
        if (candles.length < 30) {
          candles = OhlcData.generateDemoData(basePrice: price > 0 ? price : 1000);
        }
        newSignals[sym] = _engine.generateSignal(
          symbol: sym,
          name: sym,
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

  Color _plColor(double pl) {
    if (pl > 0) return AppColors.profit;
    if (pl < 0) return AppColors.loss;
    return AppColors.neutral;
  }

  // Column widths
  static const double _wStock   = 90;
  static const double _wInd     = 95;
  static const double _wSig     = 55;
  static const double _wSPrice  = 80;
  static const double _wDate    = 82;
  static const double _wTime    = 72;
  static const double _wCurr    = 80;
  static const double _wPL      = 68;
  static const double _wScore   = 50;
  static const double _wDec     = 85;
  static const double _wDel     = 36;

  @override
  Widget build(BuildContext context) {
    final symbols = widget.watchlist.stockSymbols as List<String>;

    return Column(
      children: [
        // Actions bar
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('${symbols.length} stocks',
                style: TextStyle(
                    color: widget.isDark ? AppColors.darkSubtext : AppColors.lightSubtext)),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () async {
                    final exportData = _signals.values.expand((s) {
                      final best = s.allIndicators.reduce((a, b) {
                        if (a.signalDate == null) return b;
                        if (b.signalDate == null) return a;
                        return a.signalDate!.isAfter(b.signalDate!) ? a : b;
                      });
                      final pl = best.profitLoss(s.currentPrice);
                      return [{
                        'symbol': s.symbol,
                        'indicator': best.name,
                        'signal': best.signal,
                        'signalPrice': best.signalPrice ?? 0,
                        'signalDate': best.signalDate != null ? Formatters.date(best.signalDate!) : '',
                        'signalTime': best.signalTime ?? '',
                        'currentPrice': s.currentPrice,
                        'pl': pl,
                        'score': s.totalScore,
                        'decision': s.decision,
                      }];
                    }).toList();
                    await CsvExporter.exportWatchlist(widget.watchlist.name, exportData);
                  },
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Export'),
                ),
                TextButton.icon(
                  onPressed: widget.onAddStock,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Stock'),
                ),
                TextButton.icon(
                  onPressed: widget.onDelete,
                  icon: const Icon(Icons.delete_outline, size: 16, color: AppColors.loss),
                  label: const Text('Delete', style: TextStyle(color: AppColors.loss)),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (symbols.isEmpty)
          Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('No stocks in this watchlist'),
            const SizedBox(height: 8),
            ElevatedButton(onPressed: widget.onAddStock, child: const Text('Add Stock')),
          ])))
        else if (_isLoading)
          const Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            CircularProgressIndicator(), SizedBox(height: 12),
            Text('Fetching Zerodha candles...'),
          ])))
        else
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: widget.isDark ? AppColors.darkCard : AppColors.lightCard,
                borderRadius: BorderRadius.circular(16),
                border: widget.isDark ? Border.all(color: AppColors.darkCardBorder) : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  children: [
                    // Frozen header
                    Container(
                      color: widget.isDark ? AppColors.darkBg.withOpacity(0.7) : AppColors.lightBg,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          _hCell('Stock',       _wStock),
                          _hCell('Indicator',   _wInd),
                          _hCell('Signal',      _wSig),
                          _hCell('Sig. Price',  _wSPrice),
                          _hCell('Sig. Date',   _wDate),
                          _hCell('Sig. Time',   _wTime),
                          _hCell('Current',     _wCurr),
                          _hCell('P/L',         _wPL),
                          _hCell('Score',       _wScore),
                          _hCell('Decision',    _wDec),
                          _hCell('',            _wDel),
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
                            children: symbols.map((symbol) {
                              final sig = _signals[symbol];
                              IndicatorSignal? best;
                              if (sig != null) {
                                best = sig.allIndicators.reduce((a, b) {
                                  if (a.signalDate == null) return b;
                                  if (b.signalDate == null) return a;
                                  return a.signalDate!.isAfter(b.signalDate!) ? a : b;
                                });
                              }
                              final pl = (sig != null && best != null)
                                  ? best.profitLoss(sig.currentPrice) : 0.0;
                              final plStr = pl == 0 ? '--' : '${pl > 0 ? '+' : ''}${pl.toStringAsFixed(2)}';
                              final dc = sig != null ? _decisionColor(sig.decision) : AppColors.neutral;

                              return Container(
                                decoration: BoxDecoration(border: Border(bottom: BorderSide(
                                  color: widget.isDark ? AppColors.darkCardBorder : Colors.grey[200]!,
                                  width: 0.5,
                                ))),
                                child: Row(children: [
                                  // Stock (clickable)
                                  SizedBox(width: _wStock, height: 44,
                                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
                                      child: Align(alignment: Alignment.centerLeft,
                                        child: InkWell(
                                          onTap: () => Navigator.pushNamed(context, AppRoutes.stockDetail, arguments: symbol),
                                          child: Text(symbol, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                                            color: widget.isDark ? AppColors.neon : AppColors.accent,
                                            decoration: TextDecoration.underline)),
                                        ),
                                      ),
                                    ),
                                  ),
                                  _dCell(best?.name ?? '--', _wInd, bold: true),
                                  // Signal badge
                                  SizedBox(width: _wSig, height: 44,
                                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                                      child: best != null
                                          ? Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: _signalColor(best.signal).withOpacity(0.12),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(best.signal, style: TextStyle(
                                                  color: _signalColor(best.signal), fontWeight: FontWeight.w700, fontSize: 11),
                                                  textAlign: TextAlign.center))
                                          : const Text('—', style: TextStyle(fontSize: 11)),
                                    ),
                                  ),
                                  _dCell(best?.signalPrice != null ? '₹${Formatters.number(best!.signalPrice!)}' : '--', _wSPrice),
                                  _dCell(best?.signalDate != null ? Formatters.signalDate(best!.signalDate!) : '--', _wDate),
                                  _dCell(best?.signalTime ?? '--', _wTime),
                                  _dCell(sig != null && sig.currentPrice > 0 ? Formatters.currency(sig.currentPrice) : '--', _wCurr),
                                  // P/L
                                  SizedBox(width: _wPL, height: 44,
                                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
                                      child: Align(alignment: Alignment.centerLeft,
                                        child: Text(plStr, style: TextStyle(color: _plColor(pl), fontWeight: FontWeight.w700, fontSize: 12))))),
                                  // Score
                                  SizedBox(width: _wScore, height: 44,
                                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6),
                                      child: Align(alignment: Alignment.centerLeft,
                                        child: sig != null
                                            ? Text('${sig.totalScore}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: dc))
                                            : const Text('—', style: TextStyle(fontSize: 11)),
                                      ))),
                                  // Decision
                                  SizedBox(width: _wDec, height: 44,
                                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
                                      child: Align(alignment: Alignment.centerLeft,
                                        child: sig != null
                                            ? Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: dc.withOpacity(0.12),
                                                  borderRadius: BorderRadius.circular(5),
                                                ),
                                                child: Text(sig.decision, style: TextStyle(color: dc, fontWeight: FontWeight.w700, fontSize: 11)))
                                            : const Text('—', style: TextStyle(fontSize: 11)),
                                      ))),
                                  // Remove
                                  SizedBox(width: _wDel, height: 44,
                                    child: IconButton(
                                      icon: const Icon(Icons.close, size: 16),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () => widget.onRemoveStock(symbol),
                                    )),
                                ]),
                              );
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
    );
  }

  Widget _hCell(String text, double width) => SizedBox(
    width: width,
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))));

  Widget _dCell(String text, double width, {bool bold = false}) => SizedBox(
    width: width, height: 44,
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Align(alignment: Alignment.centerLeft,
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: bold ? FontWeight.w600 : FontWeight.w400)))));
}
