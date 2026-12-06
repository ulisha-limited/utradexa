import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

/// Where a supplier's identity check stands.
enum VerificationRequestStatus {
  submitted,
  approved,
  rejected;

  static VerificationRequestStatus fromJson(String? value) =>
      VerificationRequestStatus.values.firstWhere(
        (s) => s.name == value,
        orElse: () => VerificationRequestStatus.submitted,
      );

  String get label => switch (this) {
    VerificationRequestStatus.submitted => 'Under review',
    VerificationRequestStatus.approved => 'Approved',
    VerificationRequestStatus.rejected => 'Needs changes',
  };
}

/// Government ID accepted for the company representative.
enum IdType {
  nationalId('National ID card'),
  passport('International passport'),
  driversLicence('Driver\'s licence'),
  votersCard('Voter\'s card');

  const IdType(this.label);

  final String label;

  /// Passports have a single photo page.
  bool get hasBack => this != IdType.passport;

  static IdType fromJson(String? value) => IdType.values.firstWhere(
    (t) => t.name == value,
    orElse: () => IdType.nationalId,
  );
}

/// Files a supplier uploads for verification.
enum VerificationDocKind {
  idFront('ID document (front)', 'The photo page or front of the card.', true),
  idBack(
    'ID document (back)',
    'The back of the card (not for passports).',
    false,
  ),
  selfie(
    'Selfie holding your ID',
    'Your face and the ID clearly visible in one photo.',
    true,
  ),
  businessCertificate(
    'Business registration certificate',
    'E.g. CAC certificate, certificate of incorporation or trade licence.',
    true,
  ),
  proofOfAddress(
    'Proof of business address',
    'A utility bill or bank statement from the last 3 months (optional).',
    false,
  );

  const VerificationDocKind(this.label, this.hint, this.required);

  final String label;
  final String hint;
  final bool required;

  static VerificationDocKind? fromName(String? value) =>
      VerificationDocKind.values.where((k) => k.name == value).firstOrNull;
}

/// One uploaded verification file. [url] is a private, unguessable download
/// link only stored in the owner/admin-readable verification record.
@immutable
class VerificationDoc {
  const VerificationDoc({
    required this.path,
    required this.url,
    required this.name,
    required this.contentType,
  });

  factory VerificationDoc.fromJson(Map<String, dynamic> json) =>
      VerificationDoc(
        path: json['path'] as String? ?? '',
        url: json['url'] as String? ?? '',
        name: json['name'] as String? ?? 'Document',
        contentType: json['content_type'] as String? ?? '',
      );

  final String path;
  final String url;
  final String name;
  final String contentType;

  bool get isImage => contentType.startsWith('image/');

  Map<String, dynamic> toJson() => {
    'path': path,
    'url': url,
    'name': name,
    'content_type': contentType,
  };
}

/// A supplier's identity & business verification (`verifications/{uid}`),
/// reviewed by U-TRADE staff. Readable only by the owner and admins.
@immutable
class SupplierVerification {
  const SupplierVerification({
    required this.uid,
    required this.legalName,
    required this.registrationNumber,
    required this.address,
    required this.country,
    required this.representativeName,
    required this.representativeRole,
    required this.idType,
    required this.documents,
    this.taxId = '',
    this.status = VerificationRequestStatus.submitted,
    this.attempts = 1,
    this.submittedAt,
    this.reviewedAt,
    this.reviewedBy,
    this.rejectionReason,
  });

  factory SupplierVerification.fromJson(String uid, Map<String, dynamic> json) {
    final docs = <VerificationDocKind, VerificationDoc>{};
    final raw = json['documents'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final kind = VerificationDocKind.fromName('${e.key}');
        if (kind != null && e.value is Map) {
          docs[kind] = VerificationDoc.fromJson(
            Map<String, dynamic>.from(e.value as Map),
          );
        }
      }
    }
    return SupplierVerification(
      uid: uid,
      legalName: json['legal_name'] as String? ?? '',
      registrationNumber: json['registration_number'] as String? ?? '',
      taxId: json['tax_id'] as String? ?? '',
      address: json['address'] as String? ?? '',
      country: json['country'] as String? ?? '',
      representativeName: json['representative_name'] as String? ?? '',
      representativeRole: json['representative_role'] as String? ?? '',
      idType: IdType.fromJson(json['id_type'] as String?),
      documents: docs,
      status: VerificationRequestStatus.fromJson(json['status'] as String?),
      attempts: (json['attempts'] as num?)?.toInt() ?? 1,
      submittedAt: parseDate(json['submitted_at']),
      reviewedAt: parseDate(json['reviewed_at']),
      reviewedBy: json['reviewed_by'] as String?,
      rejectionReason: json['rejection_reason'] as String?,
    );
  }

  final String uid;
  final String legalName;
  final String registrationNumber;
  final String taxId;
  final String address;
  final String country;
  final String representativeName;
  final String representativeRole;
  final IdType idType;
  final Map<VerificationDocKind, VerificationDoc> documents;
  final VerificationRequestStatus status;

  /// How many times the supplier has submitted.
  final int attempts;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? rejectionReason;

  /// Documents this submission must include.
  static List<VerificationDocKind> requiredFor(IdType idType) => [
    VerificationDocKind.idFront,
    if (idType.hasBack) VerificationDocKind.idBack,
    VerificationDocKind.selfie,
    VerificationDocKind.businessCertificate,
  ];

  bool get isComplete =>
      requiredFor(idType).every(documents.containsKey) &&
      legalName.trim().isNotEmpty &&
      registrationNumber.trim().isNotEmpty &&
      address.trim().isNotEmpty &&
      representativeName.trim().isNotEmpty;

  /// Fields written by the supplier when submitting (review fields are left
  /// out so a resubmission clears the previous decision).
  Map<String, dynamic> toSubmissionJson() => {
    'status': VerificationRequestStatus.submitted.name,
    'legal_name': legalName.trim(),
    'registration_number': registrationNumber.trim(),
    'tax_id': taxId.trim(),
    'address': address.trim(),
    'country': country.trim(),
    'representative_name': representativeName.trim(),
    'representative_role': representativeRole.trim(),
    'id_type': idType.name,
    'documents': {
      for (final e in documents.entries) e.key.name: e.value.toJson(),
    },
    'attempts': attempts,
  };

  SupplierVerification copyWith({
    VerificationRequestStatus? status,
    DateTime? reviewedAt,
    String? reviewedBy,
    String? rejectionReason,
    DateTime? submittedAt,
  }) => SupplierVerification(
    uid: uid,
    legalName: legalName,
    registrationNumber: registrationNumber,
    taxId: taxId,
    address: address,
    country: country,
    representativeName: representativeName,
    representativeRole: representativeRole,
    idType: idType,
    documents: documents,
    attempts: attempts,
    status: status ?? this.status,
    submittedAt: submittedAt ?? this.submittedAt,
    reviewedAt: reviewedAt ?? this.reviewedAt,
    reviewedBy: reviewedBy ?? this.reviewedBy,
    rejectionReason: rejectionReason ?? this.rejectionReason,
  );
}
