import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import '../../models/supplier.dart';
import '../../models/verification.dart';
import 'admin_repository.dart' show AdminActor;
import 'trade_repository.dart' show TradeException;

/// Supplier identity & business verification.
///
/// Suppliers submit `verifications/{uid}` with documents in Storage
/// (`verification_docs/{uid}/…`); admins approve (the company becomes
/// Verified and may list products) or reject with a reason. The member is
/// notified of the decision by the `onVerificationReviewed` function.
abstract interface class VerificationRepository {
  Stream<SupplierVerification?> watch(String uid);

  /// Every verification record (admins only).
  Stream<List<SupplierVerification>> watchAll();

  Future<VerificationDoc> uploadDocument({
    required String uid,
    required VerificationDocKind kind,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  });

  /// Submits (or resubmits) for review and marks the company pending.
  Future<void> submit(SupplierVerification request);

  Future<void> approve(AdminActor by, SupplierVerification request);

  Future<void> reject(
    AdminActor by,
    SupplierVerification request, {
    required String reason,
  });
}

class FirestoreVerificationRepository implements VerificationRepository {
  FirestoreVerificationRepository({
    FirebaseFirestore? db,
    FirebaseStorage? storage,
  }) : _db = db ?? FirebaseFirestore.instance,
       _storageOverride = storage;

  final FirebaseFirestore _db;
  final FirebaseStorage? _storageOverride;

  FirebaseStorage get _storage => _storageOverride ?? FirebaseStorage.instance;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('verifications');

  @override
  Stream<SupplierVerification?> watch(String uid) => _col
      .doc(uid)
      .snapshots()
      .map(
        (d) => d.exists
            ? SupplierVerification.fromJson(uid, _plain(d.data()!))
            : null,
      )
      .handleError(_rethrow);

  @override
  Stream<List<SupplierVerification>> watchAll() => _col
      .limit(1000)
      .snapshots()
      .map(
        (snap) =>
            [
              for (final d in snap.docs)
                SupplierVerification.fromJson(d.id, _plain(d.data())),
            ]..sort(
              (a, b) => (b.submittedAt ?? DateTime(0)).compareTo(
                a.submittedAt ?? DateTime(0),
              ),
            ),
      )
      .handleError(_rethrow);

  @override
  Future<VerificationDoc> uploadDocument({
    required String uid,
    required VerificationDocKind kind,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final safe = fileName.replaceAll(RegExp(r'[^\w.\-]+'), '_');
    final path =
        'verification_docs/$uid/${kind.name}_'
        '${DateTime.now().millisecondsSinceEpoch}_$safe';
    final ref = _storage.ref(path);
    try {
      await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return VerificationDoc(
        path: path,
        url: await ref.getDownloadURL(),
        name: fileName,
        contentType: contentType,
      );
    } on FirebaseException catch (e) {
      throw TradeException(
        e.code == 'unauthorized'
            ? 'Use a photo or PDF under 10 MB.'
            : 'The upload didn\'t finish. Check your connection and try again.',
        e,
      );
    }
  }

  @override
  Future<void> submit(SupplierVerification request) => _guard(() async {
    final supplier = await _db.collection('suppliers').doc(request.uid).get();
    final batch = _db.batch()
      ..set(_col.doc(request.uid), {
        ...request.toSubmissionJson(),
        'submitted_at': FieldValue.serverTimestamp(),
      });
    if (supplier.exists &&
        supplier.data()?['verification_status'] != 'verified' &&
        supplier.data()?['verification_status'] != 'pending') {
      batch.update(supplier.reference, {
        'verification_status': VerificationStatus.pending.name,
        'updated_at': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  });

  @override
  Future<void> approve(AdminActor by, SupplierVerification request) =>
      _review(by, request, approved: true);

  @override
  Future<void> reject(
    AdminActor by,
    SupplierVerification request, {
    required String reason,
  }) => _review(by, request, approved: false, reason: reason);

  Future<void> _review(
    AdminActor by,
    SupplierVerification request, {
    required bool approved,
    String reason = '',
  }) => _guard(() async {
    final products = await _db
        .collection('products')
        .where('supplier_id', isEqualTo: request.uid)
        .get();
    final batch = _db.batch()
      ..update(_col.doc(request.uid), {
        'status': approved
            ? VerificationRequestStatus.approved.name
            : VerificationRequestStatus.rejected.name,
        'reviewed_at': FieldValue.serverTimestamp(),
        'reviewed_by': by.uid,
        'rejection_reason': approved ? null : reason.trim(),
      })
      ..update(_db.collection('suppliers').doc(request.uid), {
        'verification_status': approved
            ? VerificationStatus.verified.name
            : VerificationStatus.unverified.name,
      })
      ..set(_db.collection('admin_logs').doc(), {
        'admin_id': by.uid,
        'admin_email': by.email,
        'action': approved
            ? 'Approved supplier verification'
            : 'Rejected supplier verification',
        'target': 'suppliers/${request.uid} (${request.legalName})',
        'details': approved ? null : reason.trim(),
        'at': FieldValue.serverTimestamp(),
      });
    for (final p in products.docs) {
      batch.update(p.reference, {'is_verified': approved});
    }
    await batch.commit();
  });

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
            ? 'You don\'t have permission to do that.'
            : 'Something went wrong. Please try again.',
        e,
      );
    }
  }

  static Never _rethrow(Object error, StackTrace stack) {
    if (error is FirebaseException) {
      throw TradeException('Couldn\'t load verification details.', error);
    }
    throw error;
  }
}

class UnavailableVerificationRepository implements VerificationRepository {
  const UnavailableVerificationRepository();

  Never _fail() => throw TradeException.notConfigured;

  @override
  Stream<SupplierVerification?> watch(String uid) => Stream.value(null);
  @override
  Stream<List<SupplierVerification>> watchAll() => Stream.value(const []);
  @override
  Future<VerificationDoc> uploadDocument({
    required String uid,
    required VerificationDocKind kind,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  }) async => _fail();
  @override
  Future<void> submit(SupplierVerification request) async => _fail();
  @override
  Future<void> approve(AdminActor by, SupplierVerification request) async =>
      _fail();
  @override
  Future<void> reject(
    AdminActor by,
    SupplierVerification request, {
    required String reason,
  }) async => _fail();
}

final verificationRepositoryProvider = Provider<VerificationRepository>((ref) {
  return ref.watch(firebaseReadyProvider)
      ? FirestoreVerificationRepository()
      : const UnavailableVerificationRepository();
});
