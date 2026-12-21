import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/app_localizations.dart';
import 'patent_image_slider.dart';

/// Breakpoint below which [PatentResultCard] stacks its image slider below metadata.
const double kPatentCardCompactBreakpoint = 520;

/// Rectangular patent result card with a 3/4 details column on the left and a
/// 1/4 [PatentImageSlider] on the right (stacking responsively on narrow widths).
class PatentResultCard extends StatefulWidget {
  const PatentResultCard({
    required this.patent,
    this.onTap,
    this.imageBuilder,
    this.imageAutoPlayInterval = const Duration(seconds: 4),
    super.key,
  });

  final Patent patent;
  final VoidCallback? onTap;
  final PatentImageWidgetBuilder? imageBuilder;
  final Duration imageAutoPlayInterval;

  @override
  State<PatentResultCard> createState() => _PatentResultCardState();
}

class _PatentResultCardState extends State<PatentResultCard> {
  bool _isHovered = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final patent = widget.patent;
    final borderRadius = BorderRadius.circular(radii.lg);
    final Color borderColor;
    if (_isFocused) {
      borderColor = colors.accent;
    } else if (_isHovered && widget.onTap != null) {
      borderColor = colors.textMuted;
    } else {
      borderColor = colors.border;
    }

    final countryCode = patent.country.trim().toUpperCase();
    final abstractText =
        (patent.abstract != null && patent.abstract!.trim().isNotEmpty)
            ? patent.abstract!.trim()
            : l10n.patentNoAbstract;
    final pubDateStr = _formatDate(patent.pubDate);
    final filingDateStr =
        pubDateStr == null ? _formatDate(patent.filingDate) : null;
    final statusLabel = _localizedStatus(l10n, patent.status);
    final matchScore = patent.score?.round().clamp(0, 100);
    final ipcBadges = <String>[...patent.ipc, ...patent.cpc].take(2).toList();

    Widget buildDetails() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                patent.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium,
              ),
              SizedBox(height: spacing.xs),
              Text(
                abstractText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    _CountryBadge(countryCode: countryCode),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 185),
                      child: Text(
                        patent.number,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.mono(colors, fontSize: 12),
                      ),
                    ),
                    if (pubDateStr != null) ...<Widget>[
                      Text('•', style: textTheme.bodySmall),
                      Text(pubDateStr, style: textTheme.bodySmall),
                    ] else if (filingDateStr != null) ...<Widget>[
                      Text('•', style: textTheme.bodySmall),
                      Text(
                        l10n.patentCardFilingDatePrefix(filingDateStr),
                        style: textTheme.bodySmall,
                      ),
                    ],
                    StatusBadge(
                      status: patent.status,
                      label: statusLabel,
                      compact: true,
                    ),
                    for (final ipc in ipcBadges)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: spacing.xs + 2,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceElevated,
                            borderRadius: BorderRadius.circular(radii.sm),
                            border: Border.all(color: colors.border),
                          ),
                          child: Text(
                            ipc,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.mono(colors, fontSize: 11)
                                .copyWith(color: colors.textSecondary),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (matchScore != null) ...<Widget>[
                SizedBox(width: spacing.sm),
                SizedBox(
                  width: 96,
                  child: MatchScoreIndicator(
                    score: matchScore,
                    style: MatchScoreStyle.bar,
                  ),
                ),
              ],
            ],
          ),
        ],
      );
    }

    Widget buildSlider() {
      return PatentImageSlider(
        images: patent.images,
        autoPlayInterval: widget.imageAutoPlayInterval,
        imageBuilder: widget.imageBuilder,
      );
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
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < kPatentCardCompactBreakpoint) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      buildDetails(),
                      SizedBox(height: spacing.sm),
                      SizedBox(
                        height: 108,
                        child: buildSlider(),
                      ),
                    ],
                  );
                }

                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(
                        flex: 3,
                        child: buildDetails(),
                      ),
                      SizedBox(width: spacing.sm + 4),
                      Expanded(
                        flex: 1,
                        child: Align(
                          alignment: Alignment.center,
                          child: SizedBox(
                            height: 108,
                            width: double.infinity,
                            child: buildSlider(),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: widget.onTap != null,
      container: true,
      label: '${patent.title}, $countryCode ${patent.number}',
      child: cardBody,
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

  static String _localizedStatus(AppLocalizations l10n, PatentStatus status) {
    return switch (status) {
      PatentStatus.active => l10n.statusActive,
      PatentStatus.pending => l10n.statusPending,
      PatentStatus.expired => l10n.statusExpired,
      PatentStatus.revoked => l10n.statusRevoked,
      PatentStatus.unknown => l10n.statusUnknown,
    };
  }
}

class _CountryBadge extends StatelessWidget {
  const _CountryBadge({required this.countryCode});

  final String countryCode;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final flag = countryFlagGlyph(countryCode);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(radii.sm),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (flag != null) ...<Widget>[
            Text(
              flag,
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(width: 4),
          ] else ...<Widget>[
            Icon(
              Icons.public_rounded,
              size: 12,
              color: colors.textMuted,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            countryCode,
            style: textTheme.labelMedium?.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Maps standard ISO/patent office codes to flag glyphs for result badges.
String? countryFlagGlyph(String rawCode) {
  final code = rawCode.trim().toUpperCase();
  return switch (code) {
    'US' => '🇺🇸',
    'RU' => '🇷🇺',
    'EP' => '🇪🇺',
    'WO' => '🌐',
    'CN' => '🇨🇳',
    'JP' => '🇯🇵',
    'KR' => '🇰🇷',
    'DE' => '🇩🇪',
    'FR' => '🇫🇷',
    'GB' => '🇬🇧',
    'CA' => '🇨🇦',
    'AU' => '🇦🇺',
    'IN' => '🇮🇳',
    'EA' => '🌐',
    _ => null,
  };
}
