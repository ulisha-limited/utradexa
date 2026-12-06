import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/models/app_user.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/test_app.dart';

void main() {
  setUpAll(() async {
    try {
      final l = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await l.load();
    } catch (_) {}
  });
  for (final w in [1024.0, 1180.0, 1440.0, 1920.0]) {
    testWidgets('navbar $w', (tester) async {
      await pumpUTradeApp(
        tester,
        onboarded: true,
        size: Size(w, 300),
        auth: FakeAuthRepository(
          signedIn: const AppUser(uid: 'u1', email: 'a@b.c'),
        ),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/navbar_${w.toInt()}.png'),
      );
    });
  }
}
