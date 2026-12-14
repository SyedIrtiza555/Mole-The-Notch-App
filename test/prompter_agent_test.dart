import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/modules/agent_link.dart';
import 'package:notch_app/modules/prompt_follow.dart';

void main() {
  group('follow', () {
    test('moves forward with what is heard, ignoring marks and case', () {
      final f = PromptFollow("Hello, everyone! Welcome to the show. Today we talk about maps.");
      expect(f.hear('hello everyone'), 2);
      expect(f.hear('welcome to the'), 5);
      expect(f.fraction, closeTo(5 / 11, 1e-9));
    });

    test('a skipped line is fine; a far jump and an echo are not', () {
      final f = PromptFollow([for (var i = 0; i < 40; i++) 'w$i'].join(' '));
      f.hear('w0 w1 w2');
      expect(f.at, 3);
      f.hear('w5');
      expect(f.at, 6);
      f.hear('w30'); // beyond reach
      expect(f.at, 6);
      f.hear('um uh');
      expect(f.at, 6);
    });

    test('an empty script stays at zero', () {
      expect(PromptFollow('').hear('anything'), 0);
      expect(PromptFollow('').fraction, 0);
    });
  });

  group('a2a reply', () {
    test('reads a message, a task status and artifacts', () {
      expect(
          A2aAgent.replyText({
            'result': {
              'parts': [
                {'kind': 'text', 'text': 'Slow down.'},
              ],
            },
          }),
          'Slow down.');
      expect(
          A2aAgent.replyText({
            'result': {
              'status': {
                'message': {
                  'parts': [
                    {'text': 'Good pace'},
                  ],
                },
              },
            },
          }),
          'Good pace');
      expect(
          A2aAgent.replyText({
            'result': {
              'artifacts': [
                {
                  'parts': [
                    {'text': 'a'},
                    {'text': 'b'},
                  ],
                },
              ],
            },
          }),
          'a b');
    });

    test('nonsense gives nothing', () {
      expect(A2aAgent.replyText(null), '');
      expect(A2aAgent.replyText({'result': 5}), '');
      expect(A2aAgent.replyText({'error': {}}), '');
    });
  });
}
