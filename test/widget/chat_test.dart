import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/features/messages/widgets/chat_widgets.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/conversation.dart';

import '../helpers/fake_ai.dart';
import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_trade_repository.dart';
import '../helpers/test_app.dart';

const _buyer = AppUser(
  uid: 'u1',
  email: FakeAuthRepository.email,
  displayName: 'Amara Okafor',
  emailVerified: true,
);

const _supplierParty = ChatParty(uid: 's1', name: 'Lagos Agro Exports');
const _buyerParty = ChatParty(uid: 'u1', name: 'Okafor Foods');

Future<void> _openChat(WidgetTester tester, String name) async {
  await tester.tap(find.text('Messages').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).first);
  await tester.pumpAndSettle();
}

void main() {
  test('day labels', () {
    final now = DateTime(2026, 11, 24, 15);
    expect(chatDayLabel(DateTime(2026, 11, 24, 8), now), 'Today');
    expect(chatDayLabel(DateTime(2026, 11, 23, 23), now), 'Yesterday');
    expect(chatDayLabel(DateTime(2026, 11, 20, 9), now), 'Friday');
    expect(chatDayLabel(DateTime(2026, 10, 2), now), isNot('Friday'));
  });

  test('typing and seen helpers', () {
    final at = DateTime.utc(2026, 11, 24, 10);
    final c = Conversation(
      id: 's1_u1',
      participantIds: const ['s1', 'u1'],
      names: const {},
      lastMessage: '',
      lastSenderId: 'u1',
      updatedAt: at,
      lastReadAt: {'s1': at},
      typing: {'s1': at},
    );
    expect(c.isTyping('s1', at.add(const Duration(seconds: 3))), isTrue);
    expect(c.isTyping('s1', at.add(const Duration(seconds: 30))), isFalse);
    expect(c.seenBy('s1', at), isTrue);
    expect(c.seenBy('s1', at.add(const Duration(minutes: 1))), isFalse);
  });

  testWidgets('AI suggests replies to the latest message', (tester) async {
    final trade = seededTrade();
    addSupplier(trade);
    await trade.sendMessage(
      from: _supplierParty,
      to: _buyerParty,
      text: 'What is your target price?',
    );
    final ai = FakeAiRepository();
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      ai: ai,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _openChat(tester, 'Lagos Agro Exports');

    expect(find.text('What is your target price?'), findsOneWidget);
    // Buyer quick replies are offered while the input is empty.
    expect(find.text('What is your best price?'), findsOneWidget);

    await tester.tap(find.text('Suggest replies'));
    await tester.pumpAndSettle();
    expect(ai.calls.single, 'reply:What is your target price?');
    final suggestion = find.text(
      'Thanks for your message. Our MOQ is [quantity].',
    );
    expect(suggestion, findsOneWidget);

    await tester.tap(suggestion);
    await tester.pumpAndSettle();
    final input = tester.widget<TextField>(find.byType(TextField).last);
    expect(
      input.controller!.text,
      'Thanks for your message. Our MOQ is [quantity].',
    );
    // Chips hide while typing.
    expect(find.text('What is your best price?'), findsNothing);

    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    final id = Conversation.idFor('u1', 's1');
    expect(
      trade.messages[id]!.last.text,
      'Thanks for your message. Our MOQ is [quantity].',
    );
    expect(trade.messages[id]!.last.senderId, 'u1');
  });

  testWidgets('shows "Seen" once the other person reads', (tester) async {
    final trade = seededTrade();
    addSupplier(trade);
    final id = await trade.sendMessage(
      from: _buyerParty,
      to: _supplierParty,
      text: 'Do you have W320 grade?',
    );
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _openChat(tester, 'Lagos Agro Exports');
    expect(find.text('Seen'), findsNothing);
    expect(find.byIcon(Icons.done_rounded), findsOneWidget);

    await trade.markConversationRead(id, 's1');
    await tester.pumpAndSettle();
    expect(find.text('Seen'), findsOneWidget);
    expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);
    // No reply suggestions when it's not their turn.
    expect(find.text('Suggest replies'), findsNothing);
  });

  testWidgets('typing sends a throttled typing signal', (tester) async {
    final trade = seededTrade();
    addSupplier(trade);
    await trade.sendMessage(from: _supplierParty, to: _buyerParty, text: 'Hi');
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _openChat(tester, 'Lagos Agro Exports');
    await tester.enterText(find.byType(TextField).last, 'H');
    await tester.enterText(find.byType(TextField).last, 'He');
    await tester.pump();
    expect(trade.typingSignals, ['s1_u1:u1']);
  });

  testWidgets('conversation search and unread filter', (tester) async {
    final trade = seededTrade();
    addSupplier(trade);
    addSupplier(trade, uid: 's2', company: 'Accra Cocoa Co');
    await trade.sendMessage(
      from: _supplierParty,
      to: _buyerParty,
      text: 'Cashew offer',
    );
    final second = await trade.sendMessage(
      from: const ChatParty(uid: 's2', name: 'Accra Cocoa Co'),
      to: _buyerParty,
      text: 'Cocoa beans available',
    );
    await trade.markConversationRead(second, 'u1');
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await tester.tap(find.text('Messages').last);
    await tester.pumpAndSettle();
    expect(find.text('Accra Cocoa Co'), findsOneWidget);
    expect(find.text('Lagos Agro Exports'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Search conversations'),
      'cocoa',
    );
    await tester.pumpAndSettle();
    expect(find.text('Accra Cocoa Co'), findsOneWidget);
    expect(find.text('Lagos Agro Exports'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unread (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Lagos Agro Exports'), findsOneWidget);
    expect(find.text('Accra Cocoa Co'), findsNothing);
  });

  testWidgets('photo messages render and open full screen', (tester) async {
    final trade = seededTrade();
    addSupplier(trade);
    await trade.sendMessage(
      from: _supplierParty,
      to: _buyerParty,
      text: 'Sample batch',
      kind: MessageKind.image,
      meta: const {'url': 'https://example.test/sample.jpg'},
    );
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _openChat(tester, 'Lagos Agro Exports');
    expect(find.text('Sample batch'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byTooltip('Send a photo'), findsOneWidget);
  });

  test('fake uploads chat photos into the conversation folder', () async {
    final trade = FakeTradeRepository();
    final url = await trade.uploadChatImage(
      conversationId: 's1_u1',
      uid: 'u1',
      bytes: Uint8List(4),
      contentType: 'image/jpeg',
    );
    expect(url, contains('chat/s1_u1'));
  });
}
