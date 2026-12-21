import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../app_theme.dart';
import '../tokens/app_typography.dart';
import 'match_score_indicator.dart';
import 'status_badge.dart';

/// Rectangular patent summary card with left 3/4 details and right 1/4 media slot.
class PatentCardPlaceholder extends StatefulWidget {
  const PatentCardPlaceholder({
    required this.title,
    required this.summary,
    required this.country,
    required this.number,
    this.date,
    this.status = PatentStatus.unknown,
    this.statusLabel,
    this.matchScore,
    this.onTap,
    this.imageSlot,
    super.key,
  });

  final String title;
  final String summary;
  final String country;
  final String number;
  final String? date;
  final PatentStatus status;
  final String? statusLabel;
  final int? matchScore;
  final VoidCallback? onTap;
  final Widget? imageSlot;

  @override
  State<PatentCardPlaceholder> createState() => _PatentCardPlaceholderState();
}

class _PatentCardPlaceholderState extends State<PatentCardPlaceholder> {
  bool _isHovered = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final borderRadius = BorderRadius.circular(radii.lg);
    final Color borderColor;
    if (_isFocused) {
      borderColor = colors.accent;
    } else if (_isHovered && widget.onTap != null) {
      borderColor = colors.textMuted;
    } else {
      borderColor = colors.border;
    }

    final Widget cardBody = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor,
          width: _isFocused ? 1.5 : 1.0,
        ),
        boxShadow: _isFocused
            ? <BoxShadow>[
                BoxShadow(
                  color: colors.accent.withValues(alpha: 0.16),
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        child: InkWell(
          onTap: widget.onTap,
          onHover: widget.onTap != null
              ? (hovered) => setState(() => _isHovered = hovered)
              : null,
          onFocusChange: widget.onTap != null
              ? (focused) => setState(() => _isFocused = focused)
              : null,
          borderRadius: borderRadius,
          child: Padding(
            padding: EdgeInsets.all(spacing.md),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              widget.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium,
                            ),
                            SizedBox(height: spacing.xs + 2),
                            Text(
                              widget.summary,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium,
                            ),
                          ],
                        ),
                        SizedBox(height: spacing.md),
                        Wrap(
                          spacing: spacing.sm,
                          runSpacing: spacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: spacing.sm,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceElevated,
                                borderRadius: BorderRadius.circular(radii.sm),
                                border: Border.all(color: colors.border),
                              ),
                              child: Text(
                                widget.country,
                                style: textTheme.labelMedium?.copyWith(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              widget.number,
                              style: AppTypography.mono(colors, fontSize: 12),
                            ),
                            if (widget.date != null &&
                                widget.date!.isNotEmpty) ...<Widget>[
                              Text(
                                '•',
                                style: textTheme.bodySmall,
                              ),
                              Text(
                                widget.date!,
                                style: textTheme.bodySmall,
                              ),
                            ],
                            if (widget.statusLabel != null &&
                                widget.statusLabel!.isNotEmpty)
                              StatusBadge(
                                status: widget.status,
                                label: widget.statusLabel!,
                                compact: true,
                              ),
                            if (widget.matchScore != null)
                              MatchScoreIndicator(
                                score: widget.matchScore!,
                                style: MatchScoreStyle.bar,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: spacing.md),
                  Expanded(
                    flex: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 112),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(radii.md),
                        child: widget.imageSlot ??
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.surfaceElevated,
                                borderRadius: BorderRadius.circular(radii.md),
                                border: Border.all(color: colors.border),
                              ),
                              child: Center(
                                child: Icon(
                                  Icons.image_outlined,
                                  size: 28,
                                  color: colors.textMuted,
                                ),
                              ),
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: widget.onTap != null,
      container: true,
      label: '${widget.title}, ${widget.country} ${widget.number}',
      child: cardBody,
    );
  }
}
