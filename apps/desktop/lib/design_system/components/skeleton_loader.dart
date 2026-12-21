import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Subtle pulsing placeholder block that respects reduced-motion preferences.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    this.width,
    this.height = 16,
    this.borderRadius,
    super.key,
  });

  final double? width;
  final double height;
  final BorderRadius? borderRadius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationState();
  }

  void _syncAnimationState() {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.0;
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radii = context.radii;
    final effectiveRadius = borderRadius(radii.sm);

    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? child) {
          final Color color = Color.lerp(
            colors.surfaceElevated,
            colors.border.withValues(alpha: 0.55),
            Curves.easeInOut.transform(_controller.value),
          )!;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: color,
              borderRadius: effectiveRadius,
            ),
          );
        },
      ),
    );
  }

  BorderRadius borderRadius(double defaultRadius) =>
      widget.borderRadius ?? BorderRadius.circular(defaultRadius);
}

/// Skeleton loading card mirroring [PatentCardPlaceholder] proportions.
class PatentCardSkeleton extends StatelessWidget {
  const PatentCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;

    return ExcludeSemantics(
      child: Container(
        padding: EdgeInsets.all(spacing.md),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(radii.lg),
          border: Border.all(color: colors.border),
        ),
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
                        const SkeletonBox(width: 280, height: 18),
                        SizedBox(height: spacing.sm),
                        const SkeletonBox(width: double.infinity, height: 13),
                        SizedBox(height: spacing.xs + 2),
                        const SkeletonBox(width: 340, height: 13),
                      ],
                    ),
                    SizedBox(height: spacing.md),
                    Row(
                      children: <Widget>[
                        const SkeletonBox(width: 36, height: 22),
                        SizedBox(width: spacing.sm),
                        const SkeletonBox(width: 96, height: 14),
                        SizedBox(width: spacing.sm),
                        SkeletonBox(
                          width: 72,
                          height: 22,
                          borderRadius: BorderRadius.circular(radii.pill),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                flex: 1,
                child: SkeletonBox(
                  height: 112,
                  borderRadius: BorderRadius.circular(radii.md),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
