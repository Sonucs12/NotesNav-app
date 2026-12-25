import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/chat_capture/chat_to_pdf_screen.dart';

void main() {
  test('accepts shared chat link in shared text only', () {
    expect(chatShareLink('Chat https://chatgpt.com/share/12345678-abcd')?.host, 'chatgpt.com');
    expect(chatShareLink('https://chatgpt.com/c/12345678-abcd'), isNull);
    expect(chatShareLink('https://evil.example/share/12345678-abcd'), isNull);
  });
  test('retains block order and graphics under headings', () {
    final doc = chatDocument([
      {'type': 'paragraph', 'text': 'First'},
      {'type': 'heading', 'text': 'Topic', 'level': 2},
      {'type': 'image', 'src': 'data:image/png;base64,AA=='},
      {'type': 'table', 'rows': [['A']]},
    ], 'Test');
    final sections = doc['sections'] as List;
    expect(sections.length, 2);
    expect(sections[1]['heading'], 'Topic');
    expect((sections[1]['blocks'] as List).map((b) => b['type']), ['image', 'table']);
  });
  test('matches extension cleanup defaults', () {
    expect(chatCaptureDefaults, {'hideInChat': false, 'labels': true, 'actions': true,
      'users': false, 'removeActivity': true});
  });
}
