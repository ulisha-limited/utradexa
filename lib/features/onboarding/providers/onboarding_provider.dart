import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/preferences_repository.dart';

/// Whether the first-launch welcome flow has been completed on this device.
class OnboardingNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(preferencesRepositoryProvider).isOnboardingComplete;

  Future<void> complete() async {
    if (state) return;
    state = true;
    await ref.read(preferencesRepositoryProvider).setOnboardingComplete(true);
  }

  /// Development helper: shows the welcome screen again on next navigation.
  Future<void> reset() async {
    state = false;
    await ref.read(preferencesRepositoryProvider).setOnboardingComplete(false);
  }
}

final onboardingProvider = NotifierProvider<OnboardingNotifier, bool>(
  OnboardingNotifier.new,
);
