import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_app.dart';

/// Runs before every test file: loads the real Inter font so widget tests
/// measure layout as it renders on devices.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadAppFonts();
  await testMain();
}
