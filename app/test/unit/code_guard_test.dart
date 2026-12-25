import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/protection/code_guard.dart';
import 'package:flutter_test/flutter_test.dart';

import '../picture_data.dart';

void main() {
  List<String> codes(String text) => [
    for (final range in codesIn(text)) range.textInside(text),
  ];

  test('4 to 19 digits in a row, whatever stands between them', () {
    expect(codes('482913'), ['482913']);
    expect(codes('it is 48 29-13, ok?'), ['48 29-13']);
    expect(codes('٤٨٢٩١٣ وصل'), ['٤٨٢٩١٣']);
    expect(codes('4111 1111 1111 1111'), ['4111 1111 1111 1111']);
    expect(codes('1234567890123456789'), hasLength(1));
    expect(codes('12345678901234567890'), isEmpty);
    expect(codes('see you at 7, room 12'), isEmpty);
    expect(codes('123'), isEmpty);
    expect(codes('1234 and 5678'), ['1234', '5678']);
    expect(codes(''), isEmpty);
  });

  test('only while somebody wants a code, a PIN, an access ID or a card', () {
    Decision wants(
      ObjectType object,
      Level level, [
      String status = 'pending',
    ]) => warning(
      slots: [
        Slot(
          slotId: 's1',
          action: null,
          objectType: object,
          status: status,
          level: level,
        ),
      ],
    );
    expect(wantsCode(null), isFalse);
    expect(wantsCode(warning()), isFalse);
    for (final object in ObjectType.values) {
      expect(
        wantsCode(wants(object, Level.caution)),
        const {
          ObjectType.otp,
          ObjectType.pin,
          ObjectType.accessId,
          ObjectType.card,
        }.contains(object),
        reason: '$object',
      );
    }
    expect(wantsCode(wants(ObjectType.otp, Level.safe)), isFalse);
    expect(wantsCode(wants(ObjectType.otp, Level.warn, 'dropped')), isFalse);
  });
}
