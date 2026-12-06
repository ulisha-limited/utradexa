import '../../data/repositories/trade_repository.dart';
import '../../models/supplier.dart';
import '../../models/user_profile.dart';

/// Writes a member's profile and, for suppliers, their company record.
///
/// The company starts as [VerificationStatus.unverified]; only U-TRADE staff can
/// mark it verified.
Future<void> saveMemberProfile(
  TradeRepository trade, {
  required String uid,
  required String email,
  required UserRole role,
  required String fullName,
  required String country,
  String? companyName,
  String? businessType,
  String? phone,
  Supplier? existingCompany,
}) async {
  String? clean(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();

  await trade.saveProfile(
    UserProfile(
      uid: uid,
      role: role,
      fullName: fullName.trim(),
      email: email,
      country: country.trim(),
      companyName: clean(companyName),
      phone: clean(phone),
    ),
  );

  if (role == UserRole.supplier) {
    final base = existingCompany;
    await trade.saveSupplier(
      Supplier(
        id: uid,
        name: clean(companyName) ?? fullName.trim(),
        country: country.trim(),
        businessType: clean(businessType) ?? base?.businessType,
        verificationStatus:
            base?.verificationStatus ?? VerificationStatus.unverified,
        city: base?.city,
        description: base?.description,
        categoryIds: base?.categoryIds ?? const [],
        website: base?.website,
        yearEstablished: base?.yearEstablished,
      ),
    );
  }
}
