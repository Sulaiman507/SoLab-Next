import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/utils/token_format.dart';

void main() {
  test('formatTokenCount scales with at most one decimal', () {
    expect(formatTokenCount(512), '512');
    expect(formatTokenCount(4096), '4.1K');
    expect(formatTokenCount(1500), '1.5K');
    expect(formatTokenCount(128000), '128K');
    expect(formatTokenCount(200000), '200K');
    expect(formatTokenCount(1048576), '1M');
    expect(formatTokenCount(2000000), '2M');
  });
}
