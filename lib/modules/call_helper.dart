import 'agent_link.dart';
import 'groq.dart';

/// Notch's own helper on a live call: it knows the script, hears what the
/// microphone hears and suggests one short cue at a time, through Groq.
class CallHelper implements AgentLink {
  CallHelper(this.groq, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final Groq groq;
  final DateTime Function() _clock;

  /// What was heard lately, oldest first.
  final heard = <String>[];
  DateTime? _last;

  /// Between two cues the helper waits this long, unless asked.
  static const gap = Duration(seconds: 10);
  static const none = 'NONE';

  static const _role =
      'You are the call helper in Notch, a quiet coach for someone on a live '
      'call who reads from a teleprompter. You get the script near where '
      'they are and what their microphone heard. Reply with one short cue of '
      'at most 25 words that helps right now: the next point to make, a '
      'fact from the script they skipped, or an answer to a question that '
      'was asked. Use only facts from the script; if an answer is not '
      'there, say so. If nothing would help, reply exactly $none.';

  /// [said] is a finished phrase, or a typed question when [asked]. Returns
  /// the cue, or '' when the helper keeps quiet.
  @override
  Future<String> ask(String said,
      {String script = '', int at = 0, bool asked = false}) async {
    if (!asked && said.trim().isNotEmpty) {
      heard.add(said.trim());
      if (heard.length > 12) heard.removeAt(0);
    }
    final now = _clock();
    // A question gets its cue at once; other talk waits for the gap.
    final question = asked || isQuestion(said);
    if (!question && _last != null && now.difference(_last!) < gap) return '';
    _last = now;
    final reply = await groq.think([
      {'role': 'system', 'content': _role},
      {
        'role': 'user',
        'content': 'Script near the speaker:\n${near(script, at)}\n\n'
            'Heard lately:\n${heard.isEmpty ? '(nothing yet)' : heard.join('\n')}'
            '${asked ? '\n\nThe speaker asks: $said' : question ? '\n\nA question was just heard: $said' : ''}',
      },
    ]);
    return reply == none || reply.isEmpty ? '' : reply;
  }

  static final _asking = RegExp(
      r"^(who|what|when|where|why|how|which|whose|whom|is|are|am|was|were|do|"
      r"does|did|can|could|will|would|should|shall|may|might|have|has|had|"
      r"isn't|aren't|don't|doesn't|didn't|can't|won't|wouldn't|shouldn't|"
      r"tell me|walk me through|explain)\b"
      r"|\b(any thoughts|thoughts|what about|how about|"
      r"can you|could you|would you|do you|is there|are there|right|correct)"
      r"\W*$");

  /// Whether a phrase asks something, with or without a question mark:
  /// Whisper often drops it, and people end with "thoughts?" or "right?".
  static bool isQuestion(String said) {
    final t = said.trim().toLowerCase();
    if (t.isEmpty) return false;
    if (t.endsWith('?')) return true;
    return t.split(RegExp(r'[.!;]\s+')).any((s) => _asking.hasMatch(s.trim()));
  }

  /// About 40 words behind word [at] and 250 ahead: enough to coach from,
  /// small enough for the free limits.
  static String near(String script, int at) {
    final words = script.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final list = words.toList();
    final from = (at - 40).clamp(0, list.length);
    final to = (at + 250).clamp(0, list.length);
    return list.sublist(from, to).join(' ');
  }
}
