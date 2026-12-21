import 'package:material_ui/material_ui.dart';

import '../../../design_system/design_system.dart';

/// Renders [text] with case-insensitive accent highlighting for any matched [terms].
class HighlightedText extends StatelessWidget {
  const HighlightedText({
    required this.text,
    this.terms = const <String>[],
    this.style,
    this.highlightStyle,
    this.maxLines,
    this.overflow,
    super.key,
  });

  final String text;
  final List<String> terms;
  final TextStyle? style;
  final TextStyle? highlightStyle;
  final int? maxLines;
  final TextOverflow? overflow;

  /// Builds [TextSpan] segments splitting [text] around case-insensitive matches
  /// of [terms]. Exposed for deterministic unit verification.
  static List<TextSpan> buildSpans({
    required String text,
    required List<String> terms,
    required TextStyle baseStyle,
    required TextStyle matchStyle,
  }) {
    if (text.isEmpty || terms.isEmpty) {
      return <TextSpan>[TextSpan(text: text, style: baseStyle)];
    }

    final seenLower = <String>{};
    final cleanTerms = <String>[];
    for (final term in terms) {
      final trimmed = term.trim();
      if (trimmed.isEmpty) continue;
      if (seenLower.add(trimmed.toLowerCase())) {
        cleanTerms.add(trimmed);
      }
    }

    if (cleanTerms.isEmpty) {
      return <TextSpan>[TextSpan(text: text, style: baseStyle)];
    }

    cleanTerms.sort((a, b) => b.length.compareTo(a.length));
    final pattern = RegExp(
      cleanTerms.map(RegExp.escape).join('|'),
      caseSensitive: false,
    );

    final spans = <TextSpan>[];
    var cursor = 0;

    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: text.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: matchStyle,
        ),
      );
      cursor = match.end;
    }

    if (cursor < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(cursor),
          style: baseStyle,
        ),
      );
    }

    if (spans.isEmpty) {
      return <TextSpan>[TextSpan(text: text, style: baseStyle)];
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final defaultStyle = DefaultTextStyle.of(context).style;
    final effectiveStyle = style ?? defaultStyle;
    final effectiveHighlightStyle = effectiveStyle.merge(
      highlightStyle ??
          TextStyle(
            backgroundColor: colors.accentSubtle,
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
    );

    final spans = buildSpans(
      text: text,
      terms: terms,
      baseStyle: effectiveStyle,
      matchStyle: effectiveHighlightStyle,
    );

    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
