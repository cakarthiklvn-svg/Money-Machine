/// Represents a market index (NIFTY 50, BANK NIFTY, etc.)
class IndexData {
  final String name;
  final double lastPrice;
  final double change;
  final double pctChange;
  final DateTime updatedAt;

  IndexData({
    required this.name,
    required this.lastPrice,
    required this.change,
    required this.pctChange,
    required this.updatedAt,
  });

  bool get isPositive => change >= 0;

  factory IndexData.fromMap(Map<String, dynamic> map) {
    return IndexData(
      name: map['name'] ?? '',
      lastPrice: (map['lastPrice'] ?? 0).toDouble(),
      change: (map['change'] ?? 0).toDouble(),
      pctChange: (map['pctChange'] ?? 0).toDouble(),
      updatedAt: map['updatedAt'] != null
          ? DateTime.parse(map['updatedAt'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'lastPrice': lastPrice,
        'change': change,
        'pctChange': pctChange,
        'updatedAt': updatedAt.toIso8601String(),
      };

  // Demo data for development
  static List<IndexData> get demoData => [
        IndexData(
          name: 'NIFTY 50',
          lastPrice: 22456.80,
          change: 156.35,
          pctChange: 0.70,
          updatedAt: DateTime.now(),
        ),
        IndexData(
          name: 'NIFTY BANK',
          lastPrice: 47832.15,
          change: -234.50,
          pctChange: -0.49,
          updatedAt: DateTime.now(),
        ),
        IndexData(
          name: 'NIFTY IT',
          lastPrice: 38245.60,
          change: 412.80,
          pctChange: 1.09,
          updatedAt: DateTime.now(),
        ),
        IndexData(
          name: 'NIFTY MIDCAP 50',
          lastPrice: 14523.40,
          change: -89.20,
          pctChange: -0.61,
          updatedAt: DateTime.now(),
        ),
        IndexData(
          name: 'NIFTY NEXT 50',
          lastPrice: 59876.30,
          change: 245.10,
          pctChange: 0.41,
          updatedAt: DateTime.now(),
        ),
      ];
}
