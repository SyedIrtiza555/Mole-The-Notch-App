import '../core/net.dart';

/// Something that can answer the speaker: a small agent on this PC, or one
/// reached over A2A (a FastClaw gateway, a WhatsApp bridge, any A2A server).
abstract class AgentLink {
  /// [said] is what the person just said; [script] and [at] tell the agent
  /// where they are. Returns the reply to narrate, or '' for none.
  Future<String> ask(String said, {String script = '', int at = 0});
}

/// The A2A protocol's JSON-RPC `message/send`, over [Net] so that nothing is
/// sent unless the `agent` feature is on. http is allowed only for localhost.
class A2aAgent implements AgentLink {
  A2aAgent(this.net, this.url, {this.token = ''});

  static const feature = 'agent';
  final Net net;
  final Uri url;
  final String token;
  int _id = 0;

  @override
  Future<String> ask(String said, {String script = '', int at = 0}) async {
    final id = ++_id;
    final r = await net.send(
      feature,
      'POST',
      url,
      headers: {if (token.isNotEmpty) 'Authorization': 'Bearer $token'},
      body: {
        'jsonrpc': '2.0',
        'id': id,
        'method': 'message/send',
        'params': {
          'message': {
            'kind': 'message',
            'role': 'user',
            'messageId': 'p$id',
            'parts': [
              {'kind': 'text', 'text': said},
            ],
            'metadata': {'script': script, 'at': at},
          },
        },
      },
    );
    if (r.status < 200 || r.status >= 300) {
      throw NetError(r.status, 'The agent answered ${r.status}.');
    }
    return replyText(r.json);
  }

  /// The text of an A2A answer: a message, or a task with a status message
  /// or artifacts. Anything else gives ''.
  static String replyText(Object? json) {
    final result = json is Map ? json['result'] : null;
    if (result is! Map) return '';
    String parts(Object? m) => m is Map && m['parts'] is List
        ? [
            for (final p in m['parts'] as List)
              if (p is Map && p['text'] is String) p['text'] as String,
          ].join(' ')
        : '';
    final direct = parts(result);
    if (direct.isNotEmpty) return direct;
    final status = result['status'];
    final said = parts(status is Map ? status['message'] : null);
    if (said.isNotEmpty) return said;
    final art = result['artifacts'];
    return art is List ? art.map(parts).where((t) => t.isNotEmpty).join(' ') : '';
  }
}
