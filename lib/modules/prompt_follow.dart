/// Follows a speaker through a script: feed it what was heard, read where the
/// speaker is. Words are matched forward only, so a repeated phrase earlier in
/// the script cannot pull the position back.
class PromptFollow {
  PromptFollow(String script) : words = _split(script);

  /// The script's words, as spoken: lower case, no marks.
  final List<String> words;

  /// Index of the next word to be said.
  int at = 0;

  /// How far ahead of [at] a heard word may match; a skipped line is fine,
  /// a jump to the end is not.
  static const reach = 14;

  static List<String> _split(String s) => [
        for (final m in RegExp(r"[\p{L}\p{N}']+", unicode: true).allMatches(s))
          m.group(0)!.toLowerCase(),
      ];

  /// Takes the words just heard; returns the new position.
  int hear(String heard) {
    final said = _split(heard);
    for (final w in said) {
      final end = (at + reach).clamp(0, words.length);
      for (var i = at; i < end; i++) {
        if (words[i] == w) {
          at = i + 1;
          break;
        }
      }
    }
    return at;
  }

  /// 0 at the start, 1 when the last word was said.
  double get fraction => words.isEmpty ? 0 : at / words.length;
}
