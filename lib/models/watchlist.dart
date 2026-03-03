/// User's watchlist
class Watchlist {
  final String id;
  String name;
  final List<String> stockSymbols;
  final DateTime createdAt;

  Watchlist({
    required this.id,
    required this.name,
    required this.stockSymbols,
    required this.createdAt,
  });

  factory Watchlist.fromMap(Map<String, dynamic> map) {
    return Watchlist(
      id: map['id'] ?? '',
      name: map['name'] ?? 'My Watchlist',
      stockSymbols: List<String>.from(map['stockSymbols'] ?? []),
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'stockSymbols': stockSymbols,
        'createdAt': createdAt.toIso8601String(),
      };
}
