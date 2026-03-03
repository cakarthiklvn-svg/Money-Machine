import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../config/routes.dart';
import '../../models/index_data.dart';
import '../../models/signal_data.dart';
import '../../providers/market_provider.dart';
import '../../services/decision_engine.dart';
import '../../services/zerodha_kite_service.dart';
import '../../utils/formatters.dart';

// ─── Interval Model ────────────────────────────────────────────────────────

class _Interval {
  final String label;
  final String kiteInterval; // Zerodha API interval string
  final int lookbackDays;    // How many calendar days to fetch

  const _Interval({
    required this.label,
    required this.kiteInterval,
    required this.lookbackDays,
  });
}

const _intervals = [
  _Interval(label: '1m',  kiteInterval: 'minute',   lookbackDays: 60),   // Zerodha max: 60 days
  _Interval(label: '3m',  kiteInterval: '3minute',  lookbackDays: 100),  // Zerodha max: 100 days
  _Interval(label: '5m',  kiteInterval: '5minute',  lookbackDays: 100),  // Zerodha max: 100 days
  _Interval(label: '15m', kiteInterval: '15minute', lookbackDays: 200),  // Zerodha max: 200 days
  _Interval(label: '30m', kiteInterval: '30minute', lookbackDays: 200),  // Zerodha max: 200 days
  _Interval(label: '1D',  kiteInterval: 'day',      lookbackDays: 1095), // 3 years
  _Interval(label: '1W',  kiteInterval: 'week',     lookbackDays: 1095), // 3 years
];

const _defaultIntervalIndex = 2; // 5m

// ─── Zerodha Instrument Tokens for Indices ─────────────────────────────────
// These are fixed NSE index tokens from Zerodha
const _nifty50Token  = 256265;
const _bankNiftyToken = 260105;

