/// OHLC candle data for technical indicator calculation
class OhlcData {
  final DateTime date;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  OhlcData({
    required this.date,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    this.volume = 0,
  });

  factory OhlcData.fromMap(Map<String, dynamic> map) {
    return OhlcData(
      date: DateTime.parse(map['date']),
      open: (map['o'] ?? map['open'] ?? 0).toDouble(),
      high: (map['h'] ?? map['high'] ?? 0).toDouble(),
      low: (map['l'] ?? map['low'] ?? 0).toDouble(),
      close: (map['c'] ?? map['close'] ?? 0).toDouble(),
      volume: (map['v'] ?? map['volume'] ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toMap() => {
        'date': date.toIso8601String(),
        'o': open,
        'h': high,
        'l': low,
        'c': close,
        'v': volume,
      };

  /// Generate demo OHLC data for a stock (200 days)
  /// Uses deterministic randomization based on basePrice to create
  /// realistic, varied price patterns (not uniformly up or down)
  static List<OhlcData> generateDemoData({
    double basePrice = 1000.0,
    int days = 200,
  }) {
    final List<OhlcData> data = [];
    double currentPrice = basePrice;
    final now = DateTime.now();

    // Seed based on basePrice for deterministic but varied patterns
    int seed = (basePrice * 100).toInt();

    for (int i = days; i >= 0; i--) {
      final date = now.subtract(Duration(days: i));
      // Skip weekends
      if (date.weekday == 6 || date.weekday == 7) continue;

      // Deterministic pseudo-random: mix seed with candle index
      seed = ((seed * 1103515245 + 12345) & 0x7fffffff);
      final rand = (seed % 1000) / 1000.0; // 0.0 to 0.999

      // Create varied patterns: trending, consolidating, reversing
      final cycle = (i % 40); // 40-day cycle
      double trendBias;
      if (cycle < 15) {
        trendBias = 0.6; // Uptrend phase
      } else if (cycle < 25) {
        trendBias = 0.4; // Downtrend phase
      } else {
        trendBias = 0.5; // Consolidation
      }

      // Apply volatility (1.5% to 3% daily range)
      final volatility = 0.015 + (rand * 0.015);
      final direction = (rand < trendBias) ? 1.0 : -1.0;
      final change = currentPrice * volatility * direction;

      final open = currentPrice;
      final close = currentPrice + change;
      final high = (open > close ? open : close) + (currentPrice * 0.003 * rand);
      final low = (open < close ? open : close) - (currentPrice * 0.003 * rand);

      data.add(OhlcData(
        date: date,
        open: double.parse(open.toStringAsFixed(2)),
        high: double.parse(high.toStringAsFixed(2)),
        low: double.parse(low.toStringAsFixed(2)),
        close: double.parse(close.toStringAsFixed(2)),
        volume: 1000000 + (seed % 5000000).toDouble(),
      ));
      currentPrice = close;
    }
    return data;
  }
}
