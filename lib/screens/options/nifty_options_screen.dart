import 'dart:async';
import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/ohlc_data.dart';
import '../../models/signal_data.dart';
import '../../services/decision_engine.dart';
import '../../services/zerodha_kite_service.dart';
import '../../services/zerodha_signal_service.dart';
import '../../utils/formatters.dart';

// ─── Interval ─────────────────────────────────────────────────────────────────

class _IV {
  final String label;
  final String kite;
  final int lookbackDays;
  const _IV(this.label, this.kite, this.lookbackDays);
}

const _ivs = [
  _IV('1m',  'minute',   60),    // Zerodha max: 60 days
  _IV('3m',  '3minute',  100),   // Zerodha max: 100 days
  _IV('5m',  '5minute',  100),   // Zerodha max: 100 days
  _IV('15m', '15minute', 200),   // Zerodha max: 200 days
  _IV('30m', '30minute', 200),   // Zerodha max: 200 days
  _IV('1D',  'day',      1095),  // 3 years
  _IV('1W',  'week',     1095),  // 3 years
];

const _defaultIV   = 2; // 5m
const _nifty50Token = 256265;
const _indNames = ['SuperTrend', 'HA', 'MACD', 'SAR', 'TSI', 'SMA', 'Swing'];

// ─── Per-option state ─────────────────────────────────────────────────────────

