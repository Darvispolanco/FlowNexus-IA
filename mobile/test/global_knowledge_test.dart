import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flownexus/services/global_knowledge.dart';

void main() {
  test('does not call network when API is not configured', () async {
    var requested = false;
    final service = GlobalKnowledgeService(
      baseUrl: '',
      client: MockClient((_) async {
        requested = true;
        return http.Response('[]', 200);
      }),
    );

    expect(await service.search('fotosíntesis'), isEmpty);
    expect(requested, isFalse);
    service.close();
  });

  test('parses only published knowledge records returned by API', () async {
    final service = GlobalKnowledgeService(
      baseUrl: 'https://knowledge.example',
      client: MockClient((request) async {
        expect(request.url.path, '/knowledge');
        expect(request.url.queryParameters['q'], 'fotosíntesis');
        return http.Response(
          jsonEncode([
            {
              'id': 3,
              'claim': 'La fotosíntesis convierte energía lumínica.',
              'summary': 'Proceso biológico.',
              'category': 'biology',
              'language': 'es',
              'source_urls': ['https://example.org/source'],
              'created_at': '2026-01-01T00:00:00Z',
            }
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final results = await service.search('fotosíntesis');
    expect(results, hasLength(1));
    expect(results.single.category, 'biology');
    expect(results.single.sourceUrls, ['https://example.org/source']);
    service.close();
  });
}
