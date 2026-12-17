import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/verification_links.dart';

void main() {
  const project = 'notesnav-test';
  const key = 'test-api-key';
  const host = '$project.firebaseapp.com';
  String? parse(String raw) => verificationActionCode(raw, projectId: project);
  final action = Uri.https(host, '/__/auth/action', {
    'mode': 'verifyEmail', 'apiKey': key, 'oobCode': 'one-use-code',
  });
  test('accepts the project Hosting wrapper and direct verification payload', () {
    expect(parse(action.toString()), 'one-use-code');
    expect(parse(Uri.https(host, '/__/auth/links', {'link': action.toString()}).toString()), 'one-use-code');
    expect(parse(Uri.https(host, '/__/auth/links', {'deep_link_id': action.toString()}).toString()), 'one-use-code');
  });
  test('accepts the real Firebase partially escaped wrapper and a separate email-template key', () {
    // Synthetic values only; mirror the shape of Firebase's actual email URL.
    final raw = 'https://$host/__/auth/links?link=https://$host/__/auth/action?'
        'apiKey%3Dbrowser-key%26mode%3DverifyEmail%26oobCode%3Done-use-code'
        '%26continueUrl%3Dhttps://$host/%26lang%3Den';
    expect(parse(raw), 'one-use-code');
    expect(parse(action.replace(queryParameters: {
      'mode': 'verifyEmail', 'apiKey': 'different-project-config-key', 'oobCode': 'code',
    }).toString()), 'code');
  });
  test('rejects foreign hosts, non-HTTPS, wrong operation, missing or duplicate parameters', () {
    expect(parse(action.replace(host: 'other.firebaseapp.com').toString()), isNull);
    expect(parse(action.replace(scheme: 'http').toString()), isNull);
    expect(parse(action.replace(queryParameters: {'mode': 'resetPassword', 'apiKey': key, 'oobCode': 'code'}).toString()), isNull);
    expect(parse(action.replace(queryParameters: {'mode': 'verifyEmail', 'oobCode': 'code'}).toString()), isNull);
    expect(parse('${action.toString()}&apiKey=duplicate'), isNull);
    expect(parse('${action.toString()}&oobCode=other'), isNull);
    expect(parse(Uri.https(host, '/__/auth/links', {'link': action.replace(host: 'other.firebaseapp.com').toString()}).toString()), isNull);
  });
}
