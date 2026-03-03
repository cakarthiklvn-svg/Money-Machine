import '../../models/ohlc_data.dart';

/// True Strength Index (TSI) Calculator
/// Based on Pine Script: R=7, S=27, U=1, Signal=7
/// Triple EMA smoothing with state-based buy/sell signals
class TSICalculator {
  final int rPeriod;   // First smoothing period
  final int sPeriod;   // Second smoothing period
  final int uPeriod;   // Third smoothing period
  final int signalPeriod;

  TSICalculator({
    this.rPeriod = 7,
    this.sPeriod = 27,
    this.uPeriod = 1,
    this.signalPeriod = 7,
  });

  List<Map<String, dynamic>> calculate(List<OhlcData> data) {
    if (data.length < sPeriod + rPeriod + uPeriod + 2) return [];

    // Price momentum (close - close[1])
    final mtm = <double>[];
    final absMtm = <double>[];
    for (int i = 1; i < data.length; i++) {
      mtm.add(data[i].close - data[i - 1].close);
      absMtm.add((data[i].close - data[i - 1].close).abs());
    }

    // Triple EMA of momentum: EMA(EMA(EMA(Mtm, r), s), u)
    final emaMtm1 = _calculateEMA(mtm, rPeriod);
    final emaMtm2 = _calculateEMA(emaMtm1, sPeriod);
    final emaMtm3 = _calculateEMA(emaMtm2, uPeriod);

    // Triple EMA of absolute momentum
    final emaAbsMtm1 = _calculateEMA(absMtm, rPeriod);
    final emaAbsMtm2 = _calculateEMA(emaAbsMtm1, sPeriod);
    final emaAbsMtm3 = _calculateEMA(emaAbsMtm2, uPeriod);

    // TSI = 100 * (numerator / denominator)
    final tsiValues = <double>[];
    for (int i = 0; i < emaMtm3.length; i++) {
      if (emaAbsMtm3[i] != 0) {
        tsiValues.add(100 * emaMtm3[i] / emaAbsMtm3[i]);
      } else {
        tsiValues.add(0);
      }
    }

    // Signal Line = EMA of TSI
    final signalLine = _calculateEMA(tsiValues, signalPeriod);

    final results = <Map<String, dynamic>>[];
    final offset = data.length - tsiValues.length;

    // State-based buy/sell tracking (as per Pine Script)
    String tradeState = 'sell'; // Start with sell so first valid is buy

    for (int i = signalPeriod - 1; i < tsiValues.length; i++) {
      final dataIdx = i + offset;
      if (dataIdx >= data.length || dataIdx < 0) continue;

      final tsi = tsiValues[i];
      final signal = signalLine[i];

      // TSI color logic: rising = green, falling = red
      final tsiRising = i > 0 && tsiValues[i] > tsiValues[i - 1];
      final signalRising = i > 0 && signalLine[i] > signalLine[i - 1];

      // Buy condition: both TSI and signal line are rising
      final buyCondition = tsiRising && signalRising;
      // Sell condition: both TSI and signal line are falling
      final sellCondition = !tsiRising && !signalRising;

      // One-time signal (state machine)
      bool buySignal = buyCondition && tradeState == 'sell';
      bool sellSignal = sellCondition && tradeState == 'buy';

      if (buySignal) tradeState = 'buy';
      if (sellSignal) tradeState = 'sell';

      // Current trend based on trade state
      final trend = tradeState == 'buy' ? 'Bullish' : 'Bearish';

      results.add({
        'date': data[dataIdx].date,
        'tsi': double.parse(tsi.toStringAsFixed(4)),
        'signal': double.parse(signal.toStringAsFixed(4)),
        'close': data[dataIdx].close,
        'trend': trend,
        'buySignal': buySignal,
        'sellSignal': sellSignal,
      });
    }

    return results;
  }

  Map<String, dynamic>? getLatestSignal(List<OhlcData> data) {
    final results = calculate(data);
    if (results.isEmpty) return null;

    final latest = results.last;
    final currentTrend = latest['trend'];
    DateTime signalDate = results.first['date'];
    double signalPrice = results.first['close'];

    for (int i = results.length - 2; i >= 0; i--) {
      if (results[i]['trend'] != currentTrend) {
        signalDate = results[i + 1]['date'];
        signalPrice = results[i + 1]['close'];
        break;
      }
    }

    return {
      ...latest,
      'signalDate': signalDate,
      'signalTime': _formatTime(signalDate),
      'signalPrice': signalPrice,
    };
  }

  /// Format DateTime to IST 12-hour format (hh:mm AM/PM)
  static String _formatTime(DateTime dt) {
    final ist = dt.toUtc().add(const Duration(hours: 5, minutes: 30));
    final h24 = ist.hour;
    final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    final ampm = h24 >= 12 ? 'PM' : 'AM';
    final m = ist.minute.toString().padLeft(2, '0');
    return '$h12:$m $ampm';
  }

  List<double> _calculateEMA(List<double> data, int period) {
    if (data.length < period) return List<double>.from(data);

    final ema = List<double>.filled(data.length, 0);
    final multiplier = 2.0 / (period + 1);

    double sum = 0;
    for (int i = 0; i < period; i++) {
      sum += data[i];
    }
    ema[period - 1] = sum / period;

    for (int i = period; i < data.length; i++) {
      ema[i] = (data[i] - ema[i - 1]) * multiplier + ema[i - 1];
    }

    return ema;
  }
}