class _OState {
  StockSignalSummary? signal;
  bool loading = false;
  String? error;
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class NiftyOptionsScreen extends StatefulWidget {
  const NiftyOptionsScreen({super.key});
  @override
  State<NiftyOptionsScreen> createState() => _NiftyOptionsScreenState();
}

class _NiftyOptionsScreenState extends State<NiftyOptionsScreen>
    with WidgetsBindingObserver {
  // Spot
  int _ivIdx = _defaultIV;
  StockSignalSummary? _spotSignal;
  bool  _spotLoading = false;
  String? _spotError;

  // Expiries fetched from Zerodha
  List<DateTime> _expiries        = [];
  int            _expiryIdx       = 0;
  bool           _expiriesLoading = false;
  String?        _expiryError;

  // Strike offset
  bool _auto = true;
  int  _step = 0;

  // 4 option states: [0]=ATM CE, [1]=ATM PE, [2]=ATM+50 CE, [3]=ATM-50 PE
  final List<_OState> _os = List.generate(4, (_) => _OState());

  // Track currently loaded option parameters for live LTP updates
  List<int>?    _curStrikes;
  List<String>? _curTypes;
  DateTime?     _curExpiry;
  bool          _optionLtpRefreshing = false;

  Timer? _signalTimer;  // 30s — re-fetch candles & recompute signals
  Timer? _ltpTimer;     // 1s  — update live LTP + P/L

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadExpiries();
      await _loadSpot();
      if (_spotSignal != null) await _loadOptions();
    });

    // Signal recomputation every 30 seconds
    _signalTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _refreshAll();
    });

    // LTP update every 1 second (separate from signal recompute)
    _ltpTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        _updateSpotLTP();
        _updateOptionLTPs();
      }
    });
  }

  /// Auto-reload when user returns to the app (e.g. after saving credentials)
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _loadExpiries().then((_) async {
        await _loadSpot();
        if (_spotSignal != null) await _loadOptions();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _signalTimer?.cancel();
    _ltpTimer?.cancel();
    super.dispose();
  }

  /// Fetch latest NIFTY 50 LTP from Zerodha quote API and update P/L
  Future<void> _updateSpotLTP() async {
    if (_spotSignal == null) return;
    try {
      final prices = await ZerodhaSignalService.fetchLivePrices(['NIFTY 50']);
      final ltp = prices['NIFTY 50'];
      if (ltp != null && ltp > 0 && mounted && _spotSignal!.currentPrice != ltp) {
        setState(() {
          _spotSignal!.currentPrice = ltp;
        });
      }
    } catch (_) {}
  }

  /// Fetch latest option LTPs from Zerodha and update P/L for all 4 options
  Future<void> _updateOptionLTPs() async {
    if (_optionLtpRefreshing) return;
    if (_curStrikes == null || _curTypes == null || _curExpiry == null) return;
    _optionLtpRefreshing = true;
    try {
      bool changed = false;
      await Future.wait(List.generate(4, (i) async {
        if (_os[i].signal == null) return;
        try {
          final ltp = await ZerodhaKiteService.fetchNiftyOptionLTP(
            expiry: _curExpiry!,
            strike: _curStrikes![i],
            type:   _curTypes![i],
          );
          if (ltp != null && ltp > 0 && mounted &&
              _os[i].signal!.currentPrice != ltp) {
            _os[i].signal!.currentPrice = ltp;
            changed = true;
          }
        } catch (_) {}
      }));
      if (changed && mounted) setState(() {});
    } finally {
      _optionLtpRefreshing = false;
    }
  }

  // ── Load real expiry dates from Zerodha NFO instruments ──────────────────

  Future<void> _loadExpiries() async {
    if (!mounted) return;
    setState(() { _expiriesLoading = true; _expiryError = null; });
    try {
      final ok = await ZerodhaKiteService.isConfigured();
      if (!ok) {
        if (mounted) setState(() {
          _expiryError = 'not_configured';
          _expiriesLoading = false;
        });
        return;
      }
      final exp = await ZerodhaKiteService.fetchNiftyOptionExpiries();
      if (mounted) {
        setState(() {
          _expiries        = exp;
          _expiryIdx       = 0;
          _expiryError     = exp.isEmpty ? 'no_expiries' : null;
          _expiriesLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _expiryError     = 'Error fetching expiries: $e';
          _expiriesLoading = false;
        });
      }
    }
  }

  // ── Spot ────────────────────────────────────────────────────────────────

  Future<void> _loadSpot() async {
    if (!mounted) return;
    final ok = await ZerodhaKiteService.isConfigured();
    if (!ok) {
      if (mounted) setState(() { _spotError = 'not_configured'; _spotLoading = false; });
      return;
    }
    if (mounted) setState(() { _spotLoading = true; _spotError = null; });

    final iv   = _ivs[_ivIdx];
    final to   = DateTime.now();
    final from = to.subtract(Duration(days: iv.lookbackDays));
    try {
      final ohlc = await ZerodhaKiteService.fetchHistoricalData(
        instrumentToken: _nifty50Token, from: from, to: to, interval: iv.kite,
      );
      if (!mounted) return;
      if (ohlc.isEmpty) { setState(() { _spotError = 'no_data'; _spotLoading = false; }); return; }

      // Get live LTP for accurate P/L and price display
      double ltp = ohlc.last.close;
      try {
        final prices = await ZerodhaSignalService.fetchLivePrices(['NIFTY 50']);
        if (prices['NIFTY 50'] != null && prices['NIFTY 50']! > 0) {
          ltp = prices['NIFTY 50']!;
        }
      } catch (_) {}

      final sig = DecisionEngine().generateSignal(
        symbol: 'NIFTY 50', name: 'NIFTY 50',
        ohlcData: ohlc, currentPrice: ltp,
      );
      if (mounted) setState(() { _spotSignal = sig; _spotLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _spotError = 'Error: $e'; _spotLoading = false; });
    }
  }

  // ── Options ──────────────────────────────────────────────────────────────

  int _atm(double spot) => (spot / 50).round() * 50;

  Future<void> _loadOptions() async {
    if (!mounted || _spotSignal == null || _expiries.isEmpty) return;
    final expiry = _expiries[_expiryIdx.clamp(0, _expiries.length - 1)];
    final base   = _atm(_spotSignal!.currentPrice) + _step * 50;

    // Slot mapping: [0]=ATM CE, [1]=ATM PE, [2]=ATM+50 CE, [3]=ATM-50 PE
    final strikes = [base, base, base + 50, base - 50];
    final types   = ['CE', 'PE', 'CE', 'PE'];

    // Store for live LTP updates
    _curStrikes = strikes;
    _curTypes   = types;
    _curExpiry  = expiry;

    final iv   = _ivs[_ivIdx];
    final to   = DateTime.now();
    // Use Zerodha-approved lookback windows per interval
    final from = to.subtract(Duration(days: iv.lookbackDays));

    if (mounted) setState(() { for (final s in _os) { s.loading = true; s.error = null; } });

    await Future.wait(List.generate(4, (i) async {
      try {
        final ohlc = await ZerodhaKiteService.fetchNiftyOptionHistoricalData(
          expiry: expiry,
          strike: strikes[i],
          type:   types[i],
          from:   from,
          to:     to,
          interval: iv.kite,
        );
        if (!mounted) return;

        // If historical data is available, use it
        if (ohlc.isNotEmpty) {
          // Also try to get live LTP for accurate current price
          double currentPrice = ohlc.last.close;
          try {
            final ltp = await ZerodhaKiteService.fetchNiftyOptionLTP(
              expiry: expiry, strike: strikes[i], type: types[i],
            );
            if (ltp != null && ltp > 0) currentPrice = ltp;
          } catch (_) {}

          _os[i]
            ..signal  = DecisionEngine().generateSignal(
                symbol: '${strikes[i]} ${types[i]}',
                name:   '${strikes[i]} ${types[i]}',
                ohlcData: ohlc,
                currentPrice: currentPrice)
            ..loading = false
            ..error   = null;
          return;
        }

        // Historical data is empty — try live LTP as fallback
        final ltp = await ZerodhaKiteService.fetchNiftyOptionLTP(
          expiry: expiry, strike: strikes[i], type: types[i],
        );
        if (!mounted) return;

        if (ltp != null && ltp > 0) {
          // Build minimal OHLC from LTP so signal table shows something
          final now = DateTime.now();
          final minimalOhlc = List.generate(30, (j) => OhlcData(
            date: now.subtract(Duration(days: 30 - j)),
            open: ltp, high: ltp, low: ltp, close: ltp, volume: 0,
          ));
          _os[i]
            ..signal  = DecisionEngine().generateSignal(
                symbol: '${strikes[i]} ${types[i]}',
                name:   '${strikes[i]} ${types[i]}',
                ohlcData: minimalOhlc,
                currentPrice: ltp)
            ..loading = false
            ..error   = null;
        } else {
          _os[i]
            ..signal  = null
            ..loading = false
            ..error   = 'No data — check Zerodha NFO access';
        }
      } catch (e) {
        if (mounted) {
          _os[i]
            ..loading = false
            ..error   = 'Error: $e';
        }
      }
    }));

    if (mounted) setState(() {});
  }

  Future<void> _refreshAll() async {
    await _loadSpot();
    if (_spotSignal != null) await _loadOptions();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final spot   = _spotSignal?.currentPrice ?? 0;
    final base   = spot > 0 ? _atm(spot) + _step * 50 : 0;
    final expiry = _expiries.isNotEmpty
        ? _expiries[_expiryIdx.clamp(0, _expiries.length - 1)]
        : null;
    final expLabel = expiry != null ? _fmtExpiry(expiry) : '';
    final anyLoading = _spotLoading || _expiriesLoading || _os.any((s) => s.loading);

    return RefreshIndicator(
      onRefresh: () async { await _loadExpiries(); await _refreshAll(); },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Controls ──────────────────────────────────────────────
            _ControlsBar(
              spot: spot,
              expiries: _expiries,
              expiryIdx: _expiryIdx.clamp(0, _expiries.isEmpty ? 0 : _expiries.length - 1),
              expiriesLoading: _expiriesLoading,
              auto: _auto, step: _step, isDark: isDark,
              loading: anyLoading,
              ivs: _ivs,
              ivIdx: _ivIdx,
              onIV: (i) {
                if (_ivIdx == i) return;
                setState(() => _ivIdx = i);
                _refreshAll();
              },
              onExpiry: (i) { setState(() => _expiryIdx = i); _loadOptions(); },
              onAuto:   (v) { setState(() { _auto = v; _step = 0; }); _loadOptions(); },
              onStep:   (v) { setState(() => _step = v); _loadOptions(); },
              onRefresh: () async { await _loadExpiries(); await _refreshAll(); },
            ),
            const SizedBox(height: 4),

            // ── Expiry error banner ────────────────────────────────────
            if (_expiryError != null && !_expiriesLoading) ...[
              GestureDetector(
                onTap: () async {
                  await _loadExpiries();
                  if (_spotSignal == null) await _loadSpot();
                  if (_spotSignal != null) await _loadOptions();
                },
                child: _Banner(
                  isDark: isDark,
                  icon: _expiryError == 'not_configured'
                      ? Icons.api_outlined
                      : _expiryError == 'no_expiries'
                          ? Icons.event_busy
                          : Icons.error_outline,
                  color: _expiryError == 'not_configured'
                      ? AppColors.accent
                      : AppColors.loss,
                  msg: _expiryError == 'not_configured'
                      ? 'Zerodha API not configured — tap to retry after configuring in Settings.'
                      : _expiryError == 'no_expiries'
                          ? 'No upcoming NIFTY option expiries found. Tap to retry.'
                          : _expiryError!,
                ),
              ),
              const SizedBox(height: 6),
            ],

            // ── Interval row removed — merged into ControlsBar above ──

            // ── Table 1: Nifty Spot ───────────────────────────────────
            _SLabel(n: '1', text: 'NIFTY 50 — Spot Signal', isDark: isDark),
            const SizedBox(height: 3),
            if (_spotError == 'not_configured')
              _Banner(isDark: isDark, icon: Icons.api_outlined, color: AppColors.accent,
                  msg: 'Configure Zerodha API in Settings.')
            else if (_spotError == 'no_data')
              _Banner(isDark: isDark, icon: Icons.data_array, color: AppColors.neutral,
                  msg: 'No intraday data returned. Market may be closed — try 1D or refresh during market hours.')
            else if (_spotError != null)
              _Banner(isDark: isDark, icon: Icons.error_outline, color: AppColors.loss,
                  msg: _spotError!)
            else if (_spotLoading && _spotSignal == null)
              _Loader(isDark: isDark)
            else if (_spotSignal != null)
              _SigTable(signal: _spotSignal!, tag: 'SPOT',
                  title: 'NIFTY 50 Spot', isDark: isDark),

            const SizedBox(height: 10),

            // ── Tables 2-5: Options (CE left | PE right, per strike) ──
            if (_expiryError != null && !_expiriesLoading)
              const SizedBox.shrink() // error already shown above
            else if (base > 0) ...[
              // Strike 1: ATM CE | ATM PE
              _SLabel(n: '2–3', text: '$base — CE vs PE  ($expLabel)', isDark: isDark),
              const SizedBox(height: 4),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _optW(0, '$base CE  (${_auto ? 'ATM' : 'Base'})', isDark)),
                const SizedBox(width: 8),
                Expanded(child: _optW(1, '$base PE  (${_auto ? 'ATM' : 'Base'})', isDark)),
              ]),
              const SizedBox(height: 10),

              // Strike 2: ATM+50 CE | ATM-50 PE
              _SLabel(n: '4–5', text: '${base+50}/${base-50} — CE vs PE  ($expLabel)', isDark: isDark),
              const SizedBox(height: 4),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _optW(2, '${base+50} CE  (ATM+50)', isDark)),
                const SizedBox(width: 8),
                Expanded(child: _optW(3, '${base-50} PE  (ATM–50)', isDark)),
              ]),
            ] else if (_spotSignal == null && !_spotLoading)
              _Banner(isDark: isDark, icon: Icons.info_outline, color: AppColors.neutral,
                  msg: 'Option tables will load once Nifty spot price is available.'),
          ],
        ),
      ),
    );
  }

  Widget _optW(int i, String title, bool isDark) {
    final s = _os[i];
    if (s.loading) return _Loader(isDark: isDark);
    if (s.error  != null) return _Banner(isDark: isDark, icon: Icons.error_outline,
        color: AppColors.loss, msg: s.error!);
    if (s.signal == null) return _Loader(isDark: isDark);
    return _SigTable(signal: s.signal!, tag: i.isEven ? 'CE' : 'PE',
        title: title, isDark: isDark);
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static String _fmtExpiry(DateTime d) {
    const ms = ['JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
    return '${d.day.toString().padLeft(2,'0')}${ms[d.month-1]}';
  }
}

// ─── Controls Bar ─────────────────────────────────────────────────────────────

class _ControlsBar extends StatelessWidget {
  final double spot;
  final List<DateTime> expiries;
  final int expiryIdx;
  final bool auto, loading, isDark, expiriesLoading;
  final int step;
  final List<_IV> ivs;
  final int ivIdx;
  final ValueChanged<int> onIV;
  final ValueChanged<int> onExpiry;
  final ValueChanged<bool> onAuto;
  final ValueChanged<int> onStep;
  final VoidCallback onRefresh;

  const _ControlsBar({
    required this.spot, required this.expiries, required this.expiryIdx,
    required this.auto, required this.loading, required this.isDark,
    required this.step, required this.expiriesLoading,
    required this.ivs, required this.ivIdx, required this.onIV,
    required this.onExpiry, required this.onAuto,
    required this.onStep, required this.onRefresh,
  });

  static String _fmt(DateTime d) {
    const ms = ['JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
    return '${d.day.toString().padLeft(2,'0')}${ms[d.month-1]}';
  }

  bool _isMonthly(DateTime d) => d.weekday == DateTime.thursday;

  @override
  Widget build(BuildContext context) {
    final cardBg  = isDark ? AppColors.darkCard : AppColors.lightCard;
    final border  = isDark ? AppColors.darkCardBorder : Colors.grey.shade200;
    final subtext = isDark ? AppColors.darkSubtext : AppColors.lightSubtext;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // ── Row 1: LTP + Exp + Interval chips ─────────────────────────
        Row(children: [
          if (spot > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12)),
              child: Text(Formatters.number(spot), style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11)),
            )
          else
            Text('NIFTY 50', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                color: isDark ? AppColors.darkText : AppColors.lightText)),
          const SizedBox(width: 6),
          Text('Exp:', style: TextStyle(fontSize: 10, color: subtext, fontWeight: FontWeight.w600)),
          const SizedBox(width: 3),
          if (expiriesLoading)
            const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
          else if (expiries.isNotEmpty)
            DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: expiryIdx, isDense: true,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.darkText : AppColors.lightText),
                dropdownColor: cardBg,
                items: List.generate(expiries.length, (i) => DropdownMenuItem(
                  value: i,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(_fmt(expiries[i])),
                    if (_isMonthly(expiries[i]))
                      const Padding(padding: EdgeInsets.only(left: 3),
                        child: Text('M', style: TextStyle(fontSize: 8,
                            color: Colors.amber, fontWeight: FontWeight.w800))),
                  ]),
                )),
                onChanged: (v) { if (v != null) onExpiry(v); },
              ),
            )
          else
            Text('–', style: TextStyle(fontSize: 11, color: subtext)),
          const SizedBox(width: 6),
          // Interval chips inline
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: List.generate(ivs.length, (i) {
                final on = i == ivIdx;
                return Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: GestureDetector(
                    onTap: () => onIV(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: on ? AppColors.accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: on ? AppColors.accent
                            : (isDark ? AppColors.darkCardBorder : Colors.grey.shade300)),
                      ),
                      child: Text(ivs[i].label, style: TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w700,
                        color: on ? Colors.white : (isDark ? AppColors.darkText : AppColors.lightText),
                      )),
                    ),
                  ),
                );
              })),
            ),
          ),
        ]),
        const SizedBox(height: 4),
        // ── Row 2: Auto/Manual + step controls + refresh ───────────────
        Row(children: [
          _Chip(label: 'Auto',   sel: auto,  onTap: () => onAuto(true)),
          const SizedBox(width: 4),
          _Chip(label: 'Manual', sel: !auto, onTap: () => onAuto(false)),
          if (!auto) ...[
            const SizedBox(width: 6),
            GestureDetector(onTap: () => onStep(step - 1),
                child: const Icon(Icons.remove_circle_outline, size: 16, color: AppColors.accent)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('${step > 0 ? '+' : ''}${step * 50}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11))),
            GestureDetector(onTap: () => onStep(step + 1),
                child: const Icon(Icons.add_circle_outline, size: 16, color: AppColors.accent)),
          ],
          const Spacer(),
          GestureDetector(
            onTap: loading ? null : onRefresh,
            child: loading
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.refresh_rounded, size: 16, color: subtext),
          ),
        ]),
      ]),
    );
  }
}


