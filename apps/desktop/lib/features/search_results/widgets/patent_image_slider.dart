import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/app_localizations.dart';

/// Builder signature for customizing how each [PatentImage] is rendered.
typedef PatentImageWidgetBuilder = Widget Function(
  BuildContext context,
  PatentImage image,
);

/// Lazy patent drawing slider with auto-advance, hover pause, dot indicators,
/// loading skeleton, and error/empty fallbacks.
class PatentImageSlider extends StatefulWidget {
  const PatentImageSlider({
    required this.images,
    this.autoPlayInterval = const Duration(seconds: 4),
    this.imageBuilder,
    super.key,
  });

  final List<PatentImage> images;
  final Duration autoPlayInterval;
  final PatentImageWidgetBuilder? imageBuilder;

  @override
  State<PatentImageSlider> createState() => _PatentImageSliderState();
}

class _PatentImageSliderState extends State<PatentImageSlider> {
  int _currentIndex = 0;
  bool _isHovered = false;
  bool _disableAnimations = false;
  Timer? _autoPlayTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations != _disableAnimations) {
      _disableAnimations = disableAnimations;
    }
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant PatentImageSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameImageList(oldWidget.images, widget.images)) {
      _currentIndex = 0;
    } else if (widget.images.isNotEmpty &&
        _currentIndex >= widget.images.length) {
      _currentIndex = 0;
    }
    _syncTimer();
  }

  @override
  void dispose() {
    _cancelTimer();
    super.dispose();
  }

  bool _sameImageList(List<PatentImage> a, List<PatentImage> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  bool get _shouldAutoPlay =>
      widget.images.length > 1 &&
      !_isHovered &&
      !_disableAnimations &&
      widget.autoPlayInterval > Duration.zero;

  void _cancelTimer() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
  }

  void _syncTimer() {
    if (!_shouldAutoPlay) {
      _cancelTimer();
      return;
    }
    if (_autoPlayTimer != null) {
      return;
    }
    _autoPlayTimer = Timer.periodic(widget.autoPlayInterval, (_) {
      if (!mounted || widget.images.length <= 1) return;
      setState(() {
        _currentIndex = (_currentIndex + 1) % widget.images.length;
      });
    });
  }

  void _restartTimer() {
    _cancelTimer();
    _syncTimer();
  }

  void _selectIndex(int index) {
    if (index < 0 || index >= widget.images.length) return;
    if (_currentIndex == index) return;
    setState(() {
      _currentIndex = index;
    });
    _restartTimer();
  }

  void _onHoverChanged(bool hovered) {
    if (_isHovered == hovered) return;
    setState(() {
      _isHovered = hovered;
    });
    _syncTimer();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    if (widget.images.isEmpty) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(radii.md),
          border: Border.all(color: colors.border),
        ),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(spacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.image_outlined,
                  size: 24,
                  color: colors.textMuted,
                ),
                SizedBox(height: spacing.xs),
                Text(
                  l10n.patentSliderNoImages,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final safeIndex = _currentIndex.clamp(0, widget.images.length - 1);
    final activeImage = widget.images[safeIndex];
    final switchDuration =
        _disableAnimations ? Duration.zero : const Duration(milliseconds: 220);

    return MouseRegion(
      onEnter: (_) => _onHoverChanged(true),
      onExit: (_) => _onHoverChanged(false),
      child: Semantics(
        image: true,
        label: l10n.patentSliderImageSemantics(
          safeIndex + 1,
          widget.images.length,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            borderRadius: BorderRadius.circular(radii.md),
            border: Border.all(color: colors.border),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radii.md),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.only(
                    left: spacing.xs,
                    right: spacing.xs,
                    top: spacing.xs,
                    bottom: widget.images.length > 1 ? 22 : spacing.xs,
                  ),
                  child: AnimatedSwitcher(
                    duration: switchDuration,
                    child: KeyedSubtree(
                      key: ValueKey<String>(
                        '${safeIndex}_${activeImage.localPath ?? activeImage.url}',
                      ),
                      child: _buildLazyImage(context, activeImage),
                    ),
                  ),
                ),
                if (widget.images.length > 1)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 4,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(radii.pill),
                          border: Border.all(color: colors.border),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              for (var i = 0;
                                  i < widget.images.length;
                                  i++) ...<Widget>[
                                if (i > 0) const SizedBox(width: 4),
                                _SliderDot(
                                  key: Key('patent_slider_dot_$i'),
                                  active: i == safeIndex,
                                  label: l10n.patentSliderImageSemantics(
                                    i + 1,
                                    widget.images.length,
                                  ),
                                  onTap: () => _selectIndex(i),
                                ),
                              ],
                            ],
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
    );
  }

  Widget _buildLazyImage(BuildContext context, PatentImage image) {
    if (widget.imageBuilder != null) {
      return widget.imageBuilder!(context, image);
    }

    final localPath = image.localPath?.trim();
    if (localPath != null && localPath.isNotEmpty) {
      return Image.file(
        File(localPath),
        fit: BoxFit.contain,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) {
            return child;
          }
          return const _SliderSkeleton();
        },
        errorBuilder: (context, error, stackTrace) =>
            const _SliderErrorFallback(),
      );
    }

    final url = image.url.trim();
    if (url.isEmpty) {
      return const _SliderErrorFallback();
    }

    return Image.network(
      url,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) {
          return child;
        }
        return const _SliderSkeleton();
      },
      errorBuilder: (context, error, stackTrace) =>
          const _SliderErrorFallback(),
    );
  }
}

class _SliderDot extends StatelessWidget {
  const _SliderDot({
    required this.active,
    required this.label,
    required this.onTap,
    super.key,
  });

  final bool active;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: active ? 14 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: active ? colors.accent : colors.textMuted,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
      ),
    );
  }
}

class _SliderSkeleton extends StatelessWidget {
  const _SliderSkeleton();

  @override
  Widget build(BuildContext context) {
    final radii = context.radii;
    return SkeletonBox(
      width: double.infinity,
      height: double.infinity,
      borderRadius: BorderRadius.circular(radii.sm),
    );
  }
}

class _SliderErrorFallback extends StatelessWidget {
  const _SliderErrorFallback();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: EdgeInsets.all(spacing.xs),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.broken_image_outlined,
              size: 22,
              color: colors.textMuted,
            ),
            SizedBox(height: spacing.xs),
            Text(
              l10n.patentSliderLoadError,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: colors.textMuted,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
