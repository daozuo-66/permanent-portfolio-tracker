import 'asset_class.dart';

class AppTransaction {
  final String id;
  final TxType type;
  final int amount; // 恒正，单位分
  final Direction direction; // in | out
  final String accountId;
  final String? savingVehicleId;
  final String? categoryId;
  final AssetClass? assetClass;
  final String? peerAccountId;
  final String? peerSavingVehicleId;
  final String? note;
  final String happenedAt; // ISO8601
  final String createdAt;
  final String source; // manual|rebalance|kelly|adjust
  final String? relatedId;

  AppTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.direction,
    required this.accountId,
    this.savingVehicleId,
    this.categoryId,
    this.assetClass,
    this.peerAccountId,
    this.peerSavingVehicleId,
    this.note,
    required this.happenedAt,
    required this.createdAt,
    this.source = 'manual',
    this.relatedId,
  });

  factory AppTransaction.fromMap(Map<String, dynamic> m) => AppTransaction(
        id: m['id'] as String,
        type: TxType.fromCode(m['type'] as String),
        amount: m['amount'] as int,
        direction: Direction.fromCode(m['direction'] as String),
        accountId: m['account_id'] as String,
        savingVehicleId: m['saving_vehicle_id'] as String?,
        categoryId: m['category_id'] as String?,
        assetClass: m['asset_class'] == null
            ? null
            : AssetClass.fromCode(m['asset_class'] as String),
        peerAccountId: m['peer_account_id'] as String?,
        peerSavingVehicleId: m['peer_saving_vehicle_id'] as String?,
        note: m['note'] as String?,
        happenedAt: m['happened_at'] as String,
        createdAt: m['created_at'] as String,
        source: m['source'] as String? ?? 'manual',
        relatedId: m['related_id'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type.code,
        'amount': amount,
        'direction': direction.code,
        'account_id': accountId,
        'saving_vehicle_id': savingVehicleId,
        'category_id': categoryId,
        'asset_class': assetClass?.code,
        'peer_account_id': peerAccountId,
        'peer_saving_vehicle_id': peerSavingVehicleId,
        'note': note,
        'happened_at': happenedAt,
        'created_at': createdAt,
        'source': source,
        'related_id': relatedId,
      };
}
