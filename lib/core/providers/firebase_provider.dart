import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether `Firebase.initializeApp` succeeded at startup.
///
/// Overridden in `main()`. Defaults to `false` so tests and unconfigured
/// platforms never touch the Firebase SDK.
final firebaseReadyProvider = Provider<bool>((ref) => false);
