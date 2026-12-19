import 'dart:convert';
import 'dart:io';

class SearchResult {
  const SearchResult({required this.title, required this.snippet, required this.url});
  final String title;
  final String snippet;
  final String url;

  String get promptCitation => '[$title] $url\n$snippet';
}

/// Buscador web público DuckDuckGo HTML. Envía solo la consulta actual.
class WebSearch {
  const WebSearch();

  Future<List<SearchResult>> search(String query, {int limit = 5}) async {
    final term = query.trim();
    if (term.isEmpty) return const [];
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..userAgent = 'Mozilla/5.0 (compatible; FlowNexusAI/0.2; research)';
    try {
      final uri = Uri.https('html.duckduckgo.com', '/html/', {'q': term});
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 15));
      request.headers.set(HttpHeaders.acceptHeader, 'text/html,application/xhtml+xml');
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('El buscador web respondió HTTP ${response.statusCode}.', uri: uri);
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

  String? _resolveUrl(String raw) {
    final value = raw.replaceAll('&amp;', '&');
    final parsed = Uri.tryParse(value.startsWith('//') ? 'https:$value' : value);
    if (parsed == null) return null;
    final target = parsed.queryParameters['uddg'];
    final uri = Uri.tryParse(target ?? parsed.toString());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return null;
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
    text = text.replaceAll(RegExp(r'&#(\\d+);'), '');
    return text.replaceAll(RegExp(r'\\s+'), ' ').trim();
  }
}
