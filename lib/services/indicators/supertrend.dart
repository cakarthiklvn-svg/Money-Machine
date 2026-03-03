import 'dart:math';
import '../../models/ohlc_data.dart';

/// SuperTrend Indicator Calculator
/// Based on Pine Script: ATR Period=10, Multiplier=2.0
class SuperTrendCalculator {
  final int period;
  final double multiplier;

  SuperTrendCalculator({this.period = 10, this.multiplier = 2.0});

  /// Calculate SuperTrend for OHLC data
  List<Map<String, dynamic>> calculate(List<OhlcData> data) {
    if (data.length < period + 1) return [];

    final results = <Map<String, dynamic>>[];
    final atr = _calculateATR(data);

    // Final bands and supertrend tracking
    List<double> upperFinal = List<double>.filled(data.length, 0);
    List<double> lowerFinal = List<double>.filled(data.length, 0);
    List<int> trend = List<int>.filled(data.length, 1);
    List<double> supertrend = List<double>.filled(data.length, 0);

    for (int i = period; i < data.length; i++) {
      final hl2 = (data[i].high + data[i].low) / 2;
      double upperBasic = hl2 + multiplier * atr[i];
      double lowerBasic = hl2 - multiplier * atr[i];

      // Final Upper Band
      if (i == period) {
        upperFinal[i] = upperBasic;
      } else {
        upperFinal[i] = (upperBasic < upperFinal[i - 1] || data[i - 1].close > upperFinal[i - 1])
            ? upperBasic
            : upperFinal[i - 1];
      }

      // Final Lower Band
      if (i == period) {
        lowerFinal[i] = lowerBasic;
      } else {
        lowerFinal[i] = (lowerBasic > lowerFinal[i - 1] || data[i - 1].close < lowerFinal[i - 1])
            ? lowerBasic
            : lowerFinal[i - 1];
      }

      // Trend
      if (i == period) {
        trend[i] = 1;
      } else {
        trend[i] = trend[i - 1];
        if (trend[i] == -1 && data[i].close > upperFinal[i - 1]) {
          trend[i] = 1;
        } else if (trend[i] == 1 && data[i].close < lowerFinal[i - 1]) {
          trend[i] = -1;
        }
      }

      // SuperTrend value
      supertrend[i] = trend[i] == 1 ? lowerFinal[i] : upperFinal[i];

      // Signal based on trend change
      bool buySignal = trend[i] == 1 && (i == period || trend[i - 1] == -1);
      bool sellSignal = trend[i] == -1 && (i == period || trend[i - 1] == 1);
      String signal = trend[i] == 1 ? 'Buy' : 'Sell';

      results.add({
        'date': data[i].date,
        'supertrend': double.parse(supertrend[i].toStringAsFixed(2)),
        'signal': signal,
        'close': data[i].close,
        'buySignal': buySignal,
        'sellSignal': sellSignal,
      });
    }

    return results;
  }

  /// Get the latest signal with details
  Map<String, dynamic>? getLatestSignal(List<OhlcData> data) {
    final results = calculate(data);
    if (results.isEmpty) return null;

    final latest = results.last;

    // Find when the signal changed
    String currentSignal = latest['signal'];
    DateTime signalDate = results.first['date'];
    double signalPrice = results.first['close'];

    for (int i = results.length - 2; i >= 0; i--) {
      if (results[i]['signal'] != currentSignal) {
        signalDate = results[i + 1]['date'];
        signalPrice = results[i + 1]['close'];
        break;
      }
    }

    final signalTimeStr = _formatTime(signalDate);
    return {
      'signal': currentSignal,
      'signalDate': signalDate,
      'signalTime': signalTimeStr,
      'signalPrice': signalPrice,
      'currentPrice': latest['close'],
      'supertrend': latest['supertrend'],
      'profitLoss': latest['close'] - signalPrice,
      'profitLossPct': ((latest['close'] - signalPrice) / signalPrice * 100),
    };
  }

  /// Format DateTime to IST 12-hour format (hh:mm AM/PM)
  static String _formatTime(DateTime dt) {
    // Convert to IST (UTC + 5:30)
    final ist = dt.toUtc().add(const Duration(hours: 5, minutes: 30));
    final h24 = ist.hour;
    final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    final ampm = h24 >= 12 ? 'PM' : 'AM';
    final m = ist.minute.toString().padLeft(2, '0');
    return '$h12:$m $ampm';
  }

  List<double> _calculateATR(List<OhlcData> data) {
    final tr = <double>[];
    for (int i = 0; i < data.length; i++) {
      if (i == 0) {
        tr.add(data[i].high - data[i].low);
      } else {
        final hl = data[i].high - data[i].low;
        final hpc = (data[i].high - data[i - 1].close).abs();
        final lpc = (data[i].low - data[i - 1].close).abs();
        tr.add([hl, hpc, lpc].reduce(max));
      }
    }

    // ATR using Wilder's smoothing
    final atr = List<double>.filled(data.length, 0);
    double sum = 0;
    for (int i = 0; i < period && i < tr.length; i++) {
      sum += tr[i];
    }
    atr[period - 1] = sum / period;

    for (int i = period; i < tr.length; i++) {
      atr[i] = (atr[i - 1] * (period - 1) + tr[i]) / period;
    }

    return atr;
  }
}