class _Chip extends StatelessWidget {
  final String label;
  final bool sel;
  final VoidCallback onTap;
  const _Chip({required this.label, required this.sel, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: sel ? AppColors.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: sel ? AppColors.accent : AppColors.darkCardBorder),
      ),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
          color: sel ? Colors.white : AppColors.darkSubtext)),
    ),
  );
}

// ─── Interval Row ─────────────────────────────────────────────────────────────

class _IVRow extends StatelessWidget {
  final List<_IV> ivs;
  final int sel;
  final bool isDark;
  final ValueChanged<int> onChanged;
  const _IVRow({required this.ivs, required this.sel, required this.isDark, required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(children: [
    Text('Interval:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
        color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext)),
    const SizedBox(width: 6),
    Expanded(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: List.generate(ivs.length, (i) {
          final on = i == sel;
          return Padding(
            padding: const EdgeInsets.only(right: 5),
            child: GestureDetector(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: on ? AppColors.accent : (isDark ? AppColors.darkCard : AppColors.lightCard),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: on ? AppColors.accent
                      : (isDark ? AppColors.darkCardBorder : Colors.grey.shade300)),
                ),
                child: Text(ivs[i].label, style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w700,
                  color: on ? Colors.white : (isDark ? AppColors.darkText : AppColors.lightText),
                )),
              ),
            ),
          );
        })),
      ),
    ),
  ]);
}

