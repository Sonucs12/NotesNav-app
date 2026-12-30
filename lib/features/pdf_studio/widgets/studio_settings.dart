import 'package:flutter/material.dart';

import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/app_select.dart';
import '../../../ui/widgets/section_card.dart';
import '../../../ui/widgets/settings_detail_row.dart';
import '../../../ui/widgets/ui_spacing.dart';

import '../models/studio_models.dart';

Future<void> showStudioSettings(BuildContext context, StudioMode mode,
    StudioDraft draft, VoidCallback changed) => showAppBottomSheet<void>(
  context: context,
  builder: (_) => _StudioSettingsSheet(mode: mode, draft: draft, changed: changed),
);

class _StudioSettingsSheet extends StatefulWidget {
  const _StudioSettingsSheet({required this.mode, required this.draft, required this.changed});
  final StudioMode mode;
  final StudioDraft draft;
  final VoidCallback changed;
  @override
  State<_StudioSettingsSheet> createState() => _StudioSettingsSheetState();
}

class _StudioSettingsSheetState extends State<_StudioSettingsSheet> {
  final _toggles = <String, ValueNotifier<bool>>{};
  late final _name = TextEditingController(text: widget.draft.options['authorName'] as String? ?? '');
  late final _session = TextEditingController(text: widget.draft.options['session'] as String? ?? '');
  StudioDraft get draft => widget.draft;
  StudioMode get mode => widget.mode;

  @override
  void dispose() {
    for (final notifier in _toggles.values) { notifier.dispose(); }
    _name.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void update(String key, dynamic value) {
      if (draft.options[key] == value) return;
      final notifier = _toggles[key];
      if (notifier != null && value is bool) {
        draft.options[key] = value;
        notifier.value = value;
      } else {
        setState(() => draft.options[key] = value);
      }
      widget.changed();
    }
    Widget toggle(String key, String title) {
      final value = _toggles.putIfAbsent(key, () => ValueNotifier(draft.options[key] == true));
      return MergeSemantics(child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => update(key, !value.value),
        child: Padding(padding: const EdgeInsets.all(UiSpacing.sheetMenuInset), child: SettingsDetailRow(
          title: title,
          trailing: SettingsSwitch(valueListenable: value, onChanged: (next) => update(key, next)),
        )),
      ));
    }
    return SafeArea(child: SingleChildScrollView(primary: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetHeading(title: 'PDF Settings', icon: Icons.settings_outlined),
        const SizedBox(height: 16),
        AppSelectGroup(children: [
          AppSelectRow<String>(label: 'Font family',
            value: draft.fontFamily,
            options: const [
              SelectOption(value: 'Patrick Hand', label: 'Patrick Hand (Default)'),
              SelectOption(value: 'Kalam', label: 'Kalam'),
              SelectOption(value: 'Carlito', label: 'Carlito'),
              SelectOption(value: 'helvetica', label: 'Helvetica'),
            ], onChanged: (v) => update('fontFamily', v)),
          AppSelectRow<int>(label: 'Base font size',
            value: (draft.options['fontSize'] as num?)?.toInt().clamp(13, 17).toInt() ?? 16,
            options: [for (var i = 13; i <= 17; i++) SelectOption(value: i, label: '$i pt')],
            onChanged: (v) => update('fontSize', v)),
          AppSelectRow<String>(label: 'Page color',
            value: draft.paperColor,
            options: const [
              SelectOption(value: 'white', label: 'White (Default)', swatch: Color(0xFFFFFFFF)),
              SelectOption(value: 'gray', label: 'Light grey', swatch: Color(0xFFF2F4F5)),
              SelectOption(value: 'yellow', label: 'Light yellow', swatch: Color(0xFFFFF9DF)),
            ], onChanged: (v) => update('paper', v)),
        ]),
        const SizedBox(height: 8),
        SectionCard(title: 'Document options', icon: Icons.tune, children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 8), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
          TextField(
            controller: _name,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Name in page header',
              hintText: 'Heart (default)',
              counterText: '',
            ),
            // No setState: typing must not rebuild the sheet.
            onChanged: (text) {
              draft.options['authorName'] = text.trim();
              widget.changed();
            },
          ),
          Text('Shows "By your name" in the page header. Leave empty to keep the heart.',
            style: Theme.of(context).textTheme.bodySmall),
        ])),
        if (mode != StudioMode.pyq)
          Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 8), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
              TextField(
                controller: _session,
                maxLength: 40,
                decoration: const InputDecoration(labelText: 'Session', hintText: '2024-28', counterText: ''),
                onChanged: (text) {
                  draft.options['session'] = text.trim();
                  widget.changed();
                },
              ),
              Text('Used if JSON has no session. Leave empty to hide it.', style: Theme.of(context).textTheme.bodySmall),
            ],
          )),
        toggle('removeSvgBackground', 'Remove SVG background'),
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
          setState(() { draft.options..clear()..addAll(StudioDraft.defaultOptions); });
          _name.clear();
          _session.clear();
          for (final entry in _toggles.entries) {
            entry.value.value = draft.options[entry.key] == true;
          }
          widget.changed();
        }, child: const Text('Restore defaults')),
      ])));
  }
}
