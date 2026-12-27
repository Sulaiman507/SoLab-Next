import 'package:flutter_test/flutter_test.dart';
import 'package:solab/features/solab_apk/services/apk_report_normalizer.dart';

// M-08 (Stage 5 batch 2): signingSchemes in the apk_sign receipt is
// built from the native ApkVerifier measurement only. The old code
// hardcoded v1+v2+v3 for both signing paths.
void main() {
  group('measuredSigningSchemes', () {
    test('v2/v3-only measurement does not claim v1', () {
      final data = <String, dynamic>{
        'signingVerified': true,
        'verifiedUsingV1': false,
        'verifiedUsingV2': true,
        'verifiedUsingV3': true,
      };
      expect(measuredSigningSchemes(data), <String>['v2', 'v3']);
      final note = measuredSigningSchemeNote(data, multiplexed: false);
      expect(note, contains('verified using v2+v3'));
      expect(note, contains('ignores v1 by design'));
      expect(note, isNot(contains('full v1+v2+v3')));
    });

    test('all three measured schemes are reported in order', () {
      final data = <String, dynamic>{
        'signingVerified': true,
        'verifiedUsingV1': true,
        'verifiedUsingV2': true,
        'verifiedUsingV3': true,
      };
      expect(measuredSigningSchemes(data), <String>['v1', 'v2', 'v3']);
    });

    test('absent measurement is unknown, never the full list', () {
      final data = <String, dynamic>{'dataMultiplexing': false};
      expect(measuredSigningSchemes(data), <String>['unknown']);
      final note = measuredSigningSchemeNote(data, multiplexed: false);
      expect(note, contains('unknown'));
      expect(note, contains('do not assume v1/v2/v3'));
    });

    test('non-bool measurement values do not count as verified', () {
      final data = <String, dynamic>{
        'verifiedUsingV1': 'true',
        'verifiedUsingV2': 1,
        'verifiedUsingV3': null,
      };
      expect(measuredSigningSchemes(data), <String>['unknown']);
    });

    test('multiplexed note carries the M-09 v1 evidence verbatim', () {
      final data = <String, dynamic>{
        'signingVerified': true,
        'verifiedUsingV1': false,
        'verifiedUsingV2': true,
        'verifiedUsingV3': true,
        'dataMultiplexing': true,
      };
      expect(measuredSigningSchemes(data), <String>['v2', 'v3']);
      final note = measuredSigningSchemeNote(data, multiplexed: true);
      expect(note, contains('verifiedUsingV1=false'));
      expect(note, contains('survived the multiplexing step'));
      expect(note, isNot(contains('contains v1+v2+v3')));
    });
  });
}
