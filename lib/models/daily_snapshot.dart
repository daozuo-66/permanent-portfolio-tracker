class DailySnapshot {
  final String date; // YYYY-MM-DD
  final int totalAssets;
  final int equity;
  final int bond;
  final int cash;
  final int gold;
  final int liability;
  final int investable;
  final String createdAt;

  DailySnapshot({
    required this.date,
    required this.totalAssets,
    required this.equity,
    required this.bond,
    required this.cash,
    required this.gold,
    required this.liability,
    required this.investable,
    required this.createdAt,
  });

  factory DailySnapshot.fromMap(Map<String, dynamic> m) => DailySnapshot(
        date: m['date'] as String,
        totalAssets: m['total_assets'] as int,
        equity: m['equity'] as int,
        bond: m['bond'] as int,
        cash: m['cash'] as int,
        gold: m['gold'] as int,
        liability: m['liability'] as int,
        investable: m['investable'] as int,
        createdAt: m['created_at'] as String,
      );

  Map<String, dynamic> toMap() => {
        'date': date,
        'total_assets': totalAssets,
        'equity': equity,
        'bond': bond,
        'cash': cash,
        'gold': gold,
        'liability': liability,
        'investable': investable,
        'created_at': createdAt,
      };
}
