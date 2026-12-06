import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utrade/core/router/app_router.dart';
import 'package:utrade/core/router/app_routes.dart';
import 'package:utrade/models/buying_request.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/product.dart';
import 'package:utrade/models/quote.dart';
import 'package:utrade/models/supplier.dart';
import 'package:utrade/models/user_profile.dart';

const _profile = UserProfile(
  uid: 'u1',
  role: UserRole.buyer,
  fullName: 'Amara',
  email: 'a@b.com',
  country: 'Ghana',
);

void main() {
  group('profileRedirect', () {
    String? go(String loc, String? uid, AsyncValue<UserProfile?> p) =>
        profileRedirect(location: loc, uid: uid, profile: p);

    test('guests are never redirected, except away from the profile step', () {
      expect(go(AppRoutes.home, null, const AsyncData(null)), isNull);
      expect(
        go(AppRoutes.completeProfile, null, const AsyncData(null)),
        AppRoutes.home,
      );
    });

    test('accounts without a profile are sent to complete it', () {
      expect(
        go(AppRoutes.home, 'u1', const AsyncData(null)),
        AppRoutes.completeProfile,
      );
      expect(
        go(AppRoutes.messages, 'u1', const AsyncData(null)),
        AppRoutes.completeProfile,
      );
    });

    test('email/password members are never sent to complete a profile', () {
      // They gave their details on the sign-up form; this also covers the
      // moment right after sign-up before the profile write lands.
      expect(
        profileRedirect(
          location: AppRoutes.home,
          uid: 'u1',
          profile: const AsyncData(null),
          usesPassword: true,
        ),
        isNull,
      );
    });

    test('auth screens are left alone mid sign-up', () {
      for (final loc in [AppRoutes.signUp, AppRoutes.login]) {
        expect(go(loc, 'u1', const AsyncData(null)), isNull);
      }
    });

    test('no redirect while the profile is loading or failed', () {
      expect(go(AppRoutes.home, 'u1', const AsyncLoading()), isNull);
      expect(
        go(AppRoutes.home, 'u1', const AsyncError('x', StackTrace.empty)),
        isNull,
      );
    });

    test('a previous account\'s profile does not count', () {
      expect(
        go(AppRoutes.home, 'u2', const AsyncData(_profile)),
        AppRoutes.completeProfile,
      );
    });

    test('members with a profile leave the profile step', () {
      expect(go(AppRoutes.home, 'u1', const AsyncData(_profile)), isNull);
      expect(
        go(AppRoutes.completeProfile, 'u1', const AsyncData(_profile)),
        AppRoutes.home,
      );
    });
  });

  group('Models', () {
    test('Supplier round-trips new company fields', () {
      const s = Supplier(
        id: 's1',
        name: 'Lagos Agro',
        country: 'Nigeria',
        verificationStatus: VerificationStatus.pending,
        city: 'Lagos',
        description: 'Cashew exporter',
        categoryIds: ['a', 'b'],
        website: 'lagosagro.ng',
        yearEstablished: 2012,
      );
      final back = Supplier.fromJson(s.toJson());
      expect(back.city, 'Lagos');
      expect(back.categoryIds, ['a', 'b']);
      expect(back.yearEstablished, 2012);
      expect(back.location, 'Lagos, Nigeria');
    });

    test('Product accepts Firestore DateTime and keeps listing flags', () {
      final p = Product.fromJson({
        'id': 'p',
        'name': 'Ginger',
        'category_id': 'c',
        'supplier_id': 's',
        'country': 'Nigeria',
        'unit': 'Per Metric Tonne',
        'created_at': DateTime.utc(2026, 11, 23),
        'min_order': '10 MT',
        'is_active': false,
      });
      expect(p.createdAt, DateTime.utc(2026, 11, 23));
      expect(p.minOrder, '10 MT');
      expect(p.isActive, isFalse);
    });

    test('BuyingRequest status and buyer fields round-trip', () {
      final r = BuyingRequest(
        id: 'r',
        productName: 'Shea',
        quantity: '1 MT',
        destination: 'Ghana',
        buyerLocation: 'Ghana',
        postedAt: DateTime.utc(2026),
        buyerId: 'u1',
        buyerName: 'Okafor Foods',
        status: RequestStatus.closed,
      );
      final back = BuyingRequest.fromJson(r.toJson());
      expect(back.status, RequestStatus.closed);
      expect(back.buyerName, 'Okafor Foods');
      expect(back.isOpen, isFalse);
    });

    test('Quote ids are one per supplier per request', () {
      expect(Quote.idFor('rfq1', 's1'), 'rfq1_s1');
    });

    test('Conversation ids are order-independent and unread is per member', () {
      expect(Conversation.idFor('b', 'a'), Conversation.idFor('a', 'b'));
      final c = Conversation(
        id: 'a_b',
        participantIds: const ['a', 'b'],
        names: const {'a': 'Ada', 'b': 'Ben'},
        lastMessage: 'hi',
        lastSenderId: 'a',
        updatedAt: DateTime.utc(2026, 1, 2),
        lastReadAt: {'a': DateTime.utc(2026, 1, 2)},
      );
      expect(c.isUnreadFor('a'), isFalse, reason: 'own message');
      expect(c.isUnreadFor('b'), isTrue);
      expect(c.otherName('a'), 'Ben');
    });

    test('UserProfile display name prefers the company', () {
      expect(_profile.displayName, 'Amara');
      expect(
        _profile.copyWith(companyName: () => 'Okafor Foods').displayName,
        'Okafor Foods',
      );
    });
  });
}
