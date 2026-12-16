import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/models/profile_draft.dart';

void main() {
  test('unchanged and whitespace-only changes have equal draft values', () {
    const original = UserProfileData(displayName: 'Student', supportQrUrl: 'qr');
    expect(profileDraftValues(original.copyWith(displayName: ' Student ')), profileDraftValues(original));
    expect(profileDraftValues(original.copyWith(bio: ' ')), profileDraftValues(original));
  });
  test('all editable fields participate in change detection', () {
    const p = UserProfileData(supportQrUrl: 'qr');
    for (final draft in [
      p.copyWith(displayName: 'Student'), p.copyWith(bio: 'Bio'),
      p.copyWith(website: 'website'), p.copyWith(location: 'College'),
      p.copyWith(university: 'BEU'), p.copyWith(branch: 'CSE'),
      p.copyWith(semester: '5'), p.copyWith(supportQrUrl: ''),
      p.copyWith(supportQrUrl: 'new-qr'), p.copyWith(whatsapp: '123'),
      p.copyWith(linkedin: 'profile'), p.copyWith(reddit: 'user'),
      p.copyWith(youtube: 'channel'),
    ]) {
      expect(profileDraftValues(draft), isNot(profileDraftValues(p)));
    }
    expect(profileDraftValues(p.copyWith(bio: 'New').copyWith(bio: '')), profileDraftValues(p));
  });
}
