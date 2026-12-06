import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import 'admin_repository.dart' show AdminActor;
import 'trade_repository.dart' show TradeException;

/// SMTP settings for notification emails (`mail_settings/config`; the
/// password is stored separately and can't be read back).
@immutable
class MailSettings {
  const MailSettings({
    this.enabled = false,
    this.host = '',
    this.port = 465,
    this.secure = true,
    this.user = '',
    this.fromName = 'U-TRADE',
    this.fromEmail = '',
    this.appUrl = 'https://utradexa.web.app',
    this.hasPassword = false,
  });

  factory MailSettings.fromJson(Map<String, dynamic> json) => MailSettings(
    enabled: json['enabled'] as bool? ?? false,
    host: json['host'] as String? ?? '',
    port: (json['port'] as num?)?.toInt() ?? 465,
    secure: json['secure'] as bool? ?? true,
    user: json['user'] as String? ?? '',
    fromName: json['from_name'] as String? ?? 'U-TRADE',
    fromEmail: json['from_email'] as String? ?? '',
    appUrl: json['app_url'] as String? ?? 'https://utradexa.web.app',
    hasPassword: json['has_password'] as bool? ?? false,
  );

  final bool enabled;
  final String host;
  final int port;

  /// SSL/TLS from the start (port 465). Off = STARTTLS (port 587).
  final bool secure;
  final String user;
  final String fromName;
  final String fromEmail;

  /// Links in emails open this web app.
  final String appUrl;
  final bool hasPassword;

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'host': host.trim(),
    'port': port,
    'secure': secure,
    'user': user.trim(),
    'from_name': fromName.trim(),
    'from_email': fromEmail.trim(),
    'app_url': appUrl.trim(),
    'has_password': hasPassword,
  };

  MailSettings copyWith({bool? enabled, bool? secure, bool? hasPassword}) =>
      MailSettings(
        enabled: enabled ?? this.enabled,
        host: host,
        port: port,
        secure: secure ?? this.secure,
        user: user,
        fromName: fromName,
        fromEmail: fromEmail,
        appUrl: appUrl,
        hasPassword: hasPassword ?? this.hasPassword,
      );
}

abstract interface class MailSettingsRepository {
  Stream<MailSettings> watch();

  /// Saves the settings; [password] is only written when not empty.
  Future<void> save(AdminActor by, MailSettings settings, {String password});

  /// Sends a test email to the signed-in admin; returns the address.
  Future<String> sendTest();
}

class FirestoreMailSettingsRepository implements MailSettingsRepository {
  FirestoreMailSettingsRepository({
    FirebaseFirestore? db,
    FirebaseFunctions? functions,
  }) : _db = db ?? FirebaseFirestore.instance,
       _functions =
           functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  @override
  Stream<MailSettings> watch() => _db
      .doc('mail_settings/config')
      .snapshots()
      .map((d) => MailSettings.fromJson(d.data() ?? const {}))
      .handleError((Object e) {
        throw const TradeException('Couldn\'t load email settings.');
      });

  @override
  Future<void> save(
    AdminActor by,
    MailSettings settings, {
    String password = '',
  }) async {
    try {
      final batch = _db.batch();
      final hasPassword = settings.hasPassword || password.isNotEmpty;
      batch.set(_db.doc('mail_settings/config'), {
        ...settings.copyWith(hasPassword: hasPassword).toJson(),
        'updated_at': FieldValue.serverTimestamp(),
        'updated_by': by.email,
      });
      if (password.isNotEmpty) {
        batch.set(_db.doc('mail_settings/secrets'), {
          'smtp_password': password,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
      batch.set(_db.collection('admin_logs').doc(), {
        'admin_id': by.uid,
        'admin_email': by.email,
        'action': 'Updated email settings',
        'target': 'mail_settings',
        'details': settings.enabled ? 'enabled' : 'disabled',
        'at': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } on FirebaseException catch (e) {
      throw TradeException(
        e.code == 'permission-denied'
            ? 'Only admins can change email settings.'
            : 'Couldn\'t save email settings.',
        e,
      );
    }
  }

  @override
  Future<String> sendTest() async {
    try {
      final res = await _functions
          .httpsCallable('sendTestEmail')
          .call<Map<String, dynamic>>();
      return Map<String, dynamic>.from(res.data)['sentTo'] as String? ?? '';
    } on FirebaseFunctionsException catch (e) {
      throw TradeException(e.message ?? 'The test email failed.');
    }
  }
}

class UnavailableMailSettingsRepository implements MailSettingsRepository {
  const UnavailableMailSettingsRepository();

  @override
  Stream<MailSettings> watch() => Stream.value(const MailSettings());
  @override
  Future<void> save(
    AdminActor by,
    MailSettings settings, {
    String password = '',
  }) async => throw TradeException.notConfigured;
  @override
  Future<String> sendTest() async => throw TradeException.notConfigured;
}

final mailSettingsRepositoryProvider = Provider<MailSettingsRepository>(
  (ref) => ref.watch(firebaseReadyProvider)
      ? FirestoreMailSettingsRepository()
      : const UnavailableMailSettingsRepository(),
);

final mailSettingsProvider = StreamProvider<MailSettings>(
  (ref) => ref.watch(mailSettingsRepositoryProvider).watch(),
);