// ─── Dashboard Screen ──────────────────────────────────────────────────────

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIntervalIndex = _defaultIntervalIndex;

  StockSignalSummary? _niftySignal;
  StockSignalSummary? _bankNiftySignal;
  bool _isLoadingSignals = false;
  String? _signalError;

  // Auto-refresh timers
  Timer? _signalTimer;   // 30s — re-fetch candles & recompute signals
  Timer? _ltpTimer;      // 1s  — update LTP + P/L from MarketProvider

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadSignals();
    });

    // Signal recomputation every 30 seconds
    _signalTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && !_isLoadingSignals) _loadSignals(silent: true);
    });

    // LTP update every 1 second from MarketProvider
    _ltpTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _updateLTP();
    });
  }

  @override
  void dispose() {
    _signalTimer?.cancel();
    _ltpTimer?.cancel();
    super.dispose();
  }

  _Interval get _currentInterval => _intervals[_selectedIntervalIndex];

  /// Update LTP from MarketProvider live quotes (runs every 1s)
  void _updateLTP() {
    final market = context.read<MarketProvider>();
    bool changed = false;

    for (final idx in market.indices) {
      if (idx.name == 'NIFTY 50' && _niftySignal != null && idx.lastPrice > 0) {
        if (_niftySignal!.currentPrice != idx.lastPrice) {
          _niftySignal!.currentPrice = idx.lastPrice;
          changed = true;
        }
      }
      if (idx.name == 'NIFTY BANK' && _bankNiftySignal != null && idx.lastPrice > 0) {
        if (_bankNiftySignal!.currentPrice != idx.lastPrice) {
          _bankNiftySignal!.currentPrice = idx.lastPrice;
          changed = true;
        }
      }
    }

    if (changed) setState(() {});
  }

  Future<void> _loadSignals({bool silent = false}) async {
    final isConfigured = await ZerodhaKiteService.isConfigured();
    if (!isConfigured) {
      if (mounted) {
        setState(() {
          _signalError = 'not_configured';
          _isLoadingSignals = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoadingSignals = true;
        if (!silent) {
          _signalError = null;
          _niftySignal = null;
          _bankNiftySignal = null;
        }
      });
    }

    final interval = _currentInterval;
    final to = DateTime.now();
    final from = to.subtract(Duration(days: interval.lookbackDays));

    try {
      // Fetch both in parallel
      final results = await Future.wait([
        ZerodhaKiteService.fetchHistoricalData(
          instrumentToken: _nifty50Token,
          from: from,
          to: to,
          interval: interval.kiteInterval,
        ),
        ZerodhaKiteService.fetchHistoricalData(
          instrumentToken: _bankNiftyToken,
          from: from,
          to: to,
          interval: interval.kiteInterval,
        ),
      ]);

      final niftyOhlc = results[0];
      final bankOhlc  = results[1];

      if (!mounted) return;

      if (niftyOhlc.isEmpty && bankOhlc.isEmpty) {
        setState(() {
          _signalError = 'no_data';
          _isLoadingSignals = false;
        });
        return;
      }

      final engine = DecisionEngine();

      // Use live LTP from MarketProvider if available
      final market = context.read<MarketProvider>();
      double niftyLtp = niftyOhlc.isNotEmpty ? niftyOhlc.last.close : 0;
      double bankLtp  = bankOhlc.isNotEmpty  ? bankOhlc.last.close  : 0;
      for (final idx in market.indices) {
        if (idx.name == 'NIFTY 50' && idx.lastPrice > 0) niftyLtp = idx.lastPrice;
        if (idx.name == 'NIFTY BANK' && idx.lastPrice > 0) bankLtp = idx.lastPrice;
      }

      StockSignalSummary? niftySignal;
      StockSignalSummary? bankSignal;

      if (niftyOhlc.isNotEmpty) {
        niftySignal = engine.generateSignal(
          symbol: 'NIFTY 50',
          name: 'NIFTY 50',
          ohlcData: niftyOhlc,
          currentPrice: niftyLtp,
        );
      }

      if (bankOhlc.isNotEmpty) {
        bankSignal = engine.generateSignal(
          symbol: 'NIFTY BANK',
          name: 'NIFTY BANK',
          ohlcData: bankOhlc,
          currentPrice: bankLtp,
        );
      }

      if (mounted) {
        setState(() {
          _niftySignal    = niftySignal;
          _bankNiftySignal = bankSignal;
          _isLoadingSignals = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _signalError = 'error: $e';
          _isLoadingSignals = false;
        });
      }
    }
  }

  void _onIntervalChanged(int index) {
    if (_selectedIntervalIndex == index) return;
    setState(() => _selectedIntervalIndex = index);
    _loadSignals();
  }


  @override
  Widget build(BuildContext context) {
    final market = context.watch<MarketProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RefreshIndicator(
      onRefresh: () async {
        await market.refreshIndices();
        await _loadSignals();
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Market Overview',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      market.dataSource,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.darkSubtext
                            : AppColors.lightSubtext,
                      ),
                    ),
                  ],
                ),
                _LiveBadge(isLive: market.dataSource.contains('Live')),
              ],
            ),

            const SizedBox(height: 8),

            // ── Index Price Cards ────────────────────────────────────
            if (market.indices.isEmpty)
              _NotConfiguredCard(isDark: isDark)
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: constraints.maxWidth > 700 ? 5.0 : 4.5,
                    ),
                    itemCount: market.indices.length,
                    itemBuilder: (context, i) =>
                        _IndexCard(data: market.indices[i]),
                  );
                },
              ),

            const SizedBox(height: 10),

            // ── Interval Selector ────────────────────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'Signals — Interval:',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.darkSubtext
                        : AppColors.lightSubtext,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: List.generate(_intervals.length, (i) {
                        final selected = i == _selectedIntervalIndex;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: GestureDetector(
                            onTap: () => _onIntervalChanged(i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppColors.accent
                                    : (isDark
                                        ? AppColors.darkCard
                                        : AppColors.lightCard),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.accent
                                      : (isDark
                                          ? AppColors.darkCardBorder
                                          : Colors.grey.shade300),
                                ),
                              ),
                              child: Text(
                                _intervals[i].label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? Colors.white
                                      : (isDark
                                          ? AppColors.darkText
                                          : AppColors.lightText),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
                if (_isLoadingSignals) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 8),

            // ── Signal Tables ────────────────────────────────────────
            if (_signalError == 'not_configured')
              _NotConfiguredCard(isDark: isDark, forSignals: true)
            else if (_signalError != null && _signalError!.startsWith('error'))
              _ErrorCard(message: _signalError!, isDark: isDark, onRetry: _loadSignals)
            else if (_signalError == 'no_data')
              _NoDataCard(isDark: isDark)
            else if (_isLoadingSignals)
              _LoadingCard(isDark: isDark)
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 900;
                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildSignalSection(context,
                              'NIFTY 50 — ${_currentInterval.label}',
                              _niftySignal, isDark),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildSignalSection(context,
                              'BANK NIFTY — ${_currentInterval.label}',
                              _bankNiftySignal, isDark),
                        ),
                      ],
                    );
                  } else {
                    return Column(
                      children: [
                        _buildSignalSection(context,
                            'NIFTY 50 — ${_currentInterval.label}',
                            _niftySignal, isDark),
                        const SizedBox(height: 16),
                        _buildSignalSection(context,
                            'BANK NIFTY — ${_currentInterval.label}',
                            _bankNiftySignal, isDark),
                      ],
                    );
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSignalSection(
    BuildContext context,
    String title,
    StockSignalSummary? signal,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        if (signal != null)
          _IndexSignalTable(signal: signal, isDark: isDark)
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkCard : AppColors.lightCard,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: Text('No data returned for this interval.',
                  style: TextStyle(fontSize: 12)),
            ),
          ),
      ],
    );
  }
}

