import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import '../../models/admin_records.dart';
import '../../models/buying_request.dart';
import '../../models/conversation.dart';
import '../../models/plan.dart';
import '../../models/product.dart';
import '../../models/quote.dart';
import '../../models/supplier.dart';
import '../../models/user_profile.dart';
import 'firestore_admin_repository.dart';
import 'trade_repository.dart';

/// The admin performing an action (recorded in the audit log).
@immutable
class AdminActor {
  const AdminActor({required this.uid, required this.email});

  final String uid;
  final String email;
}

/// Platform-wide reads and moderation actions for the admin dashboard.
///
/// Every mutation also writes an [AdminLogEntry] in the same batch, so the
/// audit trail can't drift from the data. Firestore rules restrict all of
/// this to admins.
abstract interface class AdminRepository {
  /// Whether `admins/{uid}` exists (admins granted by the super-admin).
  Stream<bool> watchIsAdmin(String uid);

  Stream<List<UserProfile>> watchUsers();
  Stream<List<Supplier>> watchSuppliers();
  Stream<List<Product>> watchProducts();
  Stream<List<BuyingRequest>> watchRequests();
  Stream<List<Quote>> watchQuotes();

  /// Conversation metadata only; message contents stay private.
  Stream<List<Conversation>> watchConversations();
  Stream<List<PlanRequest>> watchPlanRequests();
  Stream<List<AdminLogEntry>> watchLogs();
  Stream<List<AdminMember>> watchAdmins();

  Future<void> setUserStatus(
    AdminActor by,
    UserProfile user,
    AccountStatus status,
  );
  Future<void> setUserRole(AdminActor by, UserProfile user, UserRole role);

  /// Sets the member's plan (and their company's copy, if they have one).
  Future<void> assignPlan(
    AdminActor by, {
    required String uid,
    required String memberName,
    required Plan plan,
  });

  /// Also updates the denormalised flag on all of the supplier's products.
  Future<void> setVerification(
    AdminActor by,
    Supplier supplier,
    VerificationStatus status,
  );
  Future<void> setProductActive(AdminActor by, Product product, bool active);
  Future<void> deleteProduct(AdminActor by, Product product);
  Future<void> setRequestStatus(
    AdminActor by,
    BuyingRequest request,
    RequestStatus status,
  );
  Future<void> deleteRequest(AdminActor by, BuyingRequest request);

  Future<void> savePlan(AdminActor by, Plan plan);
  Future<void> deletePlan(AdminActor by, Plan plan);
  Future<void> seedDefaultPlans(AdminActor by);
  Future<void> resolvePlanRequest(
    AdminActor by,
    PlanRequest request, {
    required Plan? approvedPlan,
  });

  /// Super-admin only (enforced by rules).
  Future<void> grantAdmin(AdminActor by, UserProfile user);
  Future<void> revokeAdmin(AdminActor by, AdminMember admin);
}

/// Used when Firebase isn't available: nothing to manage.
class UnavailableAdminRepository implements AdminRepository {
  const UnavailableAdminRepository();

  Never _fail() => throw TradeException.notConfigured;

  @override
  Stream<bool> watchIsAdmin(String uid) => Stream.value(false);
  @override
  Stream<List<UserProfile>> watchUsers() => Stream.value(const []);
  @override
  Stream<List<Supplier>> watchSuppliers() => Stream.value(const []);
  @override
  Stream<List<Product>> watchProducts() => Stream.value(const []);
  @override
  Stream<List<BuyingRequest>> watchRequests() => Stream.value(const []);
  @override
  Stream<List<Quote>> watchQuotes() => Stream.value(const []);
  @override
  Stream<List<Conversation>> watchConversations() => Stream.value(const []);
  @override
  Stream<List<PlanRequest>> watchPlanRequests() => Stream.value(const []);
  @override
  Stream<List<AdminLogEntry>> watchLogs() => Stream.value(const []);
  @override
  Stream<List<AdminMember>> watchAdmins() => Stream.value(const []);
  @override
  Future<void> setUserStatus(
    AdminActor by,
    UserProfile user,
    AccountStatus status,
  ) async => _fail();
  @override
  Future<void> setUserRole(
    AdminActor by,
    UserProfile user,
    UserRole role,
  ) async => _fail();
  @override
  Future<void> assignPlan(
    AdminActor by, {
    required String uid,
    required String memberName,
    required Plan plan,
  }) async => _fail();
  @override
  Future<void> setVerification(
    AdminActor by,
    Supplier supplier,
    VerificationStatus status,
  ) async => _fail();
  @override
  Future<void> setProductActive(
    AdminActor by,
    Product product,
    bool active,
  ) async => _fail();
  @override
  Future<void> deleteProduct(AdminActor by, Product product) async => _fail();
  @override
  Future<void> setRequestStatus(
    AdminActor by,
    BuyingRequest request,
    RequestStatus status,
  ) async => _fail();
  @override
  Future<void> deleteRequest(AdminActor by, BuyingRequest request) async =>
      _fail();
  @override
  Future<void> savePlan(AdminActor by, Plan plan) async => _fail();
  @override
  Future<void> deletePlan(AdminActor by, Plan plan) async => _fail();
  @override
  Future<void> seedDefaultPlans(AdminActor by) async => _fail();
  @override
  Future<void> resolvePlanRequest(
    AdminActor by,
    PlanRequest request, {
    required Plan? approvedPlan,
  }) async => _fail();
  @override
  Future<void> grantAdmin(AdminActor by, UserProfile user) async => _fail();
  @override
  Future<void> revokeAdmin(AdminActor by, AdminMember admin) async => _fail();
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return ref.watch(firebaseReadyProvider)
      ? FirestoreAdminRepository()
      : const UnavailableAdminRepository();
});
