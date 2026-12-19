import 'dart:convert';

import 'package:http/http.dart' as http;

class GlobalKnowledgeEntry {
  const GlobalKnowledgeEntry({
    required this.claim,
    required this.summary,
    required this.category,
    required this.language,
    required this.sourceUrls,
  });

  final String claim;
  final String summary;
  final String category;
  final String language;
  final List<String> sourceUrls;

  String get promptCitation =>
      'Afirmación: $claim\nResumen: $summary\nCategoría: $category\n'
      'Fuentes: ${sourceUrls.join(', ')}';
}

class GlobalKnowledgeService {
  GlobalKnowledgeService({
    String? baseUrl,
    http.Client? client,
  })  : baseUrl = (baseUrl ?? const String.fromEnvironment(
          'FLOWNEXUS_KNOWLEDGE_API',
        )).trim(),
        _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  bool get isConfigured => baseUrl.startsWith('https://') ||
      baseUrl.startsWith('http://10.') ||
      baseUrl.startsWith('http://192.168.') ||
      baseUrl.startsWith('http://127.0.0.1') ||
      baseUrl.startsWith('http://localhost');

  Future<List<GlobalKnowledgeEntry>> search(
    String query, {
    String language = 'es',
    int limit = 5,
  }) async {
    if (!isConfigured || query.trim().length < 2) return const [];

    final base = Uri.parse(baseUrl);
    final uri = base.replace(
      path: '${base.path.replaceFirst(RegExp(r'/+$'), '')}/knowledge',
      queryParameters: {
        'q': query.trim(),
        'language': language,
        'limit': limit.toString(),
      },
    );

    final response = await _client
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      throw Exception('Servidor de conocimiento: HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) {
      throw const FormatException('Respuesta inválida del servidor de conocimiento.');
    }

    return decoded.whereType<Map<String, dynamic>>().map((item) {
      final sources = item['source_urls'];
      return GlobalKnowledgeEntry(
        claim: item['claim'] as String? ?? '',
        summary: item['summary'] as String? ?? '',
        category: item['category'] as String? ?? 'general',
        language: item['language'] as String? ?? 'es',
        sourceUrls: sources is List
            ? sources.whereType<String>().toList(growable: false)
            : const [],
      );
    }).toList(growable: false);
  }

  void close() => _client.close();
}
