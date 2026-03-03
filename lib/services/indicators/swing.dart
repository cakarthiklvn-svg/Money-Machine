import '../../models/ohlc_data.dart';

/// Swing Staircase Strategy Calculator
/// Based on Pine Script: highest/lowest over period, support/resistance crossover
/// Period = round(5.5) = 6
class SwingCalculator {
  final int period;

  SwingCalculator({this.period = 6});

  List<Map<String, dynamic>> calculate(List<OhlcData> data) {
    if (data.length < period + 2) return [];

    final results = <Map<String, dynamic>>[];

    // Calculate resistance (highest high) and support (lowest low)
    List<double> res = List<double>.filled(data.length, 0);
    List<double> sup = List<double>.filled(data.length, 0);

    for (int i = period - 1; i < data.length; i++) {
      double maxHigh = data[i].high;
      double minLow = data[i].low;
      for (int j = i - period + 1; j <= i; j++) {
        if (data[j].high > maxHigh) maxHigh = data[j].high;
        if (data[j].low < minLow) minLow = data[j].low;
      }
      res[i] = maxHigh;
      sup[i] = minLow;
    }

    // Determine direction and active level
    int avn = 0; // 1 = uptrend, -1 = downtrend
    
    for (int i = period; i < data.length; i++) {
      // avd: direction change
      int avd = 0;
      if (data[i].close > res[i - 1]) {
        avd = 1;
      } else if (data[i].close < sup[i - 1]) {
        avd = -1;
      }

      if (avd != 0) {
        avn = avd;
      }

      // Active level (support in uptrend, resistance in downtrend)
      final supres = avn == 1 ? sup[i] : res[i];

      // Check for crossover/crossunder relative to previous staircase level
      final prevLevel = avn == 1 ? sup[i - 1] : res[i - 1];
      final buySignal = data[i].close > supres && data[i - 1].close <= prevLevel;
      final sellSignal = data[i].close < supres && data[i - 1].close >= prevLevel;

      // Current signal based on position relative to staircase
      final signal = data[i].close > supres ? 'Buy' : 'Sell';

      results.add({
        'date': data[i].date,
        'supres': double.parse(supres.toStringAsFixed(2)),
        'close': data[i].close,
        'signal': signal,
        'direction': avn,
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
