import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/admin_records.dart';
import '../../models/buying_request.dart';
import '../../models/conversation.dart';
import '../../models/plan.dart';
import '../../models/product.dart';
import '../../models/quote.dart';
import '../../models/supplier.dart';
import '../../models/user_profile.dart';
import 'admin_repository.dart';
import 'trade_repository.dart';

/// [AdminRepository] on Cloud Firestore. All reads are capped so the
/// dashboard stays fast; move to paginated/aggregate queries as data grows.
class FirestoreAdminRepository implements AdminRepository {
  FirestoreAdminRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const _cap = 1000;

  CollectionReference<Map<String, dynamic>> _col(String name) =>
      _db.collection(name);

  // Reads -------------------------------------------------------------------

  @override
  Stream<bool> watchIsAdmin(String uid) => _col(
    'admins',
  ).doc(uid).snapshots().map((d) => d.exists).handleError((Object _) => false);

  Stream<List<T>> _list<T>(
    String collection,
    T Function(String id, Map<String, dynamic> data) parse, {
    int Function(T a, T b)? sort,
  }) => _col(collection)
      .limit(_cap)
      .snapshots()
      .map((snap) {
        final items = [
          for (final doc in snap.docs) parse(doc.id, _plain(doc.data())),
        ];
        if (sort != null) items.sort(sort);
        return items;
      })
      .handleError(_rethrow);

  static int _newest(DateTime? a, DateTime? b) =>
      (b ?? DateTime(0)).compareTo(a ?? DateTime(0));

  @override
  Stream<List<UserProfile>> watchUsers() => _list(
    'users',
    UserProfile.fromJson,
    sort: (a, b) => _newest(a.createdAt, b.createdAt),
  );

  @override
  Stream<List<Supplier>> watchSuppliers() => _list(
    'suppliers',
    (id, d) => Supplier.fromJson({...d, 'id': id}),
    sort: (a, b) => _newest(a.createdAt, b.createdAt),
  );

  @override
  Stream<List<Product>> watchProducts() => _list(
    'products',
    (id, d) => Product.fromJson({...d, 'id': id}),
    sort: (a, b) => _newest(a.createdAt, b.createdAt),
  );

  @override
  Stream<List<BuyingRequest>> watchRequests() => _list(
    'rfqs',
    (id, d) => BuyingRequest.fromJson({...d, 'id': id}),
    sort: (a, b) => _newest(a.postedAt, b.postedAt),
  );

  @override
  Stream<List<Quote>> watchQuotes() => _list(
    'quotes',
    Quote.fromJson,
    sort: (a, b) => _newest(a.createdAt, b.createdAt),
  );

  @override
  Stream<List<Conversation>> watchConversations() => _list(
    'conversations',
    Conversation.fromJson,
    sort: (a, b) => _newest(a.updatedAt, b.updatedAt),
  );

  @override
  Stream<List<PlanRequest>> watchPlanRequests() => _list(
    'plan_requests',
    PlanRequest.fromJson,
    sort: (a, b) => _newest(a.createdAt, b.createdAt),
  );

