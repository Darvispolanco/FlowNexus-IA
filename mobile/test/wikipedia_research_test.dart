import 'package:flutter_test/flutter_test.dart';
import 'package:flownexus/services/wikipedia_research.dart';

void main() {
  test('empty queries do not perform a network request', () async {
    expect(await const WikipediaResearch().search('   '), isEmpty);
  });

  test('rejects malformed language identifiers before networking', () async {
    await expectLater(
      const WikipediaResearch(language: 'es-419').search('historia'),
      throwsArgumentError,
    );
  });

  test('source prompt citation includes its exact URL', () {
    const source = WebResearchSource(
      title: 'Historia',
      extract: 'Extracto verificable.',
      url: 'https://es.wikipedia.org/wiki/Historia',
    );
    expect(source.promptCitation, contains(source.url));
    expect(source.promptCitation, contains(source.extract));
  });
}