// ─── Live Badge ─────────────────────────────────────────────────────────────

class _LiveBadge extends StatelessWidget {
  final bool isLive;
  const _LiveBadge({required this.isLive});

  @override
  Widget build(BuildContext context) {
    final color = isLive ? AppColors.profit : AppColors.neutral;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            isLive ? 'LIVE' : 'OFFLINE',
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Index Card ──────────────────────────────────────────────────────────────

class _IndexCard extends StatelessWidget {
  final IndexData data;
  const _IndexCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPositive = data.isPositive;
    final hasData = data.lastPrice > 0;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        border: Border.all(
          color: hasData
              ? (isPositive
                  ? AppColors.profit.withOpacity(0.3)
                  : AppColors.loss.withOpacity(0.3))
              : (isDark ? AppColors.darkCardBorder : Colors.grey.shade200),
          width: 1.5,
        ),
        boxShadow: hasData
            ? [
                BoxShadow(
                  color: (isPositive ? AppColors.profit : AppColors.loss)
                      .withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: hasData
                      ? (isPositive ? AppColors.profit : AppColors.loss)
                      : Colors.grey,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  data.name,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          Text(
            hasData ? Formatters.number(data.lastPrice) : '—',
            style: TextStyle(
             fontSize: 15,
              fontWeight: FontWeight.w800,
              color: isDark ? AppColors.darkText : AppColors.lightText,
            ),
          ),
          if (hasData)
            Row(
              children: [
                Icon(
                  isPositive ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 11,
                  color: isPositive ? AppColors.profit : AppColors.loss,
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    '${Formatters.changeWithSign(data.change)} (${Formatters.percent(data.pctChange)})',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isPositive ? AppColors.profit : AppColors.loss,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          else
            Text(
              'Configure Zerodha API',
              style: TextStyle(
                fontSize: 10,
                color: (isDark ? AppColors.darkSubtext : AppColors.lightSubtext)
                    .withValues(alpha: 0.7),
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Not Configured Card ─────────────────────────────────────────────────────

class _NotConfiguredCard extends StatelessWidget {
  final bool isDark;
  final bool forSignals;
  const _NotConfiguredCard({required this.isDark, this.forSignals = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.accent.withOpacity(0.3),
        ),
      ),
      child: Column(
        children: [
          Icon(Icons.api_outlined, size: 40, color: AppColors.accent.withOpacity(0.7)),
          const SizedBox(height: 12),
          const Text(
            'Zerodha API Not Configured',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 6),
          Text(
            forSignals
                ? 'Open Settings (⚙) to add your Zerodha API Key and Access Token.\nSignals will load automatically once configured.'
                : 'Open Settings (⚙) to add your Zerodha API Key and Access Token.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.zerodhaSettings),
            icon: const Icon(Icons.settings_outlined, size: 16),
            label: const Text('Go to Settings'),
          ),
        ],
      ),
    );
  }
}

// ─── Loading / Error / No Data Cards ─────────────────────────────────────────

class _LoadingCard extends StatelessWidget {
  final bool isDark;
  const _LoadingCard({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Center(child: CircularProgressIndicator()),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  final bool isDark;
  final VoidCallback? onRetry;
  const _ErrorCard({required this.message, required this.isDark, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.loss.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: AppColors.loss, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message.replaceFirst('error: ', ''),
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}

class _NoDataCard extends StatelessWidget {
  final bool isDark;
  const _NoDataCard({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'No data returned from Zerodha for this interval.\n'
        'Note: intraday data (1m/3m/5m/15m/30m) is only available '
        'during market hours or for recent trading days.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
        ),
      ),
    );
  }
}

// ─── Signal Table ─────────────────────────────────────────────────────────────

class _IndexSignalTable extends StatelessWidget {
  final StockSignalSummary signal;
  final bool isDark;

  const _IndexSignalTable({required this.signal, required this.isDark});

  Color _signalColor(String sig) {
    if (sig == 'Buy') return AppColors.profit;
    if (sig == 'Sell') return AppColors.loss;
    return AppColors.neutral;
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '—';
    return Formatters.signalDate(dt);
  }

  @override
  Widget build(BuildContext context) {
    final indicators = signal.allIndicators;
    const names = ['SuperTrend', 'HA', 'MACD', 'SAR', 'TSI', 'SMA', 'Swing'];

    // Score summary
    final totalScore = signal.totalScore;
    final maxScore = signal.allIndicators.length;
    final buyCount = signal.allIndicators.where((i) => i.signal == 'Buy').length;
    final sellCount = maxScore - buyCount;
    final overallBuy = buyCount > sellCount;
    final overallColor = overallBuy ? AppColors.profit : AppColors.loss;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(12),
        border: isDark ? Border.all(color: AppColors.darkCardBorder) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Score header bar
          Container(
            decoration: BoxDecoration(
              color: overallColor.withOpacity(0.1),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: overallColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: overallColor.withOpacity(0.4)),
                  ),
                  child: Text(
                    overallBuy ? '▲ BUY' : '▼ SELL',
                    style: TextStyle(
                      color: overallColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Score: ${overallBuy ? buyCount : sellCount} / $maxScore',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.darkSubtext
                        : AppColors.lightSubtext,
                  ),
                ),
                const Spacer(),
                Text(
                  'LTP ${Formatters.number(signal.currentPrice)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          // Indicator table
          ClipRRect(
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(12)),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateColor.resolveWith(
                  (states) => isDark
                      ? AppColors.darkBg.withOpacity(0.7)
                      : AppColors.lightBg,
                ),
                columnSpacing: 8,
                horizontalMargin: 6,
                dataRowMinHeight: 22,
                dataRowMaxHeight: 26,
                headingRowHeight: 26,
                columns: [
                  const DataColumn(
                    label: Text('',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 11)),
                  ),
                  ...List.generate(
                    indicators.length,
                    (i) => DataColumn(
                      label: Text(
                        names[i],
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 11),
                      ),
                    ),
                  ),
                ],
                rows: [
                  // Row 1: Alert
                  DataRow(cells: [
                    const DataCell(Text('Alert',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 11))),
                    ...indicators.map((ind) => DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: _signalColor(ind.signal)
                                  .withOpacity(0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              ind.signal,
                              style: TextStyle(
                                color: _signalColor(ind.signal),
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        )),
                  ]),
                  // Row 2: Signal Price
                  DataRow(cells: [
                    const DataCell(Text('Sig. Price',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 11))),
                    ...indicators.map((ind) => DataCell(
                          Text(
                            ind.signalPrice != null
                                ? Formatters.number(ind.signalPrice!)
                                : '—',
                            style: const TextStyle(fontSize: 11),
                          ),
                        )),
                  ]),
                  // Row 3: Signal Date
                  DataRow(cells: [
                    const DataCell(Text('Sig. Date',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 11))),
                    ...indicators.map((ind) => DataCell(
                          Text(
                            _formatDate(ind.signalDate),
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? AppColors.darkSubtext
                                  : AppColors.lightSubtext,
                            ),
                          ),
                        )),
                  ]),
                  // Row 4: Signal Time
                  DataRow(cells: [
                    const DataCell(Text('Sig. Time',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 11))),
                    ...indicators.map((ind) => DataCell(
                          Text(
                            ind.signalTime?.isNotEmpty == true
                                ? ind.signalTime!
                                : '—',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? AppColors.darkSubtext
                                  : AppColors.lightSubtext,
                            ),
                          ),
                        )),
                  ]),
                  // Row 5: P / L
                  DataRow(cells: [
                    const DataCell(Text('P / L',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 11))),
                    ...indicators.map((ind) {
                      if (ind.signalPrice == null || ind.signal == 'Neutral') {
                        return const DataCell(Text('\u2014',
                            style: TextStyle(fontSize: 11)));
                      }
                      final pl = ind.profitLoss(signal.currentPrice);
                      final isProfit = pl >= 0;
                      final plColor =
                          isProfit ? AppColors.profit : AppColors.loss;
                      final sign = isProfit ? '+' : '';
                      return DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: plColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '$sign${Formatters.number(pl)}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: plColor,
                            ),
                          ),
                        ),
                      );
                    }),
                  ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
