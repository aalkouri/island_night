// Talking to the game server about accounts: the same sign-in as the website (a code sent by email).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

class Account {
  static const server = String.fromEnvironment('SERVER', defaultValue: 'https://island.alkouri.com');

  /// Tests put their own answers here.
  static Future<Map<String, dynamic>> Function(String path, Map<String, dynamic> body) post = _post;

  static Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      return await () async {
        final q = await http.postUrl(Uri.parse('$server$path'));
        q.headers.contentType = ContentType.json;
        q.add(utf8.encode(jsonEncode(body)));
        final r = await q.close(), text = await utf8.decodeStream(r);
        try {
          return jsonDecode(text) as Map<String, dynamic>;
        } catch (_) {
          return <String, dynamic>{'ok': false, 'err': 'The game server is not running right now.'};
        }
      }()
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      return {'ok': false, 'err': 'Network problem. Check your connection.'};
    } finally {
      http.close(force: true);
    }
  }
}
