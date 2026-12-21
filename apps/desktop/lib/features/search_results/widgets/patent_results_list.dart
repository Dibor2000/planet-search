import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/app_localizations.dart';
import 'patent_image_slider.dart';
import 'patent_result_card.dart';

/// Virtualized patent results list using [ListView.builder] (never `shrinkWrap`)
/// with automatic scroll-near-bottom pagination and an explicit Load More action.
class PatentResultsList extends StatefulWidget {
  const PatentResultsList({
    required this.items,
    required this.visibleCount,
    this.totalUnfilteredCount,
    this.hasActiveFilters = false,
    this.onLoadMore,
    this.onResetFilters,
    this.onPatentTap,
    this.imageBuilder,
    this.scrollController,
    super.key,
  });

  final List<Patent> items;
  final int visibleCount;
  final int? totalUnfilteredCount;
  final bool hasActiveFilters;
  final VoidCallback? onLoadMore;
  final VoidCallback? onResetFilters;
  final ValueChanged<Patent>? onPatentTap;
  final PatentImageWidgetBuilder? imageBuilder;
  final ScrollController? scrollController;

  @override
  State<PatentResultsList> createState() => _PatentResultsListState();
}

class _PatentResultsListState extends State<PatentResultsList> {
  int? _lastTriggeredAtCount;

  @override
  void didUpdateWidget(covariant PatentResultsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visibleCount != oldWidget.visibleCount ||
        widget.items.length != oldWidget.items.length) {
      _lastTriggeredAtCount = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;

    if (widget.items.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: Icons.filter_list_off_rounded,
          title: widget.hasActiveFilters
              ? l10n.resultsFilteredEmptyTitle
              : l10n.searchEmptyTitle,
          description: widget.hasActiveFilters
              ? l10n.resultsFilteredEmptyDescription(
                  widget.totalUnfilteredCount ?? 0,
                )
              : null,
          actionLabel: widget.hasActiveFilters && widget.onResetFilters != null
              ? l10n.resultsResetFiltersButton
              : null,
          actionKey: widget.hasActiveFilters && widget.onResetFilters != null
              ? const Key('results_empty_reset_filters_button')
              : null,
          onAction: widget.onResetFilters,
        ),
      );
    }

    final displayedCount = math.min(widget.visibleCount, widget.items.length);
    final hasMore = displayedCount < widget.items.length;
    final remaining = widget.items.length - displayedCount;

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (!hasMore || widget.onLoadMore == null) {
          return false;
        }
        if (notification is ScrollUpdateNotification ||
            notification is OverscrollNotification) {
          if (notification.metrics.extentAfter <= 16 &&
              _lastTriggeredAtCount != displayedCount) {
            _lastTriggeredAtCount = displayedCount;
            widget.onLoadMore!();
          }
        }
        return false;
      },
      child: ListView.builder(
        key: const Key('patent_results_listview'),
        controller: widget.scrollController,
        padding: EdgeInsets.only(bottom: spacing.md),
        itemCount: displayedCount + (hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == displayedCount) {
            return Padding(
              padding: EdgeInsets.symmetric(vertical: spacing.md),
              child: Center(
                child: AppButton(
                  key: const Key('results_load_more_button'),
                  label: l10n.resultsLoadMoreButton(remaining),
                  variant: AppButtonVariant.secondary,
                  icon: Icons.expand_more_rounded,
                  onPressed: widget.onLoadMore,
                ),
              ),
            );
          }

          final patent = widget.items[index];
          return Padding(
            padding: EdgeInsets.only(bottom: spacing.sm),
            child: PatentResultCard(
              key: Key('patent_card_${patent.id}'),
              patent: patent,
              imageBuilder: widget.imageBuilder,
              onTap: widget.onPatentTap != null
                  ? () => widget.onPatentTap!(patent)
                  : null,
            ),
          );
        },
      ),
    );
  }
}
