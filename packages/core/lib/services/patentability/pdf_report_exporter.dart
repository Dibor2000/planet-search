import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/models/patent.dart';
import 'patentability_analyzer.dart';

/// Pure-Dart PDF report exporter for [PatentabilityReport]s using built-in
/// Type1 PDF fonts and ASCII-safe formatting (no external font files required).
class PatentabilityPdfExporter {
  const PatentabilityPdfExporter._();

  /// Builds a valid multi-section PDF document for [report] and returns raw PDF bytes.
  static Future<Uint8List> buildPdf(PatentabilityReport report) async {
    final doc = pw.Document(
      title: toAsciiSafe('Patentability Report - ${report.ideaTitle}'),
      author: 'Patent Search Desktop',
    );

    final fontRegular = pw.Font.helvetica();
    final fontBold = pw.Font.helveticaBold();

    final baseStyle = pw.TextStyle(
      font: fontRegular,
      fontSize: 10,
      color: PdfColors.grey900,
    );
    final boldStyle = pw.TextStyle(
      font: fontBold,
      fontSize: 10,
      color: PdfColors.grey900,
    );
    final headingStyle = pw.TextStyle(
      font: fontBold,
      fontSize: 13,
      color: PdfColors.blueGrey900,
    );
    final mutedStyle = pw.TextStyle(
      font: fontRegular,
      fontSize: 9,
      color: PdfColors.grey700,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: mutedStyle,
          ),
        ),
        build: (context) => <pw.Widget>[
          _buildHeader(report, fontBold, fontRegular),
          pw.SizedBox(height: 16),
          _buildRiskSummaryBox(report, fontBold, fontRegular),
          pw.SizedBox(height: 16),
          pw.Text('1. Invention Concept', style: headingStyle),
          pw.SizedBox(height: 6),
          pw.Text(
            toAsciiSafe(report.ideaTitle),
            style: boldStyle,
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            toAsciiSafe(report.ideaDescription),
            style: baseStyle,
          ),
          pw.SizedBox(height: 16),
          pw.Text('2. Feature Comparison Matrix', style: headingStyle),
          pw.SizedBox(height: 8),
          _buildFeatureTable(report.featureComparison, boldStyle, baseStyle),
          pw.SizedBox(height: 16),
          pw.Text('3. Cited Prior-Art Patents', style: headingStyle),
          pw.SizedBox(height: 8),
          ..._buildPriorArtList(
            report.priorArtPatents,
            boldStyle,
            baseStyle,
            mutedStyle,
          ),
          pw.SizedBox(height: 16),
          pw.Text('4. Recommendations', style: headingStyle),
          pw.SizedBox(height: 6),
          ...report.recommendations.map(
            (rec) => pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  pw.Text('* ', style: boldStyle),
                  pw.Expanded(
                    child: pw.Text(toAsciiSafe(rec), style: baseStyle),
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 18),
          _buildDisclaimerBox(report.disclaimer, fontBold, fontRegular),
        ],
      ),
    );

    return doc.save();
  }

  /// Transliterates Cyrillic and normalizes non-ASCII punctuation so built-in
  /// Type1 PDF fonts render reliably with zero external font files.
  static String toAsciiSafe(String input) {
    if (input.isEmpty) return '';
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      final mapped = _cyrillicMap[ch] ?? _punctuationMap[ch];
      if (mapped != null) {
        buffer.write(mapped);
      } else if (rune >= 0x20 && rune <= 0x7E) {
        buffer.write(ch);
      } else if (rune == 0x0A || rune == 0x0D || rune == 0x09) {
        buffer.write(' ');
      } else {
        buffer.write('?');
      }
    }
    return buffer.toString().replaceAll(RegExp(r'[ \t]+'), ' ').trim();
  }

  static pw.Widget _buildHeader(
    PatentabilityReport report,
    pw.Font fontBold,
    pw.Font fontRegular,
  ) {
    final isoDate = report.generatedAt.toUtc().toIso8601String().split('T').first;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Text(
          'PRELIMINARY PATENTABILITY ASSESSMENT REPORT',
          style: pw.TextStyle(
            font: fontBold,
            fontSize: 16,
            color: PdfColors.blueGrey900,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Generated: $isoDate (UTC) | Reviewed Patents: ${report.priorArtPatents.length}',
          style: pw.TextStyle(
            font: fontRegular,
            fontSize: 9,
            color: PdfColors.grey700,
          ),
        ),
        pw.Divider(color: PdfColors.blueGrey300, thickness: 1),
      ],
    );
  }

  static pw.Widget _buildRiskSummaryBox(
    PatentabilityReport report,
    pw.Font fontBold,
    pw.Font fontRegular,
  ) {
    final PdfColor accentColor;
    final PdfColor bgColor;
    switch (report.riskLevel) {
      case PatentabilityRisk.high:
        accentColor = PdfColors.red800;
        bgColor = PdfColors.red50;
        break;
      case PatentabilityRisk.medium:
        accentColor = PdfColors.orange800;
        bgColor = PdfColors.orange50;
        break;
      case PatentabilityRisk.low:
        accentColor = PdfColors.green800;
        bgColor = PdfColors.green50;
        break;
    }

    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: bgColor,
        border: pw.Border.all(color: accentColor, width: 1),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Text(
                'PRIOR-ART COLLISION RISK: ${report.riskLevel.name.toUpperCase()}',
                style: pw.TextStyle(
                  font: fontBold,
                  fontSize: 12,
                  color: accentColor,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Covered Features: ${report.coveredFeatureCount}/${report.featureComparison.length} | '
                'Novel Features: ${report.novelFeatureCount}',
                style: pw.TextStyle(
                  font: fontRegular,
                  fontSize: 10,
                  color: PdfColors.grey900,
                ),
              ),
            ],
          ),
          pw.Text(
            '${report.overlapScore.toStringAsFixed(1)}% Overlap',
            style: pw.TextStyle(
              font: fontBold,
              fontSize: 13,
              color: accentColor,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFeatureTable(
    List<FeatureComparisonRow> rows,
    pw.TextStyle boldStyle,
    pw.TextStyle baseStyle,
  ) {
    if (rows.isEmpty) {
      return pw.Text('No technical features extracted.', style: baseStyle);
    }

    return pw.TableHelper.fromTextArray(
      headerStyle: boldStyle,
      cellStyle: baseStyle,
      headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey50),
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      columnWidths: <int, pw.TableColumnWidth>{
        0: const pw.FlexColumnWidth(3.2),
        1: const pw.FlexColumnWidth(1.2),
        2: const pw.FlexColumnWidth(1.0),
        3: const pw.FlexColumnWidth(2.2),
      },
      headers: const <String>[
        'Feature',
        'Status',
        'Confidence',
        'Matching Prior Art',
      ],
      data: rows
          .map(
            (row) => <String>[
              toAsciiSafe(row.feature),
              row.isCoveredByPriorArt ? 'Covered' : 'Novel',
              '${(row.matchConfidence * 100).round()}%',
              row.matchingPatentNumbers.isEmpty
                  ? '-'
                  : toAsciiSafe(row.matchingPatentNumbers.join(', ')),
            ],
          )
          .toList(growable: false),
    );
  }

  static List<pw.Widget> _buildPriorArtList(
    List<Patent> patents,
    pw.TextStyle boldStyle,
    pw.TextStyle baseStyle,
    pw.TextStyle mutedStyle,
  ) {
    if (patents.isEmpty) {
      return <pw.Widget>[
        pw.Text('No prior-art patents were provided for comparison.', style: baseStyle),
      ];
    }

    return patents.map((patent) {
      final scoreStr = patent.score != null
          ? ' | Score: ${patent.score!.toStringAsFixed(1)}'
          : '';
      final ipcStr =
          patent.ipc.isNotEmpty ? ' | IPC: ${patent.ipc.take(3).join(', ')}' : '';
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Text(
              toAsciiSafe('${patent.number} - ${patent.title}'),
              style: boldStyle,
            ),
            pw.Text(
              toAsciiSafe(
                'Source: ${patent.source} | Country: ${patent.country}$scoreStr$ipcStr',
              ),
              style: mutedStyle,
            ),
            if (patent.abstract != null && patent.abstract!.trim().isNotEmpty)
              pw.Text(
                toAsciiSafe(_truncate(patent.abstract!, 220)),
                style: baseStyle,
              ),
          ],
        ),
      );
    }).toList(growable: false);
  }

  static pw.Widget _buildDisclaimerBox(
    String disclaimer,
    pw.Font fontBold,
    pw.Font fontRegular,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        border: pw.Border.all(color: PdfColors.grey500, width: 0.75),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(
            'LEGAL NOTICE',
            style: pw.TextStyle(
              font: fontBold,
              fontSize: 9,
              color: PdfColors.grey800,
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            toAsciiSafe(disclaimer),
            style: pw.TextStyle(
              font: fontRegular,
              fontSize: 8.5,
              color: PdfColors.grey800,
            ),
          ),
        ],
      ),
    );
  }

  static String _truncate(String input, int maxLength) {
    final trimmed = input.trim();
    if (trimmed.length <= maxLength) return trimmed;
    return '${trimmed.substring(0, maxLength - 3)}...';
  }

  static const Map<String, String> _cyrillicMap = <String, String>{
    'А': 'A',
    'Б': 'B',
    'В': 'V',
    'Г': 'G',
    'Д': 'D',
    'Е': 'E',
    'Ё': 'Yo',
    'Ж': 'Zh',
    'З': 'Z',
    'И': 'I',
    'Й': 'Y',
    'К': 'K',
    'Л': 'L',
    'М': 'M',
    'Н': 'N',
    'О': 'O',
    'П': 'P',
    'Р': 'R',
    'С': 'S',
    'Т': 'T',
    'У': 'U',
    'Ф': 'F',
    'Х': 'Kh',
    'Ц': 'Ts',
    'Ч': 'Ch',
    'Ш': 'Sh',
    'Щ': 'Shch',
    'Ъ': '',
    'Ы': 'Y',
    'Ь': '',
    'Э': 'E',
    'Ю': 'Yu',
    'Я': 'Ya',
    'а': 'a',
    'б': 'b',
    'в': 'v',
    'г': 'g',
    'д': 'd',
    'е': 'e',
    'ё': 'yo',
    'ж': 'zh',
    'з': 'z',
    'и': 'i',
    'й': 'y',
    'к': 'k',
    'л': 'l',
    'м': 'm',
    'н': 'n',
    'о': 'o',
    'п': 'p',
    'р': 'r',
    'с': 's',
    'т': 't',
    'у': 'u',
    'ф': 'f',
    'х': 'kh',
    'ц': 'ts',
    'ч': 'ch',
    'ш': 'sh',
    'щ': 'shch',
    'ъ': '',
    'ы': 'y',
    'ь': '',
    'э': 'e',
    'ю': 'yu',
    'я': 'ya',
  };

  static const Map<String, String> _punctuationMap = <String, String>{
    '—': '-',
    '–': '-',
    '−': '-',
    '«': '"',
    '»': '"',
    '“': '"',
    '”': '"',
    '„': '"',
    '‘': "'",
    '’': "'",
    '•': '*',
    '…': '...',
    '№': 'No.',
    '©': '(c)',
    '®': '(R)',
    '™': '(TM)',
    '°': ' deg',
    '\u00A0': ' ',
  };
}
