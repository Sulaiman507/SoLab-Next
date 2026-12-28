import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/models/environment_state.dart';
import 'package:solab/core/services/sandbox/rootfs_source.dart';

void main() {
  test('E-m01: lastFailureCode round-trips and clears independently', () {
    const state = EnvironmentState(
      phase: EnvironmentPhase.ready,
      lastFailureCode: 'checksum_mismatch',
    );
    final restored = EnvironmentState.fromJson(state.toJson());
    expect(restored.phase, EnvironmentPhase.ready);
    expect(restored.errorMessage, isNull);
    expect(restored.lastFailureCode, 'checksum_mismatch');
    expect(
      restored.copyWith(clearLastFailureCode: true).lastFailureCode,
      isNull,
    );
  });

  test('E-m08: byIdOrNull returns null for stale ids', () {
    expect(RootfsCatalog.byIdOrNull('no-such-image'), isNull);
    expect(
      RootfsCatalog.byIdOrNull(RootfsCatalog.defaultImage.id),
      RootfsCatalog.defaultImage,
    );
  });

  test('E-m03: .tar.zst is not a supported archive format', () {
    expect(RootfsSource.archiveFormat('rootfs.tar.zst'), isNull);
    expect(RootfsSource.archiveFormat('rootfs.tar.gz'), 'tar.gz');
  });
}
