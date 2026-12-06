import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../widgets/state_views.dart';
import 'app_routes.dart';

/// Shown for unknown routes (e.g. a malformed deep link).
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key, required this.uri});

  final Uri uri;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: EmptyStateView(
          icon: Icons.explore_off_outlined,
          title: 'Page not found',
          message: 'We couldn\'t find "${uri.path}".',
          actionLabel: 'Go to marketplace',
          onAction: () => context.go(AppRoutes.home),
        ),
      ),
    );
  }
}
