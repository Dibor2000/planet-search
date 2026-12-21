import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('ArxivPatentProvider', () {
    const sampleFeed = '''<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:opensearch="http://a9.com/-/spec/opensearch/1.1/">
  <opensearch:totalResults>15</opensearch:totalResults>
  <entry>
    <id>http://arxiv.org/abs/2401.12345v1</id>
    <published>2024-01-22T18:00:00Z</published>
    <title>Solid State Electrolyte
      Interface Modeling</title>
    <summary>First-principles study of lithium-ion conductivity.</summary>
    <author><name>Jane Doe</name></author>
    <category term="cond-mat.mtrl-sci"/>
    <link rel="alternate" type="text/html" href="http://arxiv.org/abs/2401.12345v1"/>
    <link title="pdf" rel="related" type="application/pdf" href="http://arxiv.org/pdf/2401.12345v1"/>
  </entry>
</feed>
''';

    test('parses arXiv Atom XML feed and exposes getDetails by arXiv ID', () async {
      Uri? lastUri;
      final client = MockClient((request) async {
        lastUri = request.url;
        return http.Response.bytes(
          utf8.encode(sampleFeed),
          200,
          headers: const <String, String>{
            'content-type': 'application/atom+xml; charset=utf-8',
          },
        );
      });

      final provider = ArxivPatentProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(provider.close);

      final result = await provider.search(
        const SearchQuery(query: 'solid state electrolyte', pageSize: 5),
      );
      expect(
        lastUri?.queryParameters['search_query'],
        equals('all:solid state electrolyte'),
      );
      expect(result.totalCount, equals(15));
      expect(result.hasMore, isTrue);
      expect(result.items, hasLength(1));

      final hit = result.items.single;
      expect(hit.id, equals('arxiv:2401.12345v1'));
      expect(hit.number, equals('2401.12345v1'));
      expect(hit.country, equals('WO'));
      expect(hit.title, equals('Solid State Electrolyte Interface Modeling'));
      expect(
        hit.abstract,
        equals('First-principles study of lithium-ion conductivity.'),
      );
      expect(hit.inventors, equals(const <String>['Jane Doe']));
      expect(hit.ipc, equals(const <String>['cond-mat.mtrl-sci']));
      expect(hit.pdfUrl, equals('http://arxiv.org/pdf/2401.12345v1'));

      // Non-arXiv ID returns null without request.
      expect(await provider.getDetails('US10000000B2'), isNull);

      final detail = await provider.getDetails('2401.12345v1');
      expect(lastUri?.queryParameters['id_list'], equals('2401.12345v1'));
      expect(detail?.number, equals('2401.12345v1'));
    });
  });
}