  @override
  Stream<List<AdminLogEntry>> watchLogs() => _col('admin_logs')
      .orderBy('at', descending: true)
      .limit(300)
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            AdminLogEntry.fromJson(doc.id, _plain(doc.data())),
        ],
      )
      .handleError(_rethrow);

  @override
  Stream<List<AdminMember>> watchAdmins() => _list(
    'admins',
    AdminMember.fromJson,
    sort: (a, b) => _newest(a.grantedAt, b.grantedAt),
  );

  // Mutations ---------------------------------------------------------------

  /// Runs [build] in a batch together with an audit-log entry.
  Future<void> _logged(
    AdminActor by, {
    required String action,
    required String target,
    String? details,
    required void Function(WriteBatch batch) build,
  }) => _guard(() async {
    final batch = _db.batch();
    build(batch);
    batch.set(_col('admin_logs').doc(), {
      'admin_id': by.uid,
      'admin_email': by.email,
      'action': action,
      'target': target,
      'details': details,
      'at': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  });

  Map<String, dynamic> get _stamp => {
    'updated_at': FieldValue.serverTimestamp(),
  };

  @override
  Future<void> setUserStatus(
    AdminActor by,
    UserProfile user,
    AccountStatus status,
  ) => _logged(
    by,
    action: status == AccountStatus.suspended
        ? 'Suspended member'
        : 'Reinstated member',
    target: 'users/${user.uid} (${user.displayName})',
    build: (b) =>
        b.update(_col('users').doc(user.uid), {'status': status.name}),
  );

  @override
  Future<void> setUserRole(AdminActor by, UserProfile user, UserRole role) =>
      _logged(
        by,
        action: 'Changed role to ${role.label}',
        target: 'users/${user.uid} (${user.displayName})',
        build: (b) =>
            b.update(_col('users').doc(user.uid), {'role': role.name}),
      );

  @override
  Future<void> assignPlan(
    AdminActor by, {
    required String uid,
    required String memberName,
    required Plan plan,
  }) async {
    final hasCompany = await _guard(
      () async => (await _col('suppliers').doc(uid).get()).exists,
    );
    await _logged(
      by,
      action: 'Assigned ${plan.name} plan',
      target: 'users/$uid ($memberName)',
      build: (b) {
        b.update(_col('users').doc(uid), {'plan_id': plan.id});
        if (hasCompany) {
          b.update(_col('suppliers').doc(uid), {'plan_id': plan.id});
        }
      },
    );
  }

  @override
  Future<void> setVerification(
    AdminActor by,
    Supplier supplier,
    VerificationStatus status,
  ) async {
    final products = await _guard(
      () => _col('products').where('supplier_id', isEqualTo: supplier.id).get(),
    );
    await _logged(
      by,
      action: switch (status) {
        VerificationStatus.verified => 'Verified supplier',
        VerificationStatus.pending => 'Set supplier to pending',
        VerificationStatus.unverified => 'Rejected verification',
      },
      target: 'suppliers/${supplier.id} (${supplier.name})',
      details: '${products.docs.length} product(s) updated',
      build: (b) {
        b.update(_col('suppliers').doc(supplier.id), {
          'verification_status': status.name,
        });
        for (final doc in products.docs) {
          b.update(doc.reference, {
            'is_verified': status == VerificationStatus.verified,
          });
        }
      },
    );
  }

  @override
  Future<void> setProductActive(AdminActor by, Product product, bool active) =>
      _logged(
        by,
        action: active ? 'Restored product' : 'Hid product',
        target: 'products/${product.id} (${product.name})',
        build: (b) => b.update(_col('products').doc(product.id), {
          'is_active': active,
          ..._stamp,
        }),
      );

  @override
  Future<void> deleteProduct(AdminActor by, Product product) => _logged(
    by,
    action: 'Deleted product',
    target: 'products/${product.id} (${product.name})',
    build: (b) => b.delete(_col('products').doc(product.id)),
  );

  @override
  Future<void> setRequestStatus(
    AdminActor by,
    BuyingRequest request,
    RequestStatus status,
  ) => _logged(
    by,
    action: status == RequestStatus.closed
        ? 'Closed buying request'
        : 'Reopened buying request',
    target: 'rfqs/${request.id} (${request.productName})',
    build: (b) =>
        b.update(_col('rfqs').doc(request.id), {'status': status.name}),
  );

  @override
  Future<void> deleteRequest(AdminActor by, BuyingRequest request) => _logged(
    by,
    action: 'Deleted buying request',
    target: 'rfqs/${request.id} (${request.productName})',
    build: (b) => b.delete(_col('rfqs').doc(request.id)),
  );

  @override
  Future<void> savePlan(AdminActor by, Plan plan) => _logged(
    by,
    action: 'Saved plan',
    target: 'plans/${plan.id} (${plan.name})',
    build: (b) =>
        b.set(_col('plans').doc(plan.id), {...plan.toJson(), ..._stamp}),
  );

  @override
  Future<void> deletePlan(AdminActor by, Plan plan) => _logged(
    by,
    action: 'Deleted plan',
    target: 'plans/${plan.id} (${plan.name})',
    build: (b) => b.delete(_col('plans').doc(plan.id)),
  );

  @override
  Future<void> seedDefaultPlans(AdminActor by) => _logged(
    by,
    action: 'Created default plans',
    target: 'plans',
    details: DefaultPlans.all.map((p) => p.name).join(', '),
    build: (b) {
      for (final plan in DefaultPlans.all) {
        b.set(_col('plans').doc(plan.id), {...plan.toJson(), ..._stamp});
      }
    },
  );

  @override
  Future<void> resolvePlanRequest(
    AdminActor by,
    PlanRequest request, {
    required Plan? approvedPlan,
  }) async {
    final hasCompany =
        approvedPlan != null &&
        await _guard(
          () async => (await _col('suppliers').doc(request.uid).get()).exists,
        );
    await _logged(
      by,
      action: approvedPlan == null
          ? 'Declined plan request'
          : 'Approved ${approvedPlan.name} plan request',
      target: 'users/${request.uid} (${request.memberName})',
      build: (b) {
        b.update(_col('plan_requests').doc(request.uid), {
          'status': approvedPlan == null
              ? PlanRequestStatus.declined.name
              : PlanRequestStatus.approved.name,
          'resolved_at': FieldValue.serverTimestamp(),
        });
        if (approvedPlan != null) {
          b.update(_col('users').doc(request.uid), {
            'plan_id': approvedPlan.id,
          });
          if (hasCompany) {
            b.update(_col('suppliers').doc(request.uid), {
              'plan_id': approvedPlan.id,
            });
          }
        }
      },
    );
  }

  @override
  Future<void> grantAdmin(AdminActor by, UserProfile user) => _logged(
    by,
    action: 'Granted admin access',
    target: 'admins/${user.uid} (${user.email})',
    build: (b) => b.set(_col('admins').doc(user.uid), {
      'email': user.email,
      'name': user.fullName,
      'granted_by': by.uid,
      'granted_at': FieldValue.serverTimestamp(),
    }),
  );

  @override
  Future<void> revokeAdmin(AdminActor by, AdminMember admin) => _logged(
    by,
    action: 'Revoked admin access',
    target: 'admins/${admin.uid} (${admin.email})',
    build: (b) => b.delete(_col('admins').doc(admin.uid)),
  );

  // Helpers -----------------------------------------------------------------

  static Map<String, dynamic> _plain(Map<String, dynamic> data) => {
    for (final e in data.entries) e.key: _convert(e.value),
  };

  static Object? _convert(Object? value) => switch (value) {
    final Timestamp t => t.toDate(),
    final Map<String, dynamic> m => {
      for (final e in m.entries) e.key: _convert(e.value),
    },
    final List<dynamic> l => [for (final v in l) _convert(v)],
    _ => value,
  };

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (e) {
      throw TradeException(
        e.code == 'permission-denied'
            ? 'Admin permission required for this action.'
            : 'Something went wrong (${e.code}). Please try again.',
        e,
      );
    }
  }

  static Never _rethrow(Object error, StackTrace stack) {
    if (error is FirebaseException) {
      throw TradeException(
        error.code == 'permission-denied'
            ? 'Admin permission required.'
            : 'Couldn\'t load data (${error.code}).',
        error,
      );
    }
    throw error;
  }
}
