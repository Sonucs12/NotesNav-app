import 'package:flutter/material.dart';

import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/app_select.dart';
import '../../../ui/widgets/section_card.dart';
import '../../../ui/widgets/settings_detail_row.dart';

import '../models/studio_models.dart';

Future<void> showStudioSettings(BuildContext context, StudioMode mode,
    StudioDraft draft, VoidCallback changed) => showAppBottomSheet<void>(
  context: context,
  builder: (context) => StatefulBuilder(builder: (context, setSheetState) {
    void update(String key, dynamic value) {
      setSheetState(() => draft.options[key] = value);
      changed();
    }
    Widget toggle(String key, String title) {
      final value = draft.options[key] == true;
      return MergeSemantics(child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => update(key, !value),
        child: SettingsDetailRow(
          title: title,
          trailing: Switch(value: value, onChanged: (next) => update(key, next)),
        ),
      ));
    }
    return SafeArea(child: SingleChildScrollView(primary: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetHeading(title: 'PDF Settings', icon: Icons.settings_outlined),
        const SizedBox(height: 16),
        AppSelectGroup(children: [
          AppSelectRow<String>(label: 'Font family',
            value: draft.options['fontFamily'] == 'helvetica' ? 'helvetica' : 'Carlito',
            options: const [
              SelectOption(value: 'Carlito', label: 'Carlito (Default)'),
              SelectOption(value: 'helvetica', label: 'Helvetica'),
            ], onChanged: (v) => update('fontFamily', v)),
          AppSelectRow<int>(label: 'Base font size',
            value: (draft.options['fontSize'] as num?)?.toInt().clamp(13, 17).toInt() ?? 16,
            options: [for (var i = 13; i <= 17; i++) SelectOption(value: i, label: '$i pt')],
            onChanged: (v) => update('fontSize', v)),
        ]),
        const SizedBox(height: 8),
        SectionCard(title: 'Document options', icon: Icons.tune, children: [
        if (mode == StudioMode.pyq) ...[
          toggle('showAnswers', 'Include answer keys'),
          toggle('showExplanations', 'Include explanations'),
        ] else ...[
          toggle('boxDefinition', 'Definition box'),
          toggle('boxExample', 'Example box'),
          toggle('autoPlaceImages', 'Auto-place figures'),
        ],
        toggle('showPromoPage', 'Include NotesNav promotional page'),
        ]),
        TextButton(onPressed: () {
          setSheetState(() { draft.options..clear()..addAll(StudioDraft.defaultOptions); });
          changed();
        }, child: const Text('Restore defaults')),
      ])));
  }),
);