// ─── Section Label ────────────────────────────────────────────────────────────

class _SLabel extends StatelessWidget {
  final String n, text;
  final bool isDark;
  const _SLabel({required this.n, required this.text, required this.isDark});
  @override
  Widget build(BuildContext context) => Row(children: [
    Container(width: 3, height: 13, decoration: BoxDecoration(
        gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 6),
    Text('$n.  $text', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800,
        color: isDark ? AppColors.darkText : AppColors.lightText, letterSpacing: 0.3)),
  ]);
}

// ─── Full Signal Table ────────────────────────────────────────────────────────
// tag: 'SPOT', 'CE', 'PE'

class _SigTable extends StatelessWidget {
  final StockSignalSummary signal;
  final String tag, title;
  final bool isDark;

  const _SigTable({required this.signal, required this.tag,
      required this.title, required this.isDark});

  Color get _accent => tag == 'CE' ? AppColors.profit
      : tag == 'PE' ? AppColors.loss
      : (signal.totalScore > 0 ? AppColors.profit : AppColors.loss);

  @override
  Widget build(BuildContext context) {
    final ind      = signal.allIndicators;
    final score    = signal.totalScore;
    final buyCount = ind.where((i) => i.signal == 'Buy').length;
    final sellCount = ind.length - buyCount;
    final isBuy    = buyCount > sellCount;
    final scoreCol = isBuy ? AppColors.profit : AppColors.loss;
    final headBg   = isDark ? AppColors.darkBg.withValues(alpha: 0.7) : AppColors.lightBg;
    final cardBg   = isDark ? AppColors.darkCard : AppColors.lightCard;
    final border   = isDark ? AppColors.darkCardBorder : Colors.grey.shade200;
    final sub      = isDark ? AppColors.darkSubtext : AppColors.lightSubtext;
    final ac       = _accent;

    return Container(
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border)),
      child: Column(children: [
        // Header
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
          decoration: BoxDecoration(
            color: ac.withValues(alpha: 0.1),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            border: Border(bottom: BorderSide(color: ac.withValues(alpha: 0.2))),
          ),
          child: Row(children: [
            if (tag != 'SPOT')
              Container(
                margin: const EdgeInsets.only(right: 5),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: ac.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4)),
                child: Text(tag, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: ac)),
              ),
            Expanded(child: Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                color: isDark ? AppColors.darkText : AppColors.lightText),
                overflow: TextOverflow.ellipsis)),
            Text('LTP ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: sub)),
            Text(Formatters.number(signal.currentPrice),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: scoreCol,
                    letterSpacing: 0.3)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: scoreCol.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: scoreCol.withValues(alpha: 0.4))),
              child: Text(isBuy ? '▲ BUY $buyCount/${ind.length}'
                  : '▼ SELL $sellCount/${ind.length}',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: scoreCol)),
            ),
          ]),
        ),
        // Table
        ClipRRect(
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateColor.resolveWith((_) => headBg),
              columnSpacing: 8,
              horizontalMargin: 8,
              dataRowMinHeight: 20,
              dataRowMaxHeight: 24,
              headingRowHeight: 24,
              columns: [
                DataColumn(label: Text('', style: TextStyle(fontSize: 10, color: sub))),
                ...List.generate(ind.length, (i) => DataColumn(
                    label: Text(_indNames[i],
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 10)))),
              ],
              rows: [
                _row('Alert', sub, ind.map((i) => DataCell(_Pill(sig: i.signal))).toList()),
                _row('Sig.Price', sub, ind.map((i) => DataCell(Text(
                  i.signalPrice != null ? Formatters.number(i.signalPrice!) : '—',
                  style: const TextStyle(fontSize: 10),
                ))).toList()),
                _row('Sig.Date', sub, ind.map((i) => DataCell(Text(
                  i.signalDate != null ? Formatters.signalDate(i.signalDate!) : '—',
                  style: TextStyle(fontSize: 10, color: sub),
                ))).toList()),
                _row('Sig.Time', sub, ind.map((i) => DataCell(Text(
                  i.signalTime?.isNotEmpty == true ? i.signalTime! : '—',
                  style: TextStyle(fontSize: 10, color: sub),
                ))).toList()),
                _plRow(ind, sub),
              ],
            ),
          ),
        ),
      ]),
    );
  }

  static DataRow _row(String label, Color sub, List<DataCell> cells) => DataRow(cells: [
    DataCell(Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 10, color: sub))),
    ...cells,
  ]);

  DataRow _plRow(List<IndicatorSignal> ind, Color sub) => DataRow(cells: [
    DataCell(Text('P / L', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 10, color: sub))),
    ...ind.map((i) {
      if (i.signalPrice == null || i.signal == 'Neutral') {
        return DataCell(Text('—', style: TextStyle(fontSize: 10, color: sub)));
      }
      final pl  = i.profitLoss(signal.currentPrice);
      final pos = pl >= 0;
      final col = pos ? AppColors.profit : AppColors.loss;
      return DataCell(Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(color: col.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(3)),
        child: Text('${pos ? '+' : ''}${Formatters.number(pl)}',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: col)),
      ));
    }),
  ]);
}

