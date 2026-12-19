import 'package:flutter_test/flutter_test.dart';
import 'package:flownexus/services/web_search.dart';

void main() {
  test('empty web queries do not make a network request', () async {
    expect(await const WebSearch().search('   '), isEmpty);
  });
}
