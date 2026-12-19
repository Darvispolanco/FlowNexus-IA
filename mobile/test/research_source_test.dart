import 'package:flutter_test/flutter_test.dart';
import 'package:flownexus/services/research_source.dart';

void main() {
  test('formats a web source with APA 7 punctuation', () {
    const source = ResearchSource(
      title: 'Informe de ejemplo',
      url: 'https://example.org/informe',
      authors: ['Pérez, A.'],
      year: 2024,
      publisher: 'Instituto',
    );
    expect(source.apa7(), 'Pérez, A. (2024). Informe de ejemplo. Instituto. https://example.org/informe');
    expect(ResearchSource.fromJson(source.toJson()).apa7(), source.apa7());
  });

  test('marks missing date and prefers DOI', () {
    const source = ResearchSource(title: 'Ejemplo', url: 'https://example.org', doi: '10.1234/example');
    expect(source.apa7(), 'Ejemplo. (s. f.). https://doi.org/10.1234/example');
  });

  test('preserves journal metadata and reports missing fields', () {
    const source = ResearchSource(
      title: 'Estudio', url: '', authors: ['López, M.'], year: 2025,
      kind: SourceKind.journalArticle, journal: 'Revista', volume: '12',
      issue: '2', pages: '10–20', doi: '10.1234/test',
    );
    expect(source.missingFields, isEmpty);
    expect(source.apa7(), 'López, M. (2025). Estudio. Revista, 12(2), 10–20. https://doi.org/10.1234/test');
    expect(ResearchSource.fromJson(source.toJson()).pages, '10–20');
    const incomplete = ResearchSource(title: 'Sin datos', url: '', kind: SourceKind.journalArticle);
    expect(incomplete.missingFields, containsAll(['autor', 'año', 'revista', 'volumen', 'número', 'páginas', 'DOI o URL']));
  });

  test('formats multiple authors and truncates APA 7 lists above twenty', () {
    const two = ResearchSource(title: 'Título', url: 'https://example.org', authors: ['Uno, A.', 'Dos, B.'], year: 2023);
    expect(two.apa7(), 'Uno, A., & Dos, B. (2023). Título. https://example.org');
    final many = ResearchSource(
      title: 'Título', url: 'https://example.org', year: 2023,
      authors: List.generate(21, (i) => 'Autor${i + 1}, A.'),
    );
    expect(many.apa7(), startsWith('Autor1, A., Autor2, A.'));
    expect(many.apa7(), contains('… Autor21, A.'));
  });
}
