// Talking to the game server about accounts: the same sign-in as the website (a code sent by email).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';

class Account {
  static const server = String.fromEnvironment('SERVER', defaultValue: 'https://island.alkouri.com');

  /// The server's own (public) Google ID: what Google hands the app is then meant for our server, which checks it.
  static const _googleServer = '252927077804-8vged1u249at7hqg265gvv9ifrkih156.apps.googleusercontent.com';

  /// Lets the player choose a Google account; gives what the server needs to sign in, or nothing if they changed their mind.
  static Future<String?> Function() google = _google;
  static Future<void>? _googleReady;

  static Future<String?> _google() async {
    final g = GoogleSignIn.instance;
    try {
      await (_googleReady ??= g.initialize(serverClientId: _googleServer));
      return (await g.authenticate()).authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled || e.code == GoogleSignInExceptionCode.interrupted) return null;
      rethrow;
    }
  }

  /// So that the next sign-in asks for the account again.
  static Future<void> googleOut() async {
    if (_googleReady == null) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }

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
