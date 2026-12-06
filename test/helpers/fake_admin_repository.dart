import 'package:utrade/data/repositories/admin_repository.dart';
import 'package:utrade/models/admin_records.dart';
import 'package:utrade/models/buying_request.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/plan.dart';
import 'package:utrade/models/product.dart';
import 'package:utrade/models/quote.dart';
import 'package:utrade/models/supplier.dart';
import 'package:utrade/models/user_profile.dart';

import 'fake_trade_repository.dart';

/// In-memory [AdminRepository] operating on a [FakeTradeRepository]'s data,
/// with the same audit-log behaviour as the Firestore implementation.
class FakeAdminRepository implements AdminRepository {
  FakeAdminRepository(this.store);

  final FakeTradeRepository store;

  void _log(AdminActor by, String action, String target) {
    store.logs.insert(
      0,
      AdminLogEntry(
        id: store.nextId('log'),
        adminId: by.uid,
        adminEmail: by.email,
        action: action,
        target: target,
        at: store.now(),
      ),
    );
    store.notifyChanged();
  }

  UserProfile _withUser(
    UserProfile u, {
    UserRole? role,
    AccountStatus? status,
    String? planId,
  }) => UserProfile(
    uid: u.uid,
    role: role ?? u.role,
    fullName: u.fullName,
    email: u.email,
    country: u.country,
    companyName: u.companyName,
    phone: u.phone,
    createdAt: u.createdAt,
    status: status ?? u.status,
    planId: planId ?? u.planId,
  );

  Supplier _withSupplier(
    Supplier s, {
    VerificationStatus? status,
    String? planId,
  }) => Supplier(
    id: s.id,
    name: s.name,
    country: s.country,
    verificationStatus: status ?? s.verificationStatus,
    businessType: s.businessType,
    city: s.city,
    description: s.description,
    categoryIds: s.categoryIds,
    website: s.website,
    yearEstablished: s.yearEstablished,
    createdAt: s.createdAt,
    planId: planId ?? s.planId,
  );

  @override
  Stream<bool> watchIsAdmin(String uid) =>
      store.watch(() => store.admins.containsKey(uid));
  @override
  Stream<List<UserProfile>> watchUsers() =>
      store.watch(() => store.profiles.values.toList());
  @override
  Stream<List<Supplier>> watchSuppliers() =>
      store.watch(() => store.suppliers.values.toList());
  @override
  Stream<List<Product>> watchProducts() =>
      store.watch(() => store.products.values.toList());
  @override
  Stream<List<BuyingRequest>> watchRequests() =>
      store.watch(() => store.requests.values.toList());
  @override
  Stream<List<Quote>> watchQuotes() =>
      store.watch(() => store.quotes.values.toList());
  @override
  Stream<List<Conversation>> watchConversations() =>
      store.watch(() => store.conversations.values.toList());
  @override
  Stream<List<PlanRequest>> watchPlanRequests() =>
      store.watch(() => store.planRequests.values.toList());
  @override
  Stream<List<AdminLogEntry>> watchLogs() =>
      store.watch(() => List.of(store.logs));
  @override
  Stream<List<AdminMember>> watchAdmins() =>
      store.watch(() => store.admins.values.toList());

  @override
  Future<void> setUserStatus(
    AdminActor by,
    UserProfile user,
    AccountStatus status,
  ) async {
    store.profiles[user.uid] = _withUser(
      store.profiles[user.uid]!,
      status: status,
    );
    _log(
      by,
      status == AccountStatus.suspended
          ? 'Suspended member'
          : 'Reinstated member',
      'users/${user.uid}',
    );
  }

  @override
  Future<void> setUserRole(
    AdminActor by,
    UserProfile user,
    UserRole role,
  ) async {
    store.profiles[user.uid] = _withUser(store.profiles[user.uid]!, role: role);
    _log(by, 'Changed role to ${role.label}', 'users/${user.uid}');
  }

  @override
  Future<void> assignPlan(
    AdminActor by, {
    required String uid,
    required String memberName,
    required Plan plan,
  }) async {
    store.profiles[uid] = _withUser(store.profiles[uid]!, planId: plan.id);
    final s = store.suppliers[uid];
    if (s != null) store.suppliers[uid] = _withSupplier(s, planId: plan.id);
    _log(by, 'Assigned ${plan.name} plan', 'users/$uid');
  }

  @override
  Future<void> setVerification(
    AdminActor by,
    Supplier supplier,
    VerificationStatus status,
  ) async {
    store.suppliers[supplier.id] = _withSupplier(
      store.suppliers[supplier.id]!,
      status: status,
    );
    _log(by, 'Set verification to ${status.name}', 'suppliers/${supplier.id}');
  }

  @override
  Future<void> setProductActive(
    AdminActor by,
    Product product,
    bool active,
  ) async {
    store.products[product.id] = product.copyWith(isActive: active);
    _log(by, active ? 'Restored product' : 'Hid product', product.id);
  }

  @override
  Future<void> deleteProduct(AdminActor by, Product product) async {
    store.products.remove(product.id);
    _log(by, 'Deleted product', product.id);
  }

  @override
  Future<void> setRequestStatus(
    AdminActor by,
    BuyingRequest request,
    RequestStatus status,
  ) async {
    store.requests[request.id] = request.copyWith(status: status);
    _log(by, 'Set request ${status.name}', request.id);
  }

  @override
  Future<void> deleteRequest(AdminActor by, BuyingRequest request) async {
    store.requests.remove(request.id);
    _log(by, 'Deleted buying request', request.id);
  }

  @override
  Future<void> savePlan(AdminActor by, Plan plan) async {
    store.plans[plan.id] = plan;
    _log(by, 'Saved plan', 'plans/${plan.id}');
  }

  @override
  Future<void> deletePlan(AdminActor by, Plan plan) async {
    store.plans.remove(plan.id);
    _log(by, 'Deleted plan', 'plans/${plan.id}');
  }

  @override
  Future<void> seedDefaultPlans(AdminActor by) async {
    for (final p in DefaultPlans.all) {
      store.plans[p.id] = p;
    }
    _log(by, 'Created default plans', 'plans');
  }

  @override
  Future<void> resolvePlanRequest(
    AdminActor by,
    PlanRequest request, {
    required Plan? approvedPlan,
  }) async {
    store.planRequests[request.uid] = PlanRequest(
      uid: request.uid,
      memberName: request.memberName,
      email: request.email,
      currentPlanId: request.currentPlanId,
      requestedPlanId: request.requestedPlanId,
      createdAt: request.createdAt,
      status: approvedPlan == null
          ? PlanRequestStatus.declined
          : PlanRequestStatus.approved,
    );
    if (approvedPlan != null) {
      await assignPlan(
        by,
        uid: request.uid,
        memberName: request.memberName,
        plan: approvedPlan,
      );
    } else {
      _log(by, 'Declined plan request', 'users/${request.uid}');
    }
  }

  @override
  Future<void> grantAdmin(AdminActor by, UserProfile user) async {
    store.admins[user.uid] = AdminMember(
      uid: user.uid,
      email: user.email,
      name: user.fullName,
      grantedAt: store.now(),
    );
    _log(by, 'Granted admin access', 'admins/${user.uid}');
  }

  @override
  Future<void> revokeAdmin(AdminActor by, AdminMember admin) async {
    store.admins.remove(admin.uid);
    _log(by, 'Revoked admin access', 'admins/${admin.uid}');
  }
}
