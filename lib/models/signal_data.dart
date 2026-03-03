/// Technical indicator signal result
class IndicatorSignal {
  final String name; // SuperTrend, MACD, HA MA, SMA 50, SAR, TSI, Swing
  final String signal; // Buy, Sell, Neutral
  final double? signalPrice;
  final DateTime? signalDate;   // Candle date when signal fired
  final String? signalTime;     // Candle time when signal fired (HH:MM:SS)
  final double? currentValue;   // The computed indicator value
  final int score;              // contribution to decision score

  IndicatorSignal({
    required this.name,
    required this.signal,
    this.signalPrice,
    this.signalDate,
    this.signalTime,
    this.currentValue,
    this.score = 0,
  });

  bool get isBullish => signal == 'Buy';
  bool get isBearish => signal == 'Sell';

  /// P/L from signal price to current price, direction-aware
  double profitLoss(double currentPrice) {
    if (signalPrice == null || signalPrice == 0) return 0;
    if (signal == 'Buy') return currentPrice - signalPrice!;
    if (signal == 'Sell') return signalPrice! - currentPrice;
    return 0;
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'signal': signal,
        'signalPrice': signalPrice,
        'signalDate': signalDate?.toIso8601String(),
        'signalTime': signalTime,
        'currentValue': currentValue,
        'score': score,
      };
}

/// Multi-indicator summary for a stock (7 indicators)
class StockSignalSummary {
  final String symbol;
  final String name;
  double currentPrice; // mutable — updated live every second
  final IndicatorSignal supertrend;
  final IndicatorSignal haMovingAvg;
  final IndicatorSignal macd;
  final IndicatorSignal sar;
  final IndicatorSignal tsi;
  final IndicatorSignal sma50;
  final IndicatorSignal swing;

  StockSignalSummary({
    required this.symbol,
    required this.name,
    required this.currentPrice,
    required this.supertrend,
    required this.haMovingAvg,
    required this.macd,
    required this.sar,
    required this.tsi,
    required this.sma50,
    required this.swing,
  });

  /// List of all indicators for iteration
  List<IndicatorSignal> get allIndicators => [
    supertrend,
    haMovingAvg,
    macd,
    sar,
    tsi,
    sma50,
    swing,
  ];

  /// Total score: sum of all indicator scores (each ±1, max ±7)
  int get totalScore =>
      supertrend.score +
      haMovingAvg.score +
      macd.score +
      sar.score +
      tsi.score +
      sma50.score +
      swing.score;

  /// Total number of indicators
  static const int indicatorCount = 7;

  String get decision {
    if (totalScore >= 5) return 'Strong Buy';
    if (totalScore >= 2) return 'Buy';
    if (totalScore >= -1) return 'Neutral';
    if (totalScore >= -4) return 'Sell';
    return 'Strong Sell';
  }
}

/// Advance/Decline data
class AdvanceDeclineData {
  final int preOpenAdvance;
  final int preOpenDecline;
  final int preOpenUnchanged;
  final int marketAdvance;
  final int marketDecline;
  final int unchanged;
  final DateTime updatedAt;

  AdvanceDeclineData({
    required this.preOpenAdvance,
    required this.preOpenDecline,
    this.preOpenUnchanged = 0,
    required this.marketAdvance,
    required this.marketDecline,
    required this.unchanged,
    required this.updatedAt,
  });

  int get totalStocks => marketAdvance + marketDecline + unchanged;

  factory AdvanceDeclineData.fromMap(Map<String, dynamic> map) {
    return AdvanceDeclineData(
      preOpenAdvance: map['preOpenAdvance'] ?? 0,
      preOpenDecline: map['preOpenDecline'] ?? 0,
      preOpenUnchanged: map['preOpenUnchanged'] ?? 0,
      marketAdvance: map['marketAdvance'] ?? 0,
      marketDecline: map['marketDecline'] ?? 0,
      unchanged: map['unchanged'] ?? 0,
      updatedAt: map['updatedAt'] != null
          ? DateTime.parse(map['updatedAt'])
          : DateTime.now(),
    );
  }

  static AdvanceDeclineData get demoData => AdvanceDeclineData(
        preOpenAdvance: 28,
        preOpenDecline: 18,
        preOpenUnchanged: 4,
        marketAdvance: 32,
        marketDecline: 14,
        unchanged: 4,
        updatedAt: DateTime.now(),
      );
}

/// Stock detail info
class StockDetail {
  final String symbol;
  final String name;
  final String sector;
  final double week52High;
  final double week52Low;
  final double todayOpen;
  final double todayHigh;
  final double todayLow;
  final double currentPrice;
  final double prevClose;
  final double pe;
  final double sectorPe;
  final double change;
  final double pctChange;

  StockDetail({
    required this.symbol,
    required this.name,
    required this.sector,
    required this.week52High,
    required this.week52Low,
    required this.todayOpen,
    required this.todayHigh,
    required this.todayLow,
    required this.currentPrice,
    required this.prevClose,
    required this.pe,
    required this.sectorPe,
    required this.change,
    required this.pctChange,
  });

  bool get isPositive => change >= 0;

  factory StockDetail.fromMap(Map<String, dynamic> map) {
    return StockDetail(
      symbol: map['symbol'] ?? '',
      name: map['name'] ?? '',
      sector: map['sector'] ?? '',
      week52High: (map['week52High'] ?? 0).toDouble(),
      week52Low: (map['week52Low'] ?? 0).toDouble(),
      todayOpen: (map['todayOpen'] ?? map['open'] ?? 0).toDouble(),
      todayHigh: (map['todayHigh'] ?? map['high'] ?? 0).toDouble(),
      todayLow: (map['todayLow'] ?? map['low'] ?? 0).toDouble(),
      currentPrice: (map['currentPrice'] ?? map['lastPrice'] ?? 0).toDouble(),
      prevClose: (map['prevClose'] ?? 0).toDouble(),
      pe: (map['pe'] ?? 0).toDouble(),
      sectorPe: (map['sectorPe'] ?? 0).toDouble(),
      change: (map['change'] ?? 0).toDouble(),
      pctChange: (map['pctChange'] ?? 0).toDouble(),
    );
  }

  static StockDetail get demoData => StockDetail(
        symbol: 'RELIANCE',
        name: 'Reliance Industries',
        sector: 'Oil & Gas',
        week52High: 2856.0,
        week52Low: 2180.5,
        todayOpen: 2456.0,
        todayHigh: 2489.5,
        todayLow: 2441.2,
        currentPrice: 2478.9,
        prevClose: 2445.3,
        pe: 28.45,
        sectorPe: 12.30,
        change: 33.6,
        pctChange: 1.37,
      );
}
