import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/auth_repository.dart';
import '../../../models/app_user.dart';

/// The signed-in user, or `null` for guests. Updates on sign-in, sign-out and
/// profile changes (name, email verification).
final authStateProvider = StreamProvider<AppUser?>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return repository.userChanges();
});

/// Synchronous view of [authStateProvider]; `null` while loading or signed out.
final currentUserProvider = Provider<AppUser?>((ref) {
  return ref.watch(authStateProvider).value;
});
