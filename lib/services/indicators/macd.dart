import '../../models/ohlc_data.dart';

/// MACD (Moving Average Convergence Divergence) Calculator
class MACDCalculator {
  final int fastPeriod;
  final int slowPeriod;
  final int signalPeriod;

  MACDCalculator({
    this.fastPeriod = 12,
    this.slowPeriod = 26,
    this.signalPeriod = 9,
  });

  /// Calculate MACD for OHLC data
  /// Returns: macdLine, signalLine, histogram, signal (Bullish/Bearish)
  List<Map<String, dynamic>> calculate(List<OhlcData> data) {
    if (data.length < slowPeriod + signalPeriod) return [];

    final closes = data.map((d) => d.close).toList();
    final fastEma = _calculateEMA(closes, fastPeriod);
    final slowEma = _calculateEMA(closes, slowPeriod);

    // MACD Line = Fast EMA - Slow EMA
    final macdLine = <double>[];
    for (int i = 0; i < closes.length; i++) {
      if (i < slowPeriod - 1) {
        macdLine.add(0);
      } else {
        macdLine.add(fastEma[i] - slowEma[i]);
      }
    }

    // Signal Line = EMA of MACD Line
    final validMacd = macdLine.sublist(slowPeriod - 1);
    final signalLine = _calculateEMA(validMacd, signalPeriod);

    final results = <Map<String, dynamic>>[];
    final startIdx = slowPeriod - 1 + signalPeriod - 1;

    for (int i = startIdx; i < data.length; i++) {
      final macd = macdLine[i];
      final signal = signalLine[i - (slowPeriod - 1)];
      final histogram = macd - signal;

      results.add({
        'date': data[i].date,
        'macd': double.parse(macd.toStringAsFixed(4)),
        'signal': double.parse(signal.toStringAsFixed(4)),
        'histogram': double.parse(histogram.toStringAsFixed(4)),
        'trend': histogram > 0 ? 'Bullish' : 'Bearish',
        'close': data[i].close,
      });
    }

    return results;
  }

  /// Get the latest MACD signal with signal change date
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
    final ema = List<double>.filled(data.length, 0);
    final multiplier = 2.0 / (period + 1);

    // SMA for the first period
    double sum = 0;
    for (int i = 0; i < period && i < data.length; i++) {
      sum += data[i];
    }
    ema[period - 1] = sum / period;

    // EMA for rest
    for (int i = period; i < data.length; i++) {
      ema[i] = (data[i] - ema[i - 1]) * multiplier + ema[i - 1];
    }

    return ema;
  }
}
