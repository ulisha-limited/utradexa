import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/core/services/push_messaging.dart';
import 'package:utrade/models/app_notification.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/conversation.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/test_app.dart';

const _buyer = AppUser(
  uid: 'u1',
  email: FakeAuthRepository.email,
  displayName: 'Amara Okafor',
  emailVerified: true,
);

AppNotification _note({bool read = false}) => AppNotification(
  id: 'n1',
  type: 'quote',
  title: 'New quotation from Lagos Agro Exports',
  body: 'Sesame · USD 1,000 / MT',
  conversationId: Conversation.idFor('u1', 's1'),
  senderName: 'Lagos Agro Exports',
  read: read,
  createdAt: DateTime.utc(2026, 11, 23, 10),
);

void main() {
  testWidgets('signing in registers this device; signing out removes it', (
    tester,
  ) async {
    final trade = seededTrade();
    final notifications = FakeNotificationRepository(trade);
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      notifications: notifications,
      push: FakePushMessaging(token: 'device-abc'),
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    expect(notifications.devices['u1'], {'device-abc': 'android'});

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Sign Out'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    final signOut = find.text('Sign Out').last;
    await tester.ensureVisible(signOut);
    await tester.pumpAndSettle();
    // Clear the bottom navigation bar.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(signOut);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign Out'));
    await tester.pumpAndSettle();
    expect(notifications.devices['u1'], isEmpty);
  });

  testWidgets('no device is registered when permission is denied', (
    tester,
  ) async {
    final trade = seededTrade();
    final notifications = FakeNotificationRepository(trade);
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      notifications: notifications,
      push: FakePushMessaging(granted: false),
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    expect(notifications.devices['u1'], isNull);
  });

  testWidgets(
    'bell shows unread count; tapping a notification opens the chat',
    (tester) async {
      final trade = seededTrade();
      addSupplier(trade);
      final notifications = FakeNotificationRepository(trade)
        ..deliver('u1', _note());
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        notifications: notifications,
        auth: FakeAuthRepository(signedIn: _buyer),
      );

      expect(find.byTooltip('Notifications, 1 unread'), findsOneWidget);
      await tester.tap(find.byTooltip('Notifications, 1 unread'));
      await tester.pumpAndSettle();
      expect(
        find.text('New quotation from Lagos Agro Exports'),
        findsOneWidget,
      );

      await tester.tap(find.text('New quotation from Lagos Agro Exports'));
      await tester.pumpAndSettle();
      expect(find.text('Lagos Agro Exports'), findsWidgets);
      expect(notifications.notifications['u1']!.single.read, isTrue);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notifications'), findsOneWidget);
    },
  );

  testWidgets('message alerts can be switched off', (tester) async {
    final trade = seededTrade();
    final notifications = FakeNotificationRepository(trade);
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      notifications: notifications,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(notifications.pushDisabled, contains('u1'));
  });

  testWidgets('a push received in the foreground offers to open the chat', (
    tester,
  ) async {
    final trade = seededTrade();
    addSupplier(trade);
    final push = FakePushMessaging();
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      push: push,
      auth: FakeAuthRepository(signedIn: _buyer),
    );

    push.foreground.add(
      PushMessage(
        title: 'Lagos Agro Exports',
        body: 'Can you confirm the quantity?',
        conversationId: Conversation.idFor('u1', 's1'),
        senderName: 'Lagos Agro Exports',
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Lagos Agro Exports: Can you confirm the quantity?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Write a message…'), findsOneWidget);
  });

  testWidgets('guests are asked to sign in', (tester) async {
    await pumpUTradeApp(tester, onboarded: true);
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Stay on top of your trade'), findsOneWidget);
  });
}
