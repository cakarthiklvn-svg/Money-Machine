import '../../models/ohlc_data.dart';

/// Parabolic SAR (Stop and Reverse) Calculator
/// Based on Pine Script: close-based reversal logic
/// start=0.02, increment=0.02, maximum=0.2
class SARCalculator {
  final double accelerationStart;
  final double accelerationIncrement;
  final double accelerationMax;

  SARCalculator({
    this.accelerationStart = 0.02,
    this.accelerationIncrement = 0.02,
    this.accelerationMax = 0.2,
  });

  List<Map<String, dynamic>> calculate(List<OhlcData> data) {
    if (data.length < 3) return [];

    final results = <Map<String, dynamic>>[];

    // Initialize using Pine Script logic
    int trendDir = data[1].close > data[0].open ? 1 : -1;
    double af = accelerationStart;
    double ep = trendDir == 1 ? data[0].high : data[0].low;
    double psar = trendDir == 1 ? data[0].low : data[0].high;
    int trendBars = 0;

    for (int i = 1; i < data.length; i++) {
      // Check if PSAR switches direction (close-based)
      bool longToShort = trendDir == 1 && data[i].close <= psar;
      bool shortToLong = trendDir == -1 && data[i].close >= psar;
      bool trendChange = (i == 1) || longToShort || shortToLong;

      // Update trend direction
      if (longToShort) {
        trendDir = -1;
      } else if (shortToLong) {
        trendDir = 1;
      }

      // Update trend bars
      if (longToShort) {
        trendBars = -1;
      } else if (shortToLong) {
        trendBars = 1;
      } else {
        trendBars = trendDir == 1 ? trendBars + 1 : trendBars - 1;
      }

      // Update AF
      if (trendChange) {
        af = accelerationStart;
      } else if ((trendDir == 1 && data[i].high > ep) ||
                 (trendDir == -1 && data[i].low < ep)) {
        af = (af + accelerationIncrement).clamp(0, accelerationMax);
      }

      // Update EP
      if (trendChange) {
        ep = trendDir == 1 ? data[i].high : data[i].low;
      } else {
        ep = trendDir == 1
            ? (data[i].high > ep ? data[i].high : ep)
            : (data[i].low < ep ? data[i].low : ep);
      }

      // Update PSAR
      if (trendChange) {
        // On trend change, PSAR = previous EP
        psar = trendDir == 1
            ? (i > 1 ? _getPrevEp(data, i, -1) : data[i].low)
            : (i > 1 ? _getPrevEp(data, i, 1) : data[i].high);
        // Use ep from before trend change
        if (longToShort || shortToLong) {
          psar = ep; // EP was calculated before update but after direction, so use previous
        }
      } else {
        psar = psar + af * (ep - psar);
      }

      results.add({
        'date': data[i].date,
        'sar': double.parse(psar.toStringAsFixed(2)),
        'close': data[i].close,
        'signal': trendDir == 1 ? 'Buy' : 'Sell',
        'trendBars': trendBars,
      });
    }

    return results;
  }

  double _getPrevEp(List<OhlcData> data, int i, int prevDir) {
    if (prevDir == 1) {
      double maxHigh = data[0].high;
      for (int j = 0; j < i; j++) {
        if (data[j].high > maxHigh) maxHigh = data[j].high;
      }
      return maxHigh;
    } else {
      double minLow = data[0].low;
      for (int j = 0; j < i; j++) {
        if (data[j].low < minLow) minLow = data[j].low;
      }
      return minLow;
    }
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
