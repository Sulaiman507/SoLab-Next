import 'package:flutter_test/flutter_test.dart';

import 'schema_golden_helpers.dart';

void main() {
  group('normalizeTimezoneHint (MJ-5)', () {
    test('normalizes every hint occurrence', () {
      const json =
          '{"a":"The device timezone is \'Asia/Riyadh\' (UTC offset +03:00); x",'
          '"b":"The device timezone is \'UTC\' (UTC offset +00:00); y"}';
      final normalized = normalizeTimezoneHint(json);
      expect(normalized, isNot(contains('Asia/Riyadh')));
      expect(
        "The device timezone is '<TZ>' (UTC offset <OFF>)"
            .allMatches(normalized)
            .length,
        2,
      );
    });

    test('fails loudly when the hint format drifts', () {
      // A reworded hint must not silently produce a machine-dependent hash.
      expect(
        () => normalizeTimezoneHint(
          '{"a":"Device timezone: Asia/Riyadh (UTC+03:00)"}',
        ),
        throwsStateError,
      );
      expect(() => normalizeTimezoneHint('{"a":"no hint"}'), throwsStateError);
    });
  });

  group('canonicalSchemaValue / schemaGoldenHash (MN-1)', () {
    test('map key order does not change the hash', () {
      const hint = "The device timezone is 'Asia/Riyadh' (UTC offset +03:00)";
      final a = schemaGoldenHash(<String, dynamic>{
        'b': 1,
        'a': hint,
        'c': <String, dynamic>{'y': 2, 'x': 3},
      });
      final b = schemaGoldenHash(<String, dynamic>{
        'c': <String, dynamic>{'x': 3, 'y': 2},
        'a': "The device timezone is 'UTC' (UTC offset +00:00)",
        'b': 1,
      });
      expect(a, b);
    });

    test('real content changes change the hash', () {
      const hint = "The device timezone is 'Asia/Riyadh' (UTC offset +03:00)";
      expect(
        schemaGoldenHash(<String, dynamic>{'a': hint, 'b': 1}),
        isNot(schemaGoldenHash(<String, dynamic>{'a': hint, 'b': 2})),
      );
    });
  });
}
