import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/verification_repository.dart';
import '../../models/verification.dart';
import '../account/providers/account_providers.dart';

/// Where the signed-in member is on the way to selling on U-TRADE.
enum SellerStage {
  /// A guest or a buyer: offer "Become a supplier".
  notSupplier,

  /// Supplier account without a company profile yet.
  needsCompany,

  /// Company exists but hasn't submitted verification documents.
  needsVerification,

  /// Documents submitted, waiting for U-TRADE staff.
  underReview,

  /// Staff asked for changes; the supplier should resubmit.
  rejected,

  /// Approved: may list products.
  verified;

  bool get isSupplier => this != SellerStage.notSupplier;
  bool get canListProducts => this == SellerStage.verified;
}

final myVerificationProvider = StreamProvider<SupplierVerification?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(verificationRepositoryProvider).watch(uid);
});

/// The member's [SellerStage], or `null` while it's still loading (so
/// screens don't flash the wrong call to action).
final sellerStageProvider = Provider<SellerStage?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return SellerStage.notSupplier;
  final profile = ref.watch(profileProvider);
  if (profile.isLoading && !profile.hasValue) return null;
  if (!(profile.value?.isSupplier ?? false)) return SellerStage.notSupplier;
  final supplier = ref.watch(mySupplierProvider);
  if (supplier.isLoading && !supplier.hasValue) return null;
  final company = supplier.value;
  if (company == null) return SellerStage.needsCompany;
  if (company.isVerified) return SellerStage.verified;
  final request = ref.watch(myVerificationProvider);
  if (request.isLoading && !request.hasValue) return null;
  return switch (request.value?.status) {
    null => SellerStage.needsVerification,
    VerificationRequestStatus.submitted => SellerStage.underReview,
    VerificationRequestStatus.rejected => SellerStage.rejected,
    // Approved but the company was later revoked by an admin.
    VerificationRequestStatus.approved => SellerStage.needsVerification,
  };
});

/// Every verification record (admin dashboard).
final adminVerificationsProvider = StreamProvider<List<SupplierVerification>>(
  (ref) => ref.watch(verificationRepositoryProvider).watchAll(),
);
