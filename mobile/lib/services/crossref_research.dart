import 'dart:convert';
import 'dart:io';
import 'research_source.dart';

/// Consulta bibliográfica pública. Solo se envía la consulta, nunca el historial.
class CrossrefResearch {
  const CrossrefResearch();

  Future<List<ResearchSource>> search(String query) async {
    final term = query.trim();
    if (term.isEmpty) return [];
    final uri = Uri.https('api.crossref.org', '/works', {
      'query.bibliographic': term,
      'rows': '5',
      'select': 'title,author,published,container-title,volume,issue,page,DOI,URL',
    });
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 15));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw HttpException('Crossref respondió HTTP ${response.statusCode}.');
      }
      final body = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 20));
      final data = jsonDecode(body) as Map<String, dynamic>;
      final items = (data['message'] as Map<String, dynamic>)['items'] as List<dynamic>;
      return items.whereType<Map<String, dynamic>>().map(parseWork)
          .where((s) => s.title.isNotEmpty).toList();
    } finally {
      client.close(force: true);
    }
  }

  static ResearchSource parseWork(Map<String, dynamic> work) {
    String first(dynamic value) => value is List && value.isNotEmpty
        ? value.first.toString().trim() : '';
    final authors = <String>[];
    for (final a in (work['author'] as List<dynamic>? ?? const [])) {
      if (a is! Map) continue;
      final family = (a['family'] as String? ?? '').trim();
      final given = (a['given'] as String? ?? '').trim();
      final initials = given.split(RegExp(r'\s+')).where((s) => s.isNotEmpty)
          .map((s) => '${s[0].toUpperCase()}.').join(' ');
      final name = family.isEmpty ? (a['name'] as String? ?? '').trim()
          : initials.isEmpty ? family : '$family, $initials';
      if (name.isNotEmpty) authors.add(name);
    }
    final dates = work['published'];
    final parts = dates is Map ? dates['date-parts'] : null;
    final year = parts is List && parts.isNotEmpty && parts.first is List &&
        (parts.first as List).isNotEmpty ? (parts.first as List).first : null;
    return ResearchSource(
      title: first(work['title']), url: work['URL'] as String? ?? '',
      authors: authors, year: year is int ? year : null,
      doi: work['DOI'] as String?, kind: SourceKind.journalArticle,
      journal: first(work['container-title']), volume: work['volume'] as String?,
      issue: work['issue'] as String?, pages: work['page'] as String?,
    );
  }
}
