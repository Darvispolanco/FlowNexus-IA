import 'dart:convert';
import 'dart:io';

class WebResearchSource {
  const WebResearchSource({
    required this.title,
    required this.extract,
    required this.url,
  });

  final String title;
  final String extract;
  final String url;

  String get promptCitation => '[$title] $url\n$extract';
}

/// Consulta la API pública de MediaWiki. No envía historial ni datos privados.
class WikipediaResearch {
  const WikipediaResearch({this.language = 'es'});

  final String language;

  Future<List<WebResearchSource>> search(String query, {int limit = 4}) async {
    final term = query.trim();
    if (term.isEmpty) return const [];
    if (!RegExp(r'^[a-z]{2,3}$').hasMatch(language)) {
      throw ArgumentError.value(language, 'language', 'Código de idioma no válido.');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'FlowNexusAI/0.2 (public research client)';
    try {
      final searchUri = Uri.https('$language.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'list': 'search',
        'srsearch': term,
        'srlimit': limit.clamp(1, 5).toString(),
        'format': 'json',
        'utf8': '1',
      });
      final searchData = await _getJson(client, searchUri);
      final queryData = searchData['query'];
      if (queryData is! Map) return const [];
      final pages = queryData['search'];
      if (pages is! List || pages.isEmpty) return const [];

      final pageIds = pages.whereType<Map>()
          .map((p) => p['pageid'])
          .whereType<int>()
          .toList();
      if (pageIds.isEmpty) return const [];

      final extractUri = Uri.https('$language.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'prop': 'extracts',
        'explaintext': '1',
        'exintro': '1',
        'pageids': pageIds.join('|'),
        'format': 'json',
      });
      final extractData = await _getJson(client, extractUri);
      final extractQuery = extractData['query'];
      final rawPages = extractQuery is Map ? extractQuery['pages'] : null;
      if (rawPages is! Map) return const [];

      final byId = <int, Map>{};
      for (final value in rawPages.values) {
        if (value is Map && value['pageid'] is int) {
          byId[value['pageid'] as int] = value;
        }
      }

      final results = <WebResearchSource>[];
      for (final raw in pages) {
        if (raw is! Map || raw['pageid'] is! int) continue;
        final page = byId[raw['pageid'] as int];
        if (page == null) continue;
        final title = (page['title'] as String? ?? raw['title'] as String? ?? '').trim();
        final extract = (page['extract'] as String? ?? '').trim();
        if (title.isEmpty || extract.isEmpty) continue;
        final url = Uri.https('$language.wikipedia.org', '/wiki/${title.replaceAll(' ', '_')}').toString();
        results.add(WebResearchSource(
          title: title,
          extract: extract.length > 1800 ? '${extract.substring(0, 1800)}…' : extract,
          url: url,
        ));
      }
      return results;
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _getJson(HttpClient client, Uri uri) async {
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 12));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Wikipedia respondió HTTP ${response.statusCode}.', uri: uri);
    }
    final body = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 15));
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respuesta de Wikipedia no válida.');
    }
    return decoded;
  }
}
