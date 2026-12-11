import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/models/app_transaction.dart';
import 'package:yongli_accounting/models/asset_class.dart';
import 'package:yongli_accounting/utils/tx_display.dart';

AppTransaction tx({
  required String id,
  String? relatedId,
  Direction direction = Direction.output,
  TxType type = TxType.expense,
  int amount = 1000,
  String? peerAccountId,
}) =>
    AppTransaction(
      id: id,
      type: type,
      amount: amount,
      direction: direction,
      accountId: 'a1',
      peerAccountId: peerAccountId,
      happenedAt: '2026-12-12T10:00:00.000',
      createdAt: '2026-12-12T10:00:00.000',
      relatedId: relatedId,
    );

void main() {
  test('支出/收入单行不合并', () {
    final rows = [
      tx(id: 't1'),
      tx(id: 't2', direction: Direction.input, type: TxType.income),
    ];
    final merged = TxDisplay.mergeLogicalRows(rows);
    expect(merged.length, 2);
    expect(merged.map((e) => e.id), ['t1', 't2']);
  });

  test('转账/投资双腿合并为一条并优先取源出行', () {
    final rows = [
      tx(
          id: 'out1',
          relatedId: 'r1',
          type: TxType.invest,
          direction: Direction.output,
          peerAccountId: 'a2'),
      tx(
          id: 'in1',
          relatedId: 'r1',
          type: TxType.invest,
          direction: Direction.input,
          peerAccountId: 'a1'),
    ];
    final merged = TxDisplay.mergeLogicalRows(rows);
    expect(merged.length, 1);
    expect(merged.first.id, 'out1');
    expect(TxDisplay.isDoubleLeg(merged.first), isTrue);
  });

  test('同一 related 顺序倒置时仍取源出行', () {
    final rows = [
      tx(
          id: 'in1',
          relatedId: 'r2',
          type: TxType.transfer,
          direction: Direction.input),
      tx(
          id: 'out1',
          relatedId: 'r2',
          type: TxType.transfer,
          direction: Direction.output),
    ];
    final merged = TxDisplay.mergeLogicalRows(rows);
    expect(merged.length, 1);
    expect(merged.first.id, 'out1');
  });

  test('signedFen：支出为负、收入为正', () {
    expect(TxDisplay.signedFen(tx(id: 'x', amount: 500)), -500);
    expect(
        TxDisplay.signedFen(
            tx(id: 'y', amount: 800, direction: Direction.input)),
        800);
  });
}
