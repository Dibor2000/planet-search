import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/app_localizations.dart';
import '../../search_results/widgets/patent_image_slider.dart';

/// Horizontal thumbnail strip of patent drawings with a zoomable fullscreen dialog.
class PatentGallery extends StatelessWidget {
  const PatentGallery({
    required this.images,
    this.imageBuilder,
    super.key,
  });

  final List<PatentImage> images;
  final PatentImageWidgetBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    if (images.isEmpty) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(spacing.lg),
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(radii.md),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.image_not_supported_outlined,
              size: 18,
              color: colors.textMuted,
            ),
            SizedBox(width: spacing.sm),
            Text(
              l10n.patentDetailNoImages,
              style: textTheme.bodyMedium?.copyWith(color: colors.textMuted),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 156,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: images.length,
        separatorBuilder: (_, __) => SizedBox(width: spacing.md),
        itemBuilder: (context, index) {
          final image = images[index];
          final caption = (image.description != null &&
                  image.description!.trim().isNotEmpty)
              ? image.description!.trim()
              : l10n.patentDetailGalleryPageIndicator(index + 1, images.length);

          return SizedBox(
            width: 172,
            child: Material(
              color: colors.surfaceElevated,
              borderRadius: BorderRadius.circular(radii.md),
              child: InkWell(
                key: Key('patent_gallery_thumb_$index'),
                borderRadius: BorderRadius.circular(radii.md),
                onTap: () => _openFullscreen(context, index),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radii.md),
                    border: Border.all(color: colors.border),
                  ),
                  padding: EdgeInsets.all(spacing.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(radii.sm),
                          child: _PatentImageView(
                            image: image,
                            imageBuilder: imageBuilder,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      SizedBox(height: spacing.xs),
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openFullscreen(BuildContext context, int initialIndex) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => _PatentGalleryFullscreenDialog(
        images: images,
        initialIndex: initialIndex,
        imageBuilder: imageBuilder,
      ),
    );
  }
}

class _PatentGalleryFullscreenDialog extends StatefulWidget {
  const _PatentGalleryFullscreenDialog({
    required this.images,
    required this.initialIndex,
    this.imageBuilder,
  });

  final List<PatentImage> images;
  final int initialIndex;
  final PatentImageWidgetBuilder? imageBuilder;

  @override
  State<_PatentGalleryFullscreenDialog> createState() =>
      _PatentGalleryFullscreenDialogState();
}

class _PatentGalleryFullscreenDialogState
    extends State<_PatentGalleryFullscreenDialog> {
  late int _currentIndex;
  late final TransformationController _transformController;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.images.length - 1);
    _transformController = TransformationController();
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _goTo(int nextIndex) {
    if (nextIndex < 0 || nextIndex >= widget.images.length) return;
    setState(() {
      _currentIndex = nextIndex;
      _transformController.value = Matrix4.identity();
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _goTo(_currentIndex - 1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _goTo(_currentIndex + 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final image = widget.images[_currentIndex];
    final hasPrev = _currentIndex > 0;
    final hasNext = _currentIndex < widget.images.length - 1;
    final pageIndicator = l10n.patentDetailGalleryPageIndicator(
      _currentIndex + 1,
      widget.images.length,
    );
    final subtitle = image.description?.trim();

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Dialog(
        key: const Key('patent_gallery_fullscreen_dialog'),
        backgroundColor: colors.surface,
        elevation: 0,
        insetPadding: EdgeInsets.all(spacing.lg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.lg),
          side: BorderSide(color: colors.border),
        ),
        child: SizedBox(
          width: 960,
          height: 680,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.md,
                  vertical: spacing.sm,
                ),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            pageIndicator,
                            style: textTheme.titleSmall,
                          ),
                          if (subtitle != null && subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    AppTooltip(
                      message: l10n.patentDetailGalleryCloseTooltip,
                      child: IconButton(
                        key: const Key('patent_gallery_close_button'),
                        icon: Icon(
                          Icons.close_rounded,
                          color: colors.textPrimary,
                        ),
                        tooltip: l10n.patentDetailGalleryCloseTooltip,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: spacing.sm),
                      child: AppTooltip(
                        message: l10n.patentDetailGalleryPrevTooltip,
                        child: IconButton(
                          key: const Key('patent_gallery_prev_button'),
                          icon: Icon(
                            Icons.chevron_left_rounded,
                            size: 28,
                            color: hasPrev
                                ? colors.textPrimary
                                : colors.textMuted.withValues(alpha: 0.4),
                          ),
                          tooltip: l10n.patentDetailGalleryPrevTooltip,
                          onPressed:
                              hasPrev ? () => _goTo(_currentIndex - 1) : null,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.all(spacing.md),
                        child: Container(
                          decoration: BoxDecoration(
                            color: colors.background,
                            borderRadius: BorderRadius.circular(radii.md),
                            border: Border.all(color: colors.border),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(radii.md),
                            child: InteractiveViewer(
                              key: const Key('patent_gallery_interactive_viewer'),
                              transformationController: _transformController,
                              minScale: 0.5,
                              maxScale: 5.0,
                              child: Center(
                                child: _PatentImageView(
                                  image: image,
                                  imageBuilder: widget.imageBuilder,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: spacing.sm),
                      child: AppTooltip(
                        message: l10n.patentDetailGalleryNextTooltip,
                        child: IconButton(
                          key: const Key('patent_gallery_next_button'),
                          icon: Icon(
                            Icons.chevron_right_rounded,
                            size: 28,
                            color: hasNext
                                ? colors.textPrimary
                                : colors.textMuted.withValues(alpha: 0.4),
                          ),
                          tooltip: l10n.patentDetailGalleryNextTooltip,
                          onPressed:
                              hasNext ? () => _goTo(_currentIndex + 1) : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PatentImageView extends StatelessWidget {
  const _PatentImageView({
    required this.image,
    required this.fit,
    this.imageBuilder,
  });

  final PatentImage image;
  final BoxFit fit;
  final PatentImageWidgetBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    if (imageBuilder != null) {
      return imageBuilder!(context, image);
    }

    final colors = context.colors;
    final radii = context.radii;
    final localPath = image.localPath?.trim();

    if (localPath != null && localPath.isNotEmpty) {
      return Image.file(
        File(localPath),
        fit: fit,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) {
            return child;
          }
          return SkeletonBox(
            width: double.infinity,
            height: double.infinity,
            borderRadius: BorderRadius.circular(radii.sm),
          );
        },
        errorBuilder: (_, __, ___) => _errorIcon(colors),
      );
    }

    final url = image.url.trim();
    if (url.isEmpty) {
      return _errorIcon(colors);
    }

    return Image.network(
      url,
      fit: fit,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return SkeletonBox(
          width: double.infinity,
          height: double.infinity,
          borderRadius: BorderRadius.circular(radii.sm),
        );
      },
      errorBuilder: (_, __, ___) => _errorIcon(colors),
    );
  }

  Widget _errorIcon(AppColorTokens colors) {
    return Center(
      child: Icon(
        Icons.broken_image_outlined,
        size: 28,
        color: colors.textMuted,
      ),
    );
  }
}
