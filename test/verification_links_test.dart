import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/verification_links.dart';

void main() {
  const project = 'notesnav-test';
  const key = 'test-api-key';
  const host = '$project.firebaseapp.com';
  String? parse(String raw) => verificationActionCode(raw, projectId: project, apiKey: key);
  final action = Uri.https(host, '/__/auth/action', {
    'mode': 'verifyEmail', 'apiKey': key, 'oobCode': 'one-use-code',
  });
  test('accepts the project Hosting wrapper and direct verification payload', () {
    expect(parse(action.toString()), 'one-use-code');
    expect(parse(Uri.https(host, '/__/auth/links', {'link': action.toString()}).toString()), 'one-use-code');
    expect(parse(Uri.https(host, '/__/auth/links', {'deep_link_id': action.toString()}).toString()), 'one-use-code');
  });
  test('rejects foreign projects, non-HTTPS, wrong operation, duplicate or wrong key', () {
    expect(parse(action.replace(host: 'other.firebaseapp.com').toString()), isNull);
    expect(parse(action.replace(scheme: 'http').toString()), isNull);
    expect(parse(action.replace(queryParameters: {'mode': 'resetPassword', 'apiKey': key, 'oobCode': 'code'}).toString()), isNull);
    expect(parse(action.replace(queryParameters: {'mode': 'verifyEmail', 'apiKey': 'wrong', 'oobCode': 'code'}).toString()), isNull);
    expect(parse('${action.toString()}&oobCode=other'), isNull);
    expect(parse(Uri.https(host, '/__/auth/links', {'link': action.replace(host: 'other.firebaseapp.com').toString()}).toString()), isNull);
  });
}
