import 'package:flutter_test/flutter_test.dart';
import 'package:flownexus/services/crossref_research.dart';
import 'package:flownexus/services/research_source.dart';

void main() {
  test('extracts journal metadata without inventing fields', () {
    final source = CrossrefResearch.parseWork({
      'title': ['Artículo'], 'container-title': ['Revista'],
      'author': [{'family': 'Pérez', 'given': 'Ana María'}],
      'published': {'date-parts': [[2024, 3]]},
      'volume': '12', 'issue': '2', 'page': '10-20',
      'DOI': '10.1234/example', 'URL': 'https://doi.org/10.1234/example',
    });
    expect(source.authors, ['Pérez, A. M.']);
    expect(source.year, 2024);
    expect(source.kind, SourceKind.journalArticle);
    expect(source.missingFields, isEmpty);
  });
  test('missing metadata remains missing', () {
    final source = CrossrefResearch.parseWork({'title': ['Sin datos']});
    expect(source.missingFields, containsAll(['autor', 'año', 'revista']));
  });
}
