import '../../models/ohlc_data.dart';

/// SMA 50 Calculator
/// Based on Pine Script: SMA(50), signal = rising/falling direction
/// upTrend = sma > sma[1] → Buy; downTrend = sma < sma[1] → Sell
class SMACalculator {
  final int period;

  SMACalculator({this.period = 50});

  /// Calculate SMA values
  List<Map<String, dynamic>> calculate(List<OhlcData> data) {
    if (data.length < period + 1) return [];

    final results = <Map<String, dynamic>>[];

    // Calculate all SMA values first
    final smaValues = <double>[];
    for (int i = 0; i < data.length; i++) {
      if (i < period - 1) {
        smaValues.add(0);
        continue;
      }
      double sum = 0;
      for (int j = i - period + 1; j <= i; j++) {
        sum += data[j].close;
      }
      smaValues.add(sum / period);
    }

    // Generate signals based on SMA direction (rising/falling)
    for (int i = period; i < data.length; i++) {
      final sma = smaValues[i];
      final prevSma = smaValues[i - 1];

      // Signal based on SMA direction, not price vs SMA
      final upTrend = sma > prevSma;
      final signal = upTrend ? 'Buy' : 'Sell';

      results.add({
        'date': data[i].date,
        'sma': double.parse(sma.toStringAsFixed(2)),
        'close': data[i].close,
        'signal': signal,
        'upTrend': upTrend,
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
