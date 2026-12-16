import 'note_models.dart';

/// Value equality for all editable profile fields, using the same trimming
/// applied when saving. No network or cache writes are needed to detect edits.
({String displayName, String bio, String website, String location,
  String university, String branch, String semester, String supportQrUrl,
  String whatsapp, String linkedin, String reddit, String youtube})
profileDraftValues(UserProfileData p) => (
  displayName: p.displayName.trim(),
  bio: p.bio.trim(),
  website: p.website.trim(),
  location: p.location.trim(),
  university: p.university.trim(),
  branch: p.branch.trim(),
  semester: p.semester.trim(),
  supportQrUrl: p.supportQrUrl.trim(),
  whatsapp: p.whatsapp.trim(),
  linkedin: p.linkedin.trim(),
  reddit: p.reddit.trim(),
  youtube: p.youtube.trim(),
);
