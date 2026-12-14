import '../services/cloudinary_service.dart';

class HierarchyItem {
  const HierarchyItem({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;

  factory HierarchyItem.fromMap(String id, Map<String, dynamic> data) {
    return HierarchyItem(
      id: id,
      name: (data['name'] as String?)?.trim() ?? 'Untitled',
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory HierarchyItem.fromJson(Map<String, dynamic> json) => HierarchyItem(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? 'Untitled',
      );
}

class PdfNote {
  const PdfNote({
    required this.id,
    required this.title,
    this.driveUrl = '',
    this.cloudinaryUrl = '',
    this.filePath = '',
    this.isDriveLink = false,
    this.isPyq = false,
    this.isPremium = false,
    this.price = 19,
    this.uploadedBy,
    this.originalPdfId,
    this.subjectId,
    this.semesterId,
    this.branchId,
    this.universityId,
    this.subjectName,
    this.semesterName,
    this.branchName,
  });

  final String id;
  final String title;
  final String driveUrl;
  final String cloudinaryUrl;
  final String filePath;
  final bool isDriveLink;
  final bool isPyq;
  final bool isPremium;
  final int price;
  final String? uploadedBy;
  final String? originalPdfId;
  final String? subjectId;
  final String? semesterId;
  final String? branchId;
  final String? universityId;
  final String? subjectName;
  final String? semesterName;
  final String? branchName;

  String? get resolvedPdfUrl {
    final cUrl = cloudinaryUrl.trim();
    if (cUrl.isNotEmpty) {
      return cUrl.replaceFirst(RegExp(r'/upload/fl_attachment[^/]*/'), '/upload/');
    }
    final fp = filePath.trim();
    if (fp.isNotEmpty) {
      if (fp.startsWith('http')) return fp;
      final clean = fp.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
      return 'https://res.cloudinary.com/${CloudinaryService.cloudName}/image/upload/notes/$clean.pdf';
    }
    final drive = driveUrl.trim();
    if (drive.isEmpty) return null;
    final match = RegExp(r'/d/([a-zA-Z0-9_-]+)').firstMatch(drive) ??
        RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(drive);
    if (match != null) {
      return 'https://drive.google.com/uc?export=download&id=${match.group(1)}';
    }
    return drive;
  }

  factory PdfNote.fromMap(String id, Map<String, dynamic> data) {
    final rawPrice = data['price'];
    final parsedPrice = rawPrice is num && rawPrice > 0 ? rawPrice.round() : 19;
    return PdfNote(
      id: id,
      title: (data['title'] as String?)?.trim() ?? 'Untitled PDF',
      driveUrl: (data['driveUrl'] as String?)?.trim() ?? '',
      cloudinaryUrl: (data['cloudinaryUrl'] as String?)?.trim() ?? '',
      filePath: (data['filePath'] as String?)?.trim() ?? '',
      isDriveLink: data['isDriveLink'] == true,
      isPyq: data['isPyq'] == true,
      isPremium: data['isPremium'] == true,
      price: parsedPrice,
      uploadedBy: (data['uploadedBy'] as String?)?.trim(),
      originalPdfId: (data['originalPdfId'] as String?)?.trim(),
      subjectId: (data['subjectId'] as String?)?.trim(),
      semesterId: (data['semesterId'] as String?)?.trim(),
      branchId: (data['branchId'] as String?)?.trim(),
      universityId: (data['universityId'] as String?)?.trim(),
      subjectName: (data['subjectName'] as String?)?.trim(),
      semesterName: (data['semesterName'] as String?)?.trim(),
      branchName: (data['branchName'] as String?)?.trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'driveUrl': driveUrl,
        'cloudinaryUrl': cloudinaryUrl,
        'filePath': filePath,
        'isDriveLink': isDriveLink,
        'isPyq': isPyq,
        'isPremium': isPremium,
        'price': price,
        'uploadedBy': uploadedBy,
        'originalPdfId': originalPdfId,
        'subjectId': subjectId,
        'semesterId': semesterId,
        'branchId': branchId,
        'universityId': universityId,
        'subjectName': subjectName,
        'semesterName': semesterName,
        'branchName': branchName,
      };

  factory PdfNote.fromJson(Map<String, dynamic> json) =>
      PdfNote.fromMap(json['id'] as String? ?? '', json);
}

class SellerPaymentInfo {
  const SellerPaymentInfo({
    required this.upiId,
    this.whatsapp,
    this.email,
    this.supportQrUrl,
  });

  final String upiId;
  final String? whatsapp;
  final String? email;
  final String? supportQrUrl;

  static const defaults = SellerPaymentInfo(
    upiId: 's.kumar.2717@superyes',
    whatsapp: '917520382724',
    email: 'onlysonuk2@gmail.com',
  );

  Map<String, dynamic> toJson() => {
        'upiId': upiId,
        'whatsapp': whatsapp,
        'email': email,
        'supportQrUrl': supportQrUrl,
      };

  factory SellerPaymentInfo.fromJson(Map<String, dynamic> json) =>
      SellerPaymentInfo(
        upiId: json['upiId'] as String? ?? defaults.upiId,
        whatsapp: json['whatsapp'] as String?,
        email: json['email'] as String?,
        supportQrUrl: json['supportQrUrl'] as String?,
      );
}

class OfflineNoteMeta {
  const OfflineNoteMeta({
    required this.id,
    required this.title,
    required this.isPremium,
    required this.filePath,
    required this.sizeBytes,
    required this.savedAtIso,
  });

  final String id;
  final String title;
  final bool isPremium;
  final String filePath;
  final int sizeBytes;
  final String savedAtIso;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'isPremium': isPremium,
        'filePath': filePath,
        'sizeBytes': sizeBytes,
        'savedAtIso': savedAtIso,
      };

  factory OfflineNoteMeta.fromJson(Map<String, dynamic> json) {
    return OfflineNoteMeta(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Untitled PDF',
      isPremium: json['isPremium'] == true,
      filePath: json['filePath'] as String,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      savedAtIso: json['savedAtIso'] as String? ?? '',
    );
  }
}

class QuizMetadata {
  const QuizMetadata({
    required this.id,
    required this.title,
    this.description = '',
    this.subject = '',
    this.semester = '',
    this.branch = '',
    this.university = '',
    this.difficulty = 'medium',
    this.status = 'published',
    this.totalQuestions = 0,
    this.durationMinutes = 10,
    this.playCount = 0,
  });

  final String id;
  final String title;
  final String description;
  final String subject;
  final String semester;
  final String branch;
  final String university;
  final String difficulty;
  final String status;
  final int totalQuestions;
  final int durationMinutes;
  final int playCount;

  factory QuizMetadata.fromMap(String id, Map<String, dynamic> data) {
    return QuizMetadata(
      id: id,
      title: (data['title'] as String?)?.trim() ?? 'Untitled Quiz',
      description: (data['description'] as String?)?.trim() ?? '',
      subject: (data['subject'] as String?)?.trim() ?? '',
      semester: (data['semester'] as String?)?.trim() ?? '',
      branch: (data['branch'] as String?)?.trim() ?? '',
      university: (data['university'] as String?)?.trim() ?? '',
      difficulty: ((data['difficulty'] as String?)?.trim() ?? 'medium').toLowerCase(),
      status: ((data['status'] as String?)?.trim() ?? 'published').toLowerCase(),
      totalQuestions: (data['totalQuestions'] as num?)?.toInt() ?? 0,
      durationMinutes: (data['durationMinutes'] as num?)?.toInt() ?? 10,
      playCount: (data['playCount'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'subject': subject,
        'semester': semester,
        'branch': branch,
        'university': university,
        'difficulty': difficulty,
        'status': status,
        'totalQuestions': totalQuestions,
        'durationMinutes': durationMinutes,
        'playCount': playCount,
      };

  factory QuizMetadata.fromJson(Map<String, dynamic> json) =>
      QuizMetadata.fromMap(json['id'] as String? ?? '', json);
}

class QuizQuestionItem {
  const QuizQuestionItem({
    required this.question,
    required this.optionA,
    required this.optionB,
    required this.optionC,
    required this.optionD,
    required this.correct,
    this.explanation = '',
  });

  final String question;
  final String optionA;
  final String optionB;
  final String optionC;
  final String optionD;
  final String correct;
  final String explanation;

  List<String> get options => [optionA, optionB, optionC, optionD];

  int get correctIndex {
    return switch (correct.toUpperCase()) {
      'A' => 0,
      'B' => 1,
      'C' => 2,
      'D' => 3,
      _ => 0,
    };
  }

  factory QuizQuestionItem.fromMap(Map<String, dynamic> data) {
    return QuizQuestionItem(
      question: (data['question'] as String?)?.trim() ?? '',
      optionA: (data['optionA'] as String?)?.trim() ?? '',
      optionB: (data['optionB'] as String?)?.trim() ?? '',
      optionC: (data['optionC'] as String?)?.trim() ?? '',
      optionD: (data['optionD'] as String?)?.trim() ?? '',
      correct: (data['correct'] as String?)?.trim().toUpperCase() ?? 'A',
      explanation: (data['explanation'] as String?)?.trim() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'question': question,
        'optionA': optionA,
        'optionB': optionB,
        'optionC': optionC,
        'optionD': optionD,
        'correct': correct,
        'explanation': explanation,
      };
}

class QuizAttemptRecord {
  const QuizAttemptRecord({
    required this.quizId,
    required this.quizTitle,
    required this.subject,
    required this.mode,
    required this.score,
    required this.total,
    required this.completedAtIso,
  });

  final String quizId;
  final String quizTitle;
  final String subject;
  final String mode;
  final int score;
  final int total;
  final String completedAtIso;

  Map<String, dynamic> toJson() => {
        'quizId': quizId,
        'quizTitle': quizTitle,
        'subject': subject,
        'mode': mode,
        'score': score,
        'total': total,
        'completedAtIso': completedAtIso,
      };

  factory QuizAttemptRecord.fromJson(Map<String, dynamic> json) {
    return QuizAttemptRecord(
      quizId: json['quizId'] as String? ?? '',
      quizTitle: json['quizTitle'] as String? ?? 'Quiz',
      subject: json['subject'] as String? ?? '',
      mode: json['mode'] as String? ?? 'test',
      score: (json['score'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      completedAtIso: json['completedAtIso'] as String? ?? '',
    );
  }
}

class UserPostSummary {
  const UserPostSummary({
    required this.id,
    required this.title,
    this.category = '',
    this.slug = '',
    this.views = 0,
    this.likes = 0,
    this.createdAtIso = '',
  });

  final String id;
  final String title;
  final String category;
  final String slug;
  final int views;
  final int likes;
  final String createdAtIso;

  factory UserPostSummary.fromMap(String id, Map<String, dynamic> data) {
    final created = data['createdAt'];
    final createdIso = created is String ? created : '';
    return UserPostSummary(
      id: id,
      title: (data['title'] as String?)?.trim() ?? 'Untitled Note',
      category: (data['category'] as String?)?.trim() ?? '',
      slug: (data['slug'] as String?)?.trim() ?? '',
      views: (data['views'] as num?)?.toInt() ?? 0,
      likes: (data['likes'] as num?)?.toInt() ?? 0,
      createdAtIso: createdIso,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'slug': slug,
        'views': views,
        'likes': likes,
        'createdAt': createdAtIso,
      };

  factory UserPostSummary.fromJson(Map<String, dynamic> json) =>
      UserPostSummary.fromMap(json['id'] as String? ?? '', json);
}

class UserProfileData {
  const UserProfileData({
    this.displayName = '',
    this.bio = '',
    this.website = '',
    this.location = '',
    this.university = '',
    this.branch = '',
    this.semester = '',
    this.supportQrUrl = '',
    this.whatsapp = '',
    this.linkedin = '',
    this.reddit = '',
    this.youtube = '',
  });

  final String displayName;
  final String bio;
  final String website;
  final String location;
  final String university;
  final String branch;
  final String semester;
  final String supportQrUrl;
  final String whatsapp;
  final String linkedin;
  final String reddit;
  final String youtube;

  factory UserProfileData.fromMap(Map<String, dynamic> data) {
    final socials = data['socials'];
    String social(String key) =>
        socials is Map ? (socials[key] as String?)?.trim() ?? '' : '';
    return UserProfileData(
      displayName: (data['displayName'] as String?)?.trim() ?? '',
      bio: (data['bio'] as String?)?.trim() ?? '',
      website: (data['website'] as String?)?.trim() ?? '',
      location: (data['location'] as String?)?.trim() ?? '',
      university: (data['university'] as String?)?.trim() ?? '',
      branch: (data['branch'] as String?)?.trim() ?? '',
      semester: (data['semester'] as String?)?.trim() ?? '',
      supportQrUrl: (data['supportQrUrl'] as String?)?.trim() ?? '',
      whatsapp: social('whatsapp'),
      linkedin: social('linkedin'),
      reddit: social('reddit'),
      youtube: social('youtube'),
    );
  }

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'bio': bio,
        'website': website,
        'location': location,
        'university': university,
        'branch': branch,
        'semester': semester,
        'supportQrUrl': supportQrUrl,
        'socials': {
          'whatsapp': whatsapp,
          'linkedin': linkedin,
          'reddit': reddit,
          'youtube': youtube,
        },
      };
}
