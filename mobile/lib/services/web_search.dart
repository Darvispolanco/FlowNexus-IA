import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class SearchResult {
  const SearchResult({required this.title, required this.snippet, required this.url});
  final String title;
  final String snippet;
  final String url;

  String get promptCitation => '[$title] $url\n$snippet';
}

/// Search public web through the FlowNexus API when configured, or directly
/// through DuckDuckGo otherwise. Only the current query is transmitted.
class WebSearch {
  const WebSearch({String? baseUrl})
      : baseUrl = baseUrl ?? const String.fromEnvironment('FLOWNEXUS_RESEARCH_API');

  final String baseUrl;

  bool get _hasBackend =>
      baseUrl.startsWith('https://') ||
      baseUrl.startsWith('http://10.') ||
      baseUrl.startsWith('http://192.168.') ||
      baseUrl.startsWith('http://127.0.0.1') ||
      baseUrl.startsWith('http://localhost');

  Future<List<SearchResult>> search(String query, {int limit = 5}) async {
    final term = query.trim();
    if (term.isEmpty) return const [];
    if (_hasBackend) {
      final base = Uri.parse(baseUrl);
      final path = base.path.replaceFirst(RegExp(r'/+$'), '');
      final uri = base.replace(
        path: path + '/research/search',
        queryParameters: {'q': term, 'limit': limit.clamp(1, 8).toString()},
      );
      final response = await http.get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw HttpException('La API de investigación respondió HTTP ' + response.statusCode.toString() + '.', uri: uri);
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) {
        throw const FormatException('Respuesta inválida de la API de investigación.');
      }
      return decoded.whereType<Map<String, dynamic>>().map((item) => SearchResult(
        title: item['title'] as String? ?? '',
        snippet: item['snippet'] as String? ?? '',
        url: item['url'] as String? ?? '',
      )).where((item) => item.title.isNotEmpty && _isWebUrl(item.url)).toList(growable: false);
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..userAgent = 'Mozilla/5.0 (compatible; FlowNexusAI/0.2; research)';
    try {
      final uri = Uri.https('html.duckduckgo.com', '/html/', {'q': term});
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 15));
      request.headers.set(HttpHeaders.acceptHeader, 'text/html,application/xhtml+xml');
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('El buscador web respondió HTTP ' + response.statusCode.toString() + '.', uri: uri);
      }
      final html = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 20));
      final anchors = RegExp(
        r'<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>(.*?)</a>',
        caseSensitive: false,
        dotAll: true,
      ).allMatches(html);
      final snippets = RegExp(
        r'<(?:a|div)[^>]*class="result__snippet"[^>]*>(.*?)</(?:a|div)>',
        caseSensitive: false,
        dotAll: true,
      ).allMatches(html).map((m) => _clean(m.group(1) ?? '')).toList();
      final results = <SearchResult>[];
      for (final match in anchors) {
        final title = _clean(match.group(2) ?? '');
        final url = _resolveUrl(match.group(1) ?? '');
        if (title.isEmpty || url == null) continue;
        if (results.any((r) => r.url == url)) continue;
        final snippet = results.length < snippets.length ? snippets[results.length] : '';
        results.add(SearchResult(title: title, snippet: snippet, url: url));
        if (results.length >= limit.clamp(1, 8)) break;
      }
      return results;
    } finally {
      client.close(force: true);
    }
  }

  bool _isWebUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty;
  }

  String? _resolveUrl(String raw) {
    final value = raw.replaceAll('&amp;', '&');
    final parsed = Uri.tryParse(value.startsWith('//') ? 'https:$value' : value);
    if (parsed == null) return null;
    final target = parsed.queryParameters['uddg'];
    final uri = Uri.tryParse(target ?? parsed.toString());
    if (uri == null || !_isWebUrl(uri.toString())) return null;
    if (uri.host.endsWith('duckduckgo.com')) return null;
    return uri.toString();
  }

  String _clean(String value) {
    var text = value.replaceAll(RegExp(r'<[^>]*>'), ' ');
    const entities = {
      '&amp;': '&', '&quot;': '"', '&#39;': "'", '&apos;': "'",
      '&lt;': '<', '&gt;': '>', '&nbsp;': ' ',
    };
    entities.forEach((key, replacement) => text = text.replaceAll(key, replacement));
    text = text.replaceAll(RegExp(r'&#(\d+);'), '');
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
