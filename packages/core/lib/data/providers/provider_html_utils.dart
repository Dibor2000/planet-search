/// Shared lightweight HTML/XML text extraction and metadata parsing utilities
/// for pure-Dart patent and literature providers.
library;

/// Extracts clean plain text from an HTML/JATS snippet or element body.
String? stripHtmlTags(String? raw, {bool preserveNewlines = false}) {
  if (raw == null) return null;
  var text = raw.trim();
  if (text.isEmpty) return null;

  text = text
      .replaceAll(
        RegExp(
          r'<(script|style|noscript)\b[^>]*>.*?</\1>',
          caseSensitive: false,
          dotAll: true,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), ' ');

  if (preserveNewlines) {
    text = text
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</(?:p|div|li|tr|h[1-6]|section)>', caseSensitive: false),
          '\n',
        );
  }

  text = text.replaceAll(RegExp(r'<[^>]*>', dotAll: true), ' ');
  text = decodeHtmlEntities(text);

  if (preserveNewlines) {
    final lines = text
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t\r]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    final joined = lines.join('\n').trim();
    return joined.isEmpty ? null : joined;
  }

  final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return normalized.isEmpty ? null : normalized;
}

/// Decodes common named and numeric HTML/XML entities.
String decodeHtmlEntities(String input) {
  var result = input
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&#160;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&hellip;', '...')
      .replaceAll('&mdash;', '—')
      .replaceAll('&ndash;', '–');

  result = result.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
    final code = int.tryParse(m.group(1) ?? '', radix: 16);
    if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
    return String.fromCharCode(code);
  });

  result = result.replaceAllMapped(RegExp(r'&#([0-9]+);'), (m) {
    final code = int.tryParse(m.group(1) ?? '');
    if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
    return String.fromCharCode(code);
  });

  return result;
}

/// Parses HTML tag attributes into a lowercase key-value map.
Map<String, String> parseHtmlAttributes(String attrsRaw) {
  final attrs = <String, String>{};
  final attrPattern = RegExp(
    r'''([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*(?:=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?''',
    dotAll: true,
  );
  for (final match in attrPattern.allMatches(attrsRaw)) {
    final name = match.group(1)?.toLowerCase();
    if (name == null || name.isEmpty) continue;
    final rawVal = match.group(2) ?? match.group(3) ?? match.group(4) ?? '';
    attrs[name] = decodeHtmlEntities(rawVal).trim();
  }
  return attrs;
}

/// Extracts all `<meta ...>` tag attribute maps from [html].
List<Map<String, String>> extractMetaTags(String html) {
  final metaPattern = RegExp(r'<meta\b([^>]*)>', caseSensitive: false, dotAll: true);
  final metas = <Map<String, String>>[];
  for (final match in metaPattern.allMatches(html)) {
    final attrsRaw = match.group(1);
    if (attrsRaw == null || attrsRaw.trim().isEmpty) continue;
    final attrs = parseHtmlAttributes(attrsRaw);
    if (attrs.isNotEmpty) {
      metas.add(attrs);
    }
  }
  return metas;
}

/// Extracts the inner HTML of the first balanced `<tagName ...>` whose opening
/// tag matches [openTagPattern], properly handling nested `<tagName>` tags.
String? extractBalancedTagInnerHtml(
  String html, {
  required String tagName,
  required RegExp openTagPattern,
}) {
  final openMatch = openTagPattern.firstMatch(html);
  if (openMatch == null) return null;

  final contentStart = openMatch.end;
  final tokenPattern = RegExp(
    '</?$tagName\\b[^>]*>',
    caseSensitive: false,
    dotAll: true,
  );
  var depth = 1;
  for (final match in tokenPattern.allMatches(html, contentStart)) {
    final token = match.group(0) ?? '';
    if (token.startsWith('</') || token.startsWith('</$tagName'.toUpperCase())) {
      depth--;
      if (depth == 0) {
        return html.substring(contentStart, match.start);
      }
    } else if (!token.endsWith('/>')) {
      depth++;
    }
  }
  return null;
}

/// Looks up `<meta>` `content` values matching [name] and optional [scheme].
List<String> findMetaContents(
  List<Map<String, String>> metas, {
  required String name,
  String? scheme,
}) {
  final targetName = name.toLowerCase();
  final targetScheme = scheme?.toLowerCase();
  final values = <String>[];
  for (final meta in metas) {
    final metaName = meta['name']?.toLowerCase() ?? '';
    if (metaName != targetName) continue;
    if (targetScheme != null &&
        (meta['scheme']?.toLowerCase() ?? '') != targetScheme) {
      continue;
    }
    final content = meta['content']?.trim();
    if (content != null && content.isNotEmpty) {
      values.add(content);
    }
  }
  return values;
}