// ─── Pill ────────────────────────────────────────────────────────────────────

class _Pill extends StatelessWidget {
  final String sig;
  const _Pill({required this.sig});
  @override
  Widget build(BuildContext context) {
    final col = sig == 'Buy' ? AppColors.profit
        : sig == 'Sell' ? AppColors.loss : AppColors.neutral;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(color: col.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(4)),
      child: Text(sig, style: TextStyle(color: col, fontWeight: FontWeight.w800, fontSize: 10)),
    );
  }
}

// ─── Loader / Banner ─────────────────────────────────────────────────────────

class _Loader extends StatelessWidget {
  final bool isDark;
  const _Loader({required this.isDark});
  @override
  Widget build(BuildContext context) => Container(
    height: 44, alignment: Alignment.center,
    decoration: BoxDecoration(color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(10)),
    child: const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
  );
}

class _Banner extends StatelessWidget {
  final bool isDark;
  final IconData icon;
  final Color color;
  final String msg;
  const _Banner({required this.isDark, required this.icon, required this.color, required this.msg});
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: isDark ? AppColors.darkCard : AppColors.lightCard,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Row(children: [
      Icon(icon, color: color, size: 15),
      const SizedBox(width: 8),
      Expanded(child: Text(msg, style: TextStyle(fontSize: 11,
          color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext))),
    ]),
  );
}
