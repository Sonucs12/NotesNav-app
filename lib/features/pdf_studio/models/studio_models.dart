import 'package:flutter/foundation.dart' show mapEquals;

enum StudioMode {
  notes('Notes', 'unit', 'Unit', 'syllabus', 'Syllabus / topics'),
  pyq('PYQs', 'year', 'Exam year / code', 'questions', 'Questions / paper'),
  lab('Lab manual', 'labName', 'Lab title / code', 'experiments', 'Experiments');

  const StudioMode(this.label, this.detailKey, this.detailLabel, this.areaKey, this.areaLabel);
  final String label, detailKey, detailLabel, areaKey, areaLabel;
}

class StudioDraft {
  StudioDraft({Map<String, String>? form, this.json = '', Map<String, String>? images,
      this.supportPath, Map<String, dynamic>? options})
      : form = form ?? {}, images = images ?? {},
        options = {...defaultOptions, ...?options}..remove('compress');

  static const fontFamilies = ['Patrick Hand', 'Kalam', 'Carlito', 'helvetica'];
  String get fontFamily {
    final family = options['fontFamily'];
    return fontFamilies.contains(family) ? family as String : 'Patrick Hand';
  }

  static const paperColors = ['white', 'gray', 'yellow'];
  String get paperColor {
    final paper = options['paper'];
    return paperColors.contains(paper) ? paper as String : 'white';
  }

  static const defaultOptions = <String, dynamic>{
    'paper': 'white', 'removeSvgBackground': true,
    'fontFamily': 'Patrick Hand', 'fontSize': 16, 'boxDefinition': true,
    'boxExample': true, 'showAnswers': true, 'showExplanations': true,
    'showPromoPage': true, 'autoPlaceImages': true,
    // Shown as "By <name>" in page headers; empty keeps the heart.
    'authorName': '',
    'session': '',
  };
  final Map<String, String> form;
  String json;
  final Map<String, String> images;
  String? supportPath;
  final Map<String, dynamic> options;

  StudioDraft snapshot() => StudioDraft(form: Map.of(form), json: json,
    images: Map.of(images), supportPath: supportPath, options: options);

  bool matches(StudioDraft other) =>
    json == other.json && supportPath == other.supportPath &&
    mapEquals(form, other.form) && mapEquals(options, other.options) &&
    mapEquals(images, other.images);

  factory StudioDraft.fromJson(Map<String, dynamic> data) => StudioDraft(
    form: Map<String, String>.from(data['form'] as Map? ?? {}),
    json: data['json'] as String? ?? '',
    images: Map<String, String>.from(data['images'] as Map? ?? {}),
    supportPath: data['supportPath'] as String?,
    options: {...defaultOptions, ...Map<String, dynamic>.from(data['options'] as Map? ?? {})},
  );

  Map<String, dynamic> toJson() => {
    'form': Map.of(form), 'json': json, 'images': Map.of(images),
    'supportPath': supportPath, 'options': Map.of(options),
  };
}

class StudioPdf {
  const StudioPdf({required this.id, required this.mode, required this.fileName,
    required this.path, required this.pages, required this.size, required this.json,
    required this.createdAt, required this.draft, this.documentTitle = '', this.summaryOnly = false});
  final bool summaryOnly;

  StudioPdf summary() => StudioPdf(id: id, mode: mode, fileName: fileName, path: path,
    pages: pages, size: size, json: '', createdAt: createdAt, documentTitle: documentTitle,
    summaryOnly: true, draft: StudioDraft(form: {
      if (draft.form['subject'] != null) 'subject': draft.form['subject']!,
    }));
  final String id, fileName, path, json, documentTitle;
  final StudioMode mode;
  final int pages, size, createdAt;
  final StudioDraft draft;
}
