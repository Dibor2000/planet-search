import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../tokens/app_colors.dart';

/// Display mode for [MatchScoreIndicator].
enum MatchScoreStyle {
  ring,
  bar,
}

/// Color-coded match percentage indicator for search relevance scores (0..100).
class MatchScoreIndicator extends StatelessWidget {
  const MatchScoreIndicator({
    required this.score,
    this.style = MatchScoreStyle.ring,
    this.label,
    super.key,
  });

  final int score;
  final MatchScoreStyle style;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final int clamped = score.clamp(0, 100);
    final double fraction = clamped / 100.0;
    final _MatchPalette palette = _resolvePalette(colors, clamped);

    final String semanticText = (label != null && label!.isNotEmpty)
        ? '$label $clamped%'
        : '$clamped%';

    final Widget indicator = switch (style) {
      MatchScoreStyle.ring => Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 38,
              height: 38,
              child: CustomPaint(
                painter: _ScoreRingPainter(
                  fraction: fraction,
                  activeColor: palette.foreground,
                  trackColor: palette.track,
                  strokeWidth: 3.5,
                ),
                child: Center(
                  child: Text(
                    '$clamped%',
                    style: textTheme.bodySmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
            if (label != null && label!.isNotEmpty) ...<Widget>[
              SizedBox(width: spacing.sm),
              Text(
                label!,
                style: textTheme.labelMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      MatchScoreStyle.bar => ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 96, maxWidth: 160),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  if (label != null && label!.isNotEmpty)
                    Flexible(
                      child: Text(
                        label!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  SizedBox(width: spacing.xs),
                  Text(
                    '$clamped%',
                    style: textTheme.labelMedium?.copyWith(
                      color: palette.foreground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.xs),
              ClipRRect(
                borderRadius: BorderRadius.circular(radii.pill),
                child: SizedBox(
                  height: 6,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      ColoredBox(color: palette.track),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: fraction,
                        child: ColoredBox(color: palette.foreground),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
    };

    return Semantics(
      label: semanticText,
      value: '$clamped%',
      readOnly: true,
      child: ExcludeSemantics(child: indicator),
    );
  }

  _MatchPalette _resolvePalette(AppColorTokens colors, int value) {
    if (value >= 75) {
      return _MatchPalette(
        foreground: colors.statusActive,
        track: colors.statusActiveSubtle,
      );
    }
    if (value >= 45) {
      return _MatchPalette(
        foreground: colors.statusPending,
        track: colors.statusPendingSubtle,
      );
    }
    return _MatchPalette(
      foreground: colors.textMuted,
      track: colors.surfaceElevated,
    );
  }
}

class _MatchPalette {
  const _MatchPalette({
    required this.foreground,
    required this.track,
  });

  final Color foreground;
  final Color track;
}

class _ScoreRingPainter extends CustomPainter {
  const _ScoreRingPainter({
    required this.fraction,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double fraction;
  final Color activeColor;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    if (fraction <= 0) {
      return;
    }

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScoreRingPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
