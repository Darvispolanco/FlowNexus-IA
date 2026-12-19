import 'package:flutter_test/flutter_test.dart';
import 'package:flownexus/services/conversation_store.dart';

void main() {
  test('conversation JSON round trip preserves Unicode and message roles', () {
    final original = StoredConversation(
      id: 'test_1',
      title: 'Investigación',
      updatedAt: DateTime.utc(2026, 1, 1),
      messages: [
        {'role': 'user', 'text': '¿Qué significa?'},
        {'role': 'assistant', 'text': 'Respuesta en español.'},
      ],
    );
    final restored = StoredConversation.fromJson(original.toJson());
    expect(restored.id, original.id);
    expect(restored.title, original.title);
    expect(restored.updatedAt, original.updatedAt);
    expect(restored.messages, original.messages);
  });
}
