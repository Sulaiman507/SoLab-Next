import 'package:flutter_test/flutter_test.dart';

/// Awaits a provider's load [Future] (usually `.loaded`) through
/// [TestWidgetsFlutterBinding.runAsync] so platform-channel work such as
/// flutter_secure_storage can complete. Awaiting these futures directly in a
/// testWidgets body stalls the FakeAsync zone until the test timeout.
Future<T?> awaitLoadedInRunAsync<T>(Future<T> loaded) =>
    TestWidgetsFlutterBinding.instance.runAsync(() => loaded);

/// Awaits several provider load futures together. See [awaitLoadedInRunAsync].
Future<List<T?>> awaitAllLoadedInRunAsync<T>(List<Future<T>> loaded) =>
    TestWidgetsFlutterBinding.instance.runAsync(() => Future.wait(loaded));
