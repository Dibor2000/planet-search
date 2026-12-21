import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';

/// Card displaying a normalized [CopyrightWork] (article, book, software, or
/// database) with its metadata, identifiers, abstract snippet, and Open URL action.
class CopyrightWorkCard extends StatefulWidget {
  const CopyrightWorkCard({
    required this.work,
    this.onOpenUrl,
    super.key,
  });

  final CopyrightWork work;
  final VoidCallback? onOpenUrl;

  @override
  State<CopyrightWorkCard> createState() => _CopyrightWorkCardState();
}

class _CopyrightWorkCardState extends State<CopyrightWorkCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final work = widget.work;
    final hasUrl = work.url != null && work.url!.trim().isNotEmpty;
    final dateStr = _formatDate(work.publishedDate);
    final abstractText =
        (work.abstractText != null && work.abstractText!.trim().isNotEmpty)
            ? work.abstractText!.trim()
            : l10n.copyrightNoAbstract;

    final identifiers = <String>[
      if (work.doi != null && work.doi!.trim().isNotEmpty)
        'DOI: ${work.doi!.trim()}',
      if (work.isbn != null && work.isbn!.trim().isNotEmpty)
        'ISBN: ${work.isbn!.trim()}',
      if (work.registrationNumber != null &&
          work.registrationNumber!.trim().isNotEmpty)
        l10n.copyrightRegNumberPrefix(work.registrationNumber!.trim()),
    ];

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        padding: EdgeInsets.all(spacing.md + 2),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(radii.lg),
          border: Border.all(
            color: _isHovered ? colors.textMuted : colors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: spacing.sm,
              runSpacing: spacing.xs,
              children: <Widget>[
                Wrap(
                  spacing: spacing.xs + 2,
                  runSpacing: spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    _WorkTypeBadge(type: work.type),
                    _MetaPill(label: _friendlySource(work.source)),
                    if (work.license != null && work.license!.trim().isNotEmpty)
                      _MetaPill(label: work.license!.trim()),
                  ],
                ),
                if (hasUrl)
                  AppButton(
                    key: Key('copyright_open_url_${work.id}'),
                    label: l10n.copyrightOpenUrlButton,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.sm,
                    icon: Icons.open_in_new_rounded,
                    onPressed: widget.onOpenUrl,
                  ),
              ],
            ),
            SizedBox(height: spacing.sm + 2),
            Text(
              work.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium,
            ),
            if (work.authors.isNotEmpty ||
                (work.publisher != null && work.publisher!.trim().isNotEmpty) ||
                dateStr != null) ...<Widget>[
              SizedBox(height: spacing.xs + 2),
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  if (work.authors.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.person_outline_rounded,
                          size: 14,
                          color: colors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            work.authors.join(', '),
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (work.publisher != null &&
                      work.publisher!.trim().isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.business_outlined,
                          size: 14,
                          color: colors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          work.publisher!.trim(),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  if (dateStr != null)
                    Text(
                      dateStr,
                      style: AppTypography.mono(colors, fontSize: 12).copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ],
            if (identifiers.isNotEmpty) ...<Widget>[
              SizedBox(height: spacing.xs + 4),
              Wrap(
                spacing: spacing.xs + 2,
                runSpacing: spacing.xs,
                children: <Widget>[
                  for (final idText in identifiers)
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
                        idText,
                        style: AppTypography.mono(colors, fontSize: 11),
                      ),
                    ),
                ],
              ),
            ],
            SizedBox(height: spacing.sm),
            Text(
              abstractText,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String? _formatDate(DateTime? date) {
    if (date == null) return null;
    final utc = date.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _friendlySource(String source) {
    return switch (source) {
      CrossRefCopyrightProvider.providerId => 'CrossRef',
      OpenLibraryCopyrightProvider.providerId => 'OpenLibrary',
      RospatentSoftwareProvider.providerId => 'Rospatent',
      _ => source.toUpperCase(),
    };
  }
}

class _WorkTypeBadge extends StatelessWidget {
  const _WorkTypeBadge({required this.type});

  final CopyrightWorkType type;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final (label, icon, fg, bg) = switch (type) {
      CopyrightWorkType.article => (
          l10n.copyrightTypeArticle,
          Icons.article_outlined,
          colors.accent,
          colors.accentSubtle,
        ),
      CopyrightWorkType.book => (
          l10n.copyrightTypeBook,
          Icons.menu_book_rounded,
          colors.statusPending,
          colors.statusPendingSubtle,
        ),
      CopyrightWorkType.software => (
          l10n.copyrightTypeSoftware,
          Icons.terminal_rounded,
          colors.statusActive,
          colors.statusActiveSubtle,
        ),
      CopyrightWorkType.database => (
          l10n.copyrightTypeDatabase,
          Icons.storage_rounded,
          colors.accent,
          colors.accentSubtle,
        ),
      CopyrightWorkType.creativeWork => (
          l10n.copyrightTypeCreativeWork,
          Icons.brush_outlined,
          colors.textSecondary,
          colors.surfaceElevated,
        ),
      CopyrightWorkType.unknown => (
          l10n.copyrightTypeUnknown,
          Icons.description_outlined,
          colors.textSecondary,
          colors.surfaceElevated,
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radii.pill),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: spacing.sm, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(radii.pill),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        label,
        style: textTheme.labelSmall?.copyWith(color: colors.textSecondary),
      ),
    );
  }
}
