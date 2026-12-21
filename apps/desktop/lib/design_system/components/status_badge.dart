import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../app_theme.dart';
import '../tokens/app_colors.dart';

/// Semantic patent legal status pill with leading color dot.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    required this.status,
    required this.label,
    this.compact = false,
    super.key,
  });

  final PatentStatus status;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final style = _resolveStyle(colors);
    final double dotSize = compact ? 6 : 7;

    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? spacing.sm : spacing.sm + 2,
            vertical: compact ? 2 : spacing.xs,
          ),
          decoration: BoxDecoration(
            color: style.background,
            borderRadius: BorderRadius.circular(radii.pill),
            border: Border.all(
              color: style.foreground.withValues(alpha: 0.24),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  color: style.dot,
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(width: spacing.xs + 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (compact ? textTheme.bodySmall : textTheme.labelMedium)
                    ?.copyWith(
                  color: style.foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _StatusBadgeStyle _resolveStyle(AppColorTokens colors) {
    return switch (status) {
      PatentStatus.active => _StatusBadgeStyle(
          dot: colors.statusActive,
          foreground: colors.statusActive,
          background: colors.statusActiveSubtle,
        ),
      PatentStatus.pending => _StatusBadgeStyle(
          dot: colors.statusPending,
          foreground: colors.statusPending,
          background: colors.statusPendingSubtle,
        ),
      PatentStatus.expired => _StatusBadgeStyle(
          dot: colors.statusExpired,
          foreground: colors.statusExpired,
          background: colors.statusExpiredSubtle,
        ),
      PatentStatus.revoked => _StatusBadgeStyle(
          dot: colors.statusRevoked,
          foreground: colors.statusRevoked,
          background: colors.statusRevokedSubtle,
        ),
      PatentStatus.unknown => _StatusBadgeStyle(
          dot: colors.textMuted,
          foreground: colors.textSecondary,
          background: colors.surfaceElevated,
        ),
    };
  }
}

class _StatusBadgeStyle {
  const _StatusBadgeStyle({
    required this.dot,
    required this.foreground,
    required this.background,
  });

  final Color dot;
  final Color foreground;
  final Color background;
}
