import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';

/// Displays an image from either a bundled asset path or a remote URL.
///
/// - Remote images are disk-cached via `cached_network_image`.
/// - Images are decoded at (roughly) their displayed size to save memory.
/// - Missing or failing images degrade to a neutral placeholder.
class AppImage extends StatelessWidget {
  const AppImage({
    super.key,
    required this.source,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.semanticLabel,
    this.fallbackIcon = Icons.image_outlined,
  });

  final String source;
  final BoxFit fit;
  final Alignment alignment;
  final String? semanticLabel;
  final IconData fallbackIcon;

  bool get _isRemote =>
      source.startsWith('http://') || source.startsWith('https://');

  @override
  Widget build(BuildContext context) {
    if (source.isEmpty) return _Fallback(icon: fallbackIcon);

    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final width = constraints.hasBoundedWidth
            ? (constraints.maxWidth * dpr).round()
            : null;

        if (_isRemote && kIsWeb) {
          // Firebase Storage buckets send no CORS headers by default; the
          // html <img> fallback displays them anyway (the browser caches).
          return Image.network(
            source,
            fit: fit,
            alignment: alignment,
            semanticLabel: semanticLabel,
            excludeFromSemantics: semanticLabel == null,
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : ColoredBox(color: AppColors.skeleton),
            errorBuilder: (_, _, _) => _Fallback(icon: fallbackIcon),
          );
        }

        if (_isRemote) {
          return CachedNetworkImage(
            imageUrl: source,
            fit: fit,
            alignment: alignment,
            memCacheWidth: width,
            fadeInDuration: const Duration(milliseconds: 200),
            placeholder: (_, _) => ColoredBox(color: AppColors.skeleton),
            errorWidget: (_, _, _) => _Fallback(icon: fallbackIcon),
          );
        }

        return Image.asset(
          source,
          fit: fit,
          alignment: alignment,
          cacheWidth: width,
          semanticLabel: semanticLabel,
          excludeFromSemantics: semanticLabel == null,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _Fallback(icon: fallbackIcon),
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded) return child;
            return AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: child,
            );
          },
        );
      },
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    // Soft branded backdrop instead of a flat grey box.
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AppColors.isDark
              ? const [Color(0xFF15233D), Color(0xFF1B1F3F), Color(0xFF2A2230)]
              : const [Color(0xFFEAF2FF), Color(0xFFF3EEFF), Color(0xFFFFF3E9)],
        ),
      ),
      child: Center(
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppColors.background.withValues(alpha: 0.75),
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Color(0x141D4ED8),
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, color: AppColors.primary, size: 26),
        ),
      ),
    );
  }
}
