import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';

/// Brand mark used on the setup screen and later in app bars.
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 48,
    this.showTagline = false,
    this.tagline,
    this.onDark = false,
  });

  final double size;
  final bool showTagline;
  final String? tagline;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final textColor = onDark ? Colors.white : AppColors.ink;
    return Semantics(
      label: 'AgroConnect',
      header: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: onDark
                  ? Colors.white.withValues(alpha: 0.16)
                  : AppColors.primary,
              borderRadius: BorderRadius.circular(size * 0.3),
            ),
            child: Icon(
              Icons.eco_rounded,
              size: size * 0.58,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: AppSpacing.sm + 4),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'AgroConnect',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    fontSize: size * 0.46,
                  ),
                ),
                if (showTagline && tagline != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      tagline!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: onDark
                            ? Colors.white.withValues(alpha: 0.88)
                            : AppColors.inkMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
