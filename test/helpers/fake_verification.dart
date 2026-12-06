import 'dart:typed_data';

import 'package:utrade/data/repositories/admin_repository.dart';
import 'package:utrade/data/repositories/verification_repository.dart';
import 'package:utrade/models/supplier.dart';
import 'package:utrade/models/verification.dart';

import 'fake_trade_repository.dart';

/// In-memory verification records sharing [FakeTradeRepository]'s store, so
/// decisions update the supplier's status (and product badges).
class FakeVerificationRepository implements VerificationRepository {
  FakeVerificationRepository(this.store);

  final FakeTradeRepository store;
  final records = <String, SupplierVerification>{};
  final uploads = <String>[];

  @override
  Stream<SupplierVerification?> watch(String uid) =>
      store.watch(() => records[uid]);

  @override
  Stream<List<SupplierVerification>> watchAll() =>
      store.watch(() => records.values.toList());

  @override
  Future<VerificationDoc> uploadDocument({
    required String uid,
    required VerificationDocKind kind,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final path = 'verification_docs/$uid/${kind.name}_$fileName';
    uploads.add(path);
    return VerificationDoc(
      path: path,
      url: 'https://example.test/$path',
      name: fileName,
      contentType: contentType,
    );
  }

  void _setSupplier(String uid, VerificationStatus status) {
    final s = store.suppliers[uid];
    if (s != null) {
      store.suppliers[uid] = s.copyWith(verificationStatus: status);
    }
    for (final e in store.products.entries.toList()) {
      if (e.value.supplierId == uid) {
        store.products[e.key] = e.value.copyWith(
          isVerified: status == VerificationStatus.verified,
        );
      }
    }
  }

  @override
  Future<void> submit(SupplierVerification request) async {
    records[request.uid] = request.copyWith(
      status: VerificationRequestStatus.submitted,
      submittedAt: store.now(),
    );
    if (store.suppliers[request.uid]?.isVerified != true) {
      _setSupplier(request.uid, VerificationStatus.pending);
    }
    store.notifyChanged();
  }

  @override
  Future<void> approve(AdminActor by, SupplierVerification request) async {
    records[request.uid] = records[request.uid]!.copyWith(
      status: VerificationRequestStatus.approved,
      reviewedAt: store.now(),
      reviewedBy: by.uid,
    );
    _setSupplier(request.uid, VerificationStatus.verified);
    store.notifyChanged();
  }

  @override
  Future<void> reject(
    AdminActor by,
    SupplierVerification request, {
    required String reason,
  }) async {
    records[request.uid] = records[request.uid]!.copyWith(
      status: VerificationRequestStatus.rejected,
      reviewedAt: store.now(),
      reviewedBy: by.uid,
      rejectionReason: reason,
    );
    _setSupplier(request.uid, VerificationStatus.unverified);
    store.notifyChanged();
  }
}
