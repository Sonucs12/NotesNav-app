import 'package:flutter/material.dart';

import '../models/studio_models.dart';

Future<void> showStudioSettings(BuildContext context, StudioMode mode,
    StudioDraft draft, VoidCallback changed) => showModalBottomSheet<void>(
  context: context, isScrollControlled: true, showDragHandle: true,
  builder: (context) => StatefulBuilder(builder: (context, setSheetState) {
    void update(String key, dynamic value) {
      setSheetState(() => draft.options[key] = value);
      changed();
    }
    Widget toggle(String key, String title) => SwitchListTile(
      title: Text(title), value: draft.options[key] == true,
      onChanged: (value) => update(key, value));
    return SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('PDF Settings', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: draft.options['fontFamily'] == 'helvetica' ? 'helvetica' : 'Carlito',
          decoration: const InputDecoration(labelText: 'Font family', border: OutlineInputBorder()),
          items: const [
            DropdownMenuItem(value: 'Carlito', child: Text('Carlito (Default)')),
            DropdownMenuItem(value: 'helvetica', child: Text('Helvetica')),
          ], onChanged: (v) { if (v != null) update('fontFamily', v); }),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: (draft.options['fontSize'] as num?)?.toInt().clamp(13, 17).toInt() ?? 16,
          decoration: const InputDecoration(labelText: 'Base font size', border: OutlineInputBorder()),
          items: [for (var i = 13; i <= 17; i++) DropdownMenuItem(value: i, child: Text('$i pt'))],
          onChanged: (v) { if (v != null) update('fontSize', v); }),
        const SizedBox(height: 8),
        if (mode == StudioMode.pyq) ...[
          toggle('showAnswers', 'Include answer keys'),
          toggle('showExplanations', 'Include explanations'),
        ] else ...[
          toggle('boxDefinition', 'Definition box'),
          toggle('boxExample', 'Example box'),
          toggle('autoPlaceImages', 'Auto-place figures'),
        ],
        toggle('showPromoPage', 'Include NotesNav promotional page'),
        toggle('compress', 'Compress PDF'),
        TextButton(onPressed: () {
          setSheetState(() { draft.options..clear()..addAll(StudioDraft.defaultOptions); });
          changed();
        }, child: const Text('Restore defaults')),
      ])));
  }),
);
