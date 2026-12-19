import 'package:flutter_test/flutter_test.dart';
import 'package:flownexus/services/research_source.dart';

void main() {
  test('formats a web source without inventing missing metadata', () {
    const source = ResearchSource(
      title: 'Informe de ejemplo',
      url: 'https://example.org/informe',
      authors: ['Pérez, A.'],
      year: 2024,
      publisher: 'Instituto',
    );
    expect(source.apa7(), 'Pérez, A. (2024) Informe de ejemplo. Instituto. https://example.org/informe');
    expect(ResearchSource.fromJson(source.toJson()).apa7(), source.apa7());
  });

  test('marks missing date and prefers DOI', () {
    const source = ResearchSource(title: 'Ejemplo', url: 'https://example.org', doi: '10.1234/example');
    expect(source.apa7(), '(s. f.) Ejemplo. https://doi.org/10.1234/example');
  });
}
