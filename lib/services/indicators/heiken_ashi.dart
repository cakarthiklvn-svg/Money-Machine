import '../../models/ohlc_data.dart';

/// Smoothed Heiken Ashi Calculator
/// Based on Pine Script: Pre-smooth OHLC with EMA(10), compute HA, post-smooth with EMA(10)
/// Buy = haClose crosses over haOpen; Sell = haClose crosses under haOpen
class HeikenAshiCalculator {
  final int smoothLength;
  final int afterSmoothLength;

  HeikenAshiCalculator({this.smoothLength = 10, this.afterSmoothLength = 10});

  /// Calculate EMA for a list of doubles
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

  /// Calculate Smoothed Heiken Ashi
  List<Map<String, dynamic>> calculate(List<OhlcData> data) {
    if (data.length < smoothLength + afterSmoothLength + 2) return [];

    // Step 1: Pre-smooth OHLC with EMA
    final opens = data.map((d) => d.open).toList();
    final highs = data.map((d) => d.high).toList();
    final lows = data.map((d) => d.low).toList();
    final closes = data.map((d) => d.close).toList();

    final smoothOpen = _calculateEMA(opens, smoothLength);
    final smoothHigh = _calculateEMA(highs, smoothLength);
    final smoothLow = _calculateEMA(lows, smoothLength);
    final smoothClose = _calculateEMA(closes, smoothLength);

    // Step 2: Compute Heiken Ashi from smoothed data
    final haOpen = List<double>.filled(data.length, 0);
    final haHigh = List<double>.filled(data.length, 0);
    final haLow = List<double>.filled(data.length, 0);
    final haClose = List<double>.filled(data.length, 0);

    final startIdx = smoothLength - 1;

    for (int i = startIdx; i < data.length; i++) {
      haClose[i] = (smoothOpen[i] + smoothHigh[i] + smoothLow[i] + smoothClose[i]) / 4;

      if (i == startIdx) {
        haOpen[i] = (smoothOpen[i] + smoothClose[i]) / 2;
      } else {
        haOpen[i] = (haOpen[i - 1] + haClose[i - 1]) / 2;
      }

      haHigh[i] = [smoothHigh[i], haOpen[i], haClose[i]].reduce((a, b) => a > b ? a : b);
      haLow[i] = [smoothLow[i], haOpen[i], haClose[i]].reduce((a, b) => a < b ? a : b);
    }

    // Step 3: Post-smooth HA values with EMA
    final validHaOpen = haOpen.sublist(startIdx);
    final validHaHigh = haHigh.sublist(startIdx);
    final validHaLow = haLow.sublist(startIdx);
    final validHaClose = haClose.sublist(startIdx);

    final postOpen = _calculateEMA(validHaOpen, afterSmoothLength);
    final postHigh = _calculateEMA(validHaHigh, afterSmoothLength);
    final postLow = _calculateEMA(validHaLow, afterSmoothLength);
    final postClose = _calculateEMA(validHaClose, afterSmoothLength);

    // Step 4: Generate signals — crossover/crossunder of close vs open
    final results = <Map<String, dynamic>>[];
    final resultStartIdx = afterSmoothLength - 1;

    for (int i = resultStartIdx; i < postClose.length; i++) {
      final dataIdx = i + startIdx;
      if (dataIdx >= data.length) break;

      final c = postClose[i];
      final o = postOpen[i];
      final prevC = i > 0 ? postClose[i - 1] : c;
      final prevO = i > 0 ? postOpen[i - 1] : o;

      // Crossover: c crosses above o
      final buySignal = c > o && prevC <= prevO;
      // Crossunder: c crosses below o
      final sellSignal = c < o && prevC >= prevO;

      // Current state: bullish if close > open
      final trend = c > o ? 'Bullish' : 'Bearish';
      final signal = c > o ? 'Buy' : 'Sell';

      results.add({
        'date': data[dataIdx].date,
        'haOpen': double.parse(o.toStringAsFixed(2)),
        'haHigh': double.parse(postHigh[i].toStringAsFixed(2)),
        'haLow': double.parse(postLow[i].toStringAsFixed(2)),
        'haClose': double.parse(c.toStringAsFixed(2)),
        'haMA': double.parse(c.toStringAsFixed(2)),
        'close': data[dataIdx].close,
        'trend': trend,
        'signal': signal,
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
    final currentSignal = latest['signal'];
    DateTime signalDate = results.first['date'];
    double signalPrice = results.first['close'];

    for (int i = results.length - 2; i >= 0; i--) {
      if (results[i]['signal'] != currentSignal) {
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
}
