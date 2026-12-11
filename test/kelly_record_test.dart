import 'package:flutter_test/flutter_test.dart';
import 'package:yongli_accounting/models/kelly_record.dart';
import 'package:yongli_accounting/utils/kelly_calc.dart';

void main() {
  group('KellyRecord 序列化往返', () {
    test('完整字段 toMap/fromMap 保持一致', () {
      final t = DateTime(2026, 1, 2, 3, 4);
      final rec = KellyRecord(
        id: 'kr_1',
        p: 0.55,
        b: 2.0,
        fFull: 0.325,
        fHalf: 0.1625,
        fThird: 0.108333,
        recommended: KellyTier.half,
        baseAmount: 170625,
        suggestedAmount: 27727,
        note: '测试',
        happenedAt: t,
      );
      final map = rec.toMap();
      expect(map['recommended'], 'half');
      expect(map['happened_at'], t.toIso8601String());

      final back = KellyRecord.fromMap(map);
      expect(back.id, rec.id);
      expect(back.p, rec.p);
      expect(back.b, rec.b);
      expect(back.fFull, rec.fFull);
      expect(back.fHalf, rec.fHalf);
      expect(back.fThird, rec.fThird);
      expect(back.recommended, rec.recommended);
      expect(back.baseAmount, rec.baseAmount);
      expect(back.suggestedAmount, rec.suggestedAmount);
      expect(back.note, rec.note);
      expect(back.happenedAt, rec.happenedAt);
    });

    test('可空字段为 null 时往返保持 null', () {
      final rec = KellyRecord(
        id: 'kr_2',
        p: 0.5,
        b: 1.0,
        fFull: null,
        fHalf: null,
        fThird: null,
        recommended: KellyTier.third,
        baseAmount: null,
        suggestedAmount: null,
        note: null,
        happenedAt: DateTime(2026, 5, 6),
      );
      final back = KellyRecord.fromMap(rec.toMap());
      expect(back.fFull, isNull);
      expect(back.fHalf, isNull);
      expect(back.fThird, isNull);
      expect(back.baseAmount, isNull);
      expect(back.suggestedAmount, isNull);
      expect(back.note, isNull);
      expect(back.recommended, KellyTier.third);
    });

    test('REAL 列读回为整数时（web sql.js 可能把整值返回为 int）也能正确转 double', () {
      final map = {
        'id': 'kr_3',
        'p': 1,
        'b': 2,
        'f_full': 0,
        'f_half': 0,
        'f_third': 0,
        'recommended': 'full',
        'base_amount': 100,
        'suggested_amount': 0,
        'note': null,
        'happened_at': DateTime(2026).toIso8601String(),
      };
      final back = KellyRecord.fromMap(map);
      expect(back.p, 1.0);
      expect(back.b, 2.0);
      expect(back.fFull, 0.0);
      expect(back.recommended, KellyTier.full);
    });

    test('三档 recommended name 正确映射', () {
      for (final tier in KellyTier.values) {
        final rec = KellyRecord(
          id: 'x',
          p: 0.6,
          b: 1.5,
          fFull: 0.1,
          fHalf: 0.05,
          fThird: 0.03,
          recommended: tier,
          baseAmount: 1000,
          suggestedAmount: 50,
          happenedAt: DateTime.now(),
        );
        expect(KellyRecord.fromMap(rec.toMap()).recommended, tier);
      }
    });
  });
}
