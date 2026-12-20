import 'dart:convert';

import 'package:http/http.dart' as http;

class InspectedResearchSource {
  const InspectedResearchSource({
    required this.title,
    required this.url,
    required this.domain,
    required this.content,
    required this.sourceScore,
    required this.queryRelevance,
    this.author,
    this.published,
  });

  final String title;
  final String url;
  final String domain;
  final String content;
  final double sourceScore;
  final double queryRelevance;
  final String? author;
  final String? published;

  String get promptEvidence =>
      'FUENTE: $title ($domain)\nURL: $url\n'
      'Autor: ${author ?? "no identificado"}; fecha: ${published ?? "no identificada"}\n'
      'Puntuación heurística: $sourceScore; relación con la consulta: $queryRelevance\n'
      'CONTENIDO EXTRAÍDO:\n$content';
}

class ResearchInspection {
  const ResearchInspection({required this.sources, required this.metrics, required this.failures});
  final List<InspectedResearchSource> sources;
  final Map<String, dynamic> metrics;
  final List<String> failures;

  String get promptContext => [
    'LECTURA DE PÁGINAS COMPLETAS Y CONTRASTE AUTOMÁTICO:',
    'Métricas orientativas: dominios independientes=${metrics["independent_domains"]}; '
        'coincidencia=${metrics["agreement"]}; puntuación media de fuentes=${metrics["source_score"]}.',
    ...sources.map((source) => source.promptEvidence),
    if (failures.isNotEmpty) 'Páginas no disponibles: ${failures.join("; ")}',
    'Las puntuaciones son heurísticas, no una garantía de veracidad. Contrasta los argumentos y señala contradicciones.',
  ].join('\n\n');
}

class ResearchPageService {
  ResearchPageService({String? baseUrl, http.Client? client})
      : baseUrl = (baseUrl ?? const String.fromEnvironment('FLOWNEXUS_RESEARCH_API')).trim(),
        _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  bool get isConfigured => baseUrl.startsWith('https://');

  Future<ResearchInspection?> inspect(String query, List<String> urls) async {
    if (!isConfigured || urls.length < 2) return null;
    final unique = <String>[];
    for (final value in urls) {
      final uri = Uri.tryParse(value);
      if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty && !unique.contains(value)) {
        unique.add(value);
      }
      if (unique.length == 3) break;
    }
    if (unique.length < 2) return null;

    final base = Uri.parse(baseUrl);
    final path = base.path.replaceFirst(RegExp(r'/+$'), '');
    final uri = base.replace(path: '$path/research/inspect');
    final response = await _client.post(
      uri,
      headers: const {'Accept': 'application/json', 'Content-Type': 'application/json'},
      body: jsonEncode({'query': query, 'source_urls': unique}),
    ).timeout(const Duration(seconds: 75));
    if (response.statusCode != 200) {
      throw Exception('La lectura de fuentes respondió HTTP ${response.statusCode}.');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respuesta de lectura de fuentes no válida.');
    }
    final rawSources = decoded['sources'];
    final rawMetrics = decoded['metrics'];
    final rawFailures = decoded['failures'];
    final sources = rawSources is List ? rawSources.whereType<Map<String, dynamic>>().map((item) {
      return InspectedResearchSource(
        title: item['title'] as String? ?? '',
        url: item['url'] as String? ?? '',
        domain: item['domain'] as String? ?? '',
        content: item['content'] as String? ?? '',
        sourceScore: (item['source_score'] as num?)?.toDouble() ?? 0,
        queryRelevance: (item['query_relevance'] as num?)?.toDouble() ?? 0,
        author: item['author'] as String?,
        published: item['published'] as String?,
      );
    }).toList(growable: false) : const <InspectedResearchSource>[];
    return ResearchInspection(
      sources: sources,
      metrics: rawMetrics is Map<String, dynamic> ? rawMetrics : const {},
      failures: rawFailures is List
          ? rawFailures.whereType<Map<String, dynamic>>().map((e) => '${e['url']}: ${e['reason']}').toList()
          : const [],
    );
  }

  void close() => _client.close();
}
