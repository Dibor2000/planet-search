import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../../app/auth_controller.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/app_localizations.dart';
import '../home_controller.dart';
import '../search_mode.dart';

/// Reusable SQLite-backed search history sidebar with grouping, filtering, and footer.
class HistorySidebar extends ConsumerStatefulWidget {
  const HistorySidebar({
    required this.onCollapse,
    this.onItemSelected,
    super.key,
  });

  final VoidCallback onCollapse;
  final ValueChanged<SearchHistoryItem>? onItemSelected;

  @override
  ConsumerState<HistorySidebar> createState() => _HistorySidebarState();
}

class _HistorySidebarState extends ConsumerState<HistorySidebar> {
  late final TextEditingController _filterController;
  final Map<String, bool> _sessionExpandedOverrides = <String, bool>{};

  @override
  void initState() {
    super.initState();
    _filterController = TextEditingController(
      text: ref.read(homeControllerProvider).historyFilter,
    );
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final homeState = ref.watch(homeControllerProvider);
    final controller = ref.read(homeControllerProvider.notifier);
    final historyAsync = ref.watch(searchHistoryStreamProvider);
    final profile = ref.watch(authControllerProvider).valueOrNull?.profile;

    return ColoredBox(
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 56,
            padding: EdgeInsets.only(left: spacing.md, right: spacing.xs),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 18,
                  color: colors.textSecondary,
                ),
                SizedBox(width: spacing.sm),
                Expanded(
                  child: Text(
                    l10n.homeHistoryTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                AppTooltip(
                  message: l10n.homeHistoryCollapseTooltip,
                  child: IconButton(
                    key: const Key('collapse_history_button'),
                    icon: Icon(
                      Icons.chevron_left_rounded,
                      size: 20,
                      color: colors.textSecondary,
                    ),
                    tooltip: l10n.homeHistoryCollapseTooltip,
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onCollapse,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              spacing.sm + 2,
              spacing.sm,
              spacing.sm + 2,
              spacing.sm,
            ),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: colors.surfaceElevated,
                borderRadius: BorderRadius.circular(radii.md),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: [
                  SizedBox(width: spacing.sm),
                  Icon(
                    Icons.search_rounded,
                    size: 16,
                    color: colors.textMuted,
                  ),
                  SizedBox(width: spacing.xs + 2),
                  Expanded(
                    child: TextField(
                      key: const Key('history_search_field'),
                      controller: _filterController,
                      onChanged: controller.setHistoryFilter,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textPrimary,
                      ),
                      cursorColor: colors.accent,
                      decoration: InputDecoration(
                        hintText: l10n.homeHistorySearchHint,
                        hintStyle: textTheme.bodySmall?.copyWith(
                          color: colors.textMuted,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          vertical: spacing.xs + 2,
                        ),
                      ),
                    ),
                  ),
                  if (homeState.historyFilter.isNotEmpty)
                    IconButton(
                      key: const Key('history_search_clear_button'),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: colors.textMuted,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      onPressed: () {
                        _filterController.clear();
                        controller.setHistoryFilter('');
                      },
                    ),
                ],
              ),
            ),
          ),
          Divider(height: 1, thickness: 1, color: colors.border),
          Expanded(
            child: historyAsync.when(
              loading: () => const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (error, _) => Padding(
                padding: EdgeInsets.all(spacing.md),
                child: Text(
                  error.toString(),
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.statusRevoked,
                  ),
                ),
              ),
              data: (items) {
                final isFiltering = homeState.historyFilter.trim().isNotEmpty;
                final grouped = groupSearchHistory(
                  items,
                  currentSessionId: homeState.currentSessionId,
                  filter: homeState.historyFilter,
                );

                if (items.isEmpty) {
                  return _SidebarEmptyView(
                    icon: Icons.manage_search_rounded,
                    message: l10n.homeHistoryEmptyTitle,
                  );
                }

                if (grouped.isEmpty) {
                  return _SidebarEmptyView(
                    icon: Icons.filter_list_off_rounded,
                    message: l10n.homeHistoryEmptyFilter,
                  );
                }

                return ListView(
                  padding: EdgeInsets.symmetric(
                    horizontal: spacing.xs + 2,
                    vertical: spacing.sm,
                  ),
                  children: [
                    if (grouped.pinned.isNotEmpty)
                      _HistoryGroupSection(
                        title: l10n.homeHistoryGroupPinned,
                        items: grouped.pinned,
                        activeQuery: homeState.activeQuery,
                        onSelect: (item) {
                          controller.selectHistoryItem(item);
                          widget.onItemSelected?.call(item);
                        },
                        onTogglePin: controller.togglePin,
                        onDelete: (item) =>
                            controller.deleteHistoryItem(item.id),
                      ),
                    for (final group in grouped.sessions)
                      _HistorySessionCard(
                        group: group,
                        expanded: isFiltering
                            ? true
                            : (_sessionExpandedOverrides[group.sessionId] ??
                                group.isCurrentSession),
                        activeQuery: homeState.activeQuery,
                        onToggleExpanded: () {
                          final currentExpanded =
                              _sessionExpandedOverrides[group.sessionId] ??
                                  group.isCurrentSession;
                          setState(() {
                            _sessionExpandedOverrides[group.sessionId] =
                                !currentExpanded;
                          });
                        },
                        onSelect: (item) {
                          controller.selectHistoryItem(item);
                          widget.onItemSelected?.call(item);
                        },
                        onTogglePin: controller.togglePin,
                        onDelete: (item) =>
                            controller.deleteHistoryItem(item.id),
                        onDeleteSession: () => controller.deleteSession(
                          group.items
                              .map((item) => item.id)
                              .toList(growable: false),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          Divider(height: 1, thickness: 1, color: colors.border),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.sm + 2,
              vertical: spacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    key: const Key('home_profile_badge'),
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.sm,
                      vertical: spacing.xs + 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceElevated,
                      borderRadius: BorderRadius.circular(radii.md),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: colors.accentSubtle,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.person_outline_rounded,
                            size: 16,
                            color: colors.accent,
                          ),
                        ),
                        SizedBox(width: spacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                profile?.displayName ?? 'Guest',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelMedium?.copyWith(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (profile?.isGuest ?? true)
                                Text(
                                  l10n.homeGuestProfileLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    fontSize: 11,
                                    color: colors.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(width: spacing.xs),
                AppTooltip(
                  message: l10n.homeSettingsTooltip,
                  child: IconButton(
                    key: const Key('open_settings_button'),
                    icon: Icon(
                      Icons.settings_outlined,
                      size: 19,
                      color: colors.textSecondary,
                    ),
                    tooltip: l10n.homeSettingsTooltip,
                    onPressed: () => context.go('/settings'),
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

class _SidebarEmptyView extends StatelessWidget {
  const _SidebarEmptyView({
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: EdgeInsets.all(spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: colors.textMuted),
            SizedBox(height: spacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistorySessionCard extends StatelessWidget {
  const _HistorySessionCard({
    required this.group,
    required this.expanded,
    required this.activeQuery,
    required this.onToggleExpanded,
    required this.onSelect,
    required this.onTogglePin,
    required this.onDelete,
    required this.onDeleteSession,
  });

  final HistorySessionGroup group;
  final bool expanded;
  final String? activeQuery;
  final VoidCallback onToggleExpanded;
  final ValueChanged<SearchHistoryItem> onSelect;
  final ValueChanged<SearchHistoryItem> onTogglePin;
  final ValueChanged<SearchHistoryItem> onDelete;
  final VoidCallback onDeleteSession;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final title = group.isCurrentSession
        ? l10n.homeHistoryCurrentSession
        : _formatSessionTitle(l10n, group);

    return Padding(
      padding: EdgeInsets.only(bottom: spacing.sm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceElevated.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(radii.md),
          border: Border.all(
            color: group.isCurrentSession
                ? colors.accent.withValues(alpha: 0.35)
                : colors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(radii.md),
              child: InkWell(
                key: Key('history_session_${group.sessionId}'),
                borderRadius: BorderRadius.circular(radii.md),
                onTap: onToggleExpanded,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: spacing.sm,
                    vertical: spacing.xs + 2,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        group.isCurrentSession
                            ? Icons.bolt_rounded
                            : Icons.schedule_rounded,
                        size: 15,
                        color: group.isCurrentSession
                            ? colors.accent
                            : colors.textMuted,
                      ),
                      SizedBox(width: spacing.xs + 2),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelMedium?.copyWith(
                                color: group.isCurrentSession
                                    ? colors.accent
                                    : colors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              l10n.homeHistorySessionQueryCount(
                                group.items.length,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      AppTooltip(
                        message: l10n.homeHistoryDeleteSessionTooltip,
                        child: IconButton(
                          key: Key('history_delete_session_${group.sessionId}'),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 16,
                            color: colors.textMuted,
                          ),
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(
                            minWidth: 26,
                            minHeight: 26,
                          ),
                          onPressed: onDeleteSession,
                        ),
                      ),
                      Icon(
                        expanded
                            ? Icons.expand_more_rounded
                            : Icons.chevron_right_rounded,
                        size: 18,
                        color: colors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (expanded) ...[
              Divider(height: 1, thickness: 1, color: colors.border),
              Padding(
                padding: EdgeInsets.all(spacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in group.items)
                      _HistoryItemTile(
                        item: item,
                        isActive: activeQuery == item.query,
                        onTap: () => onSelect(item),
                        onTogglePin: () => onTogglePin(item),
                        onDelete: () => onDelete(item),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _formatSessionTitle(
    AppLocalizations l10n,
    HistorySessionGroup group,
  ) {
    final local = group.startedAt.toLocal();
    final now = DateTime.now().toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final itemDay = DateTime(local.year, local.month, local.day);
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');

    if (!itemDay.isBefore(today)) {
      return group.isLegacyDateGroup
          ? l10n.homeHistoryGroupToday
          : '${l10n.homeHistoryGroupToday}, $hh:$mm';
    }
    if (itemDay == yesterday) {
      return group.isLegacyDateGroup
          ? l10n.homeHistoryGroupYesterday
          : '${l10n.homeHistoryGroupYesterday}, $hh:$mm';
    }
    final dd = local.day.toString().padLeft(2, '0');
    final mo = local.month.toString().padLeft(2, '0');
    final yyyy = local.year.toString().padLeft(4, '0');
    return group.isLegacyDateGroup
        ? '$dd.$mo.$yyyy'
        : '$dd.$mo.$yyyy, $hh:$mm';
  }
}

class _HistoryGroupSection extends StatelessWidget {
  const _HistoryGroupSection({
    required this.title,
    required this.items,
    required this.activeQuery,
    required this.onSelect,
    required this.onTogglePin,
    required this.onDelete,
  });

  final String title;
  final List<SearchHistoryItem> items;
  final String? activeQuery;
  final ValueChanged<SearchHistoryItem> onSelect;
  final ValueChanged<SearchHistoryItem> onTogglePin;
  final ValueChanged<SearchHistoryItem> onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(bottom: spacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.sm,
              vertical: spacing.xs,
            ),
            child: Text(
              title,
              style: textTheme.labelSmall?.copyWith(
                color: colors.textMuted,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
          ),
          for (final item in items)
            _HistoryItemTile(
              item: item,
              isActive: activeQuery == item.query,
              onTap: () => onSelect(item),
              onTogglePin: () => onTogglePin(item),
              onDelete: () => onDelete(item),
            ),
        ],
      ),
    );
  }
}

class _HistoryItemTile extends StatelessWidget {
  const _HistoryItemTile({
    required this.item,
    required this.isActive,
    required this.onTap,
    required this.onTogglePin,
    required this.onDelete,
  });

  final SearchHistoryItem item;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final mode = SearchMode.fromStorageKey(item.mode);

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: isActive ? colors.accentSubtle : Colors.transparent,
        borderRadius: BorderRadius.circular(radii.md),
        child: InkWell(
          key: Key('history_item_${item.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(radii.md),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              spacing.sm,
              spacing.xs + 2,
              spacing.xs,
              spacing.xs + 2,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.query,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: isActive ? colors.accent : colors.textPrimary,
                          fontWeight:
                              isActive ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${mode.label(l10n)} · ${l10n.homeHistoryResultCount(item.resultCount)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                AppTooltip(
                  message: item.pinned
                      ? l10n.homeHistoryUnpinTooltip
                      : l10n.homeHistoryPinTooltip,
                  child: IconButton(
                    key: Key('history_pin_${item.id}'),
                    icon: Icon(
                      item.pinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      size: 15,
                      color: item.pinned ? colors.accent : colors.textMuted,
                    ),
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(
                      minWidth: 26,
                      minHeight: 26,
                    ),
                    onPressed: onTogglePin,
                  ),
                ),
                AppTooltip(
                  message: l10n.homeHistoryDeleteTooltip,
                  child: IconButton(
                    key: Key('history_delete_${item.id}'),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 15,
                      color: colors.textMuted,
                    ),
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(
                      minWidth: 26,
                      minHeight: 26,
                    ),
                    onPressed: onDelete,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
