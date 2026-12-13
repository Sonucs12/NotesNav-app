import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../controllers/update_controller.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/update_card.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.updates,
  });

  final SettingsController settings;
  final UpdateController updates;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      title: 'Settings',
      subtitle: 'Customize app appearance and check for updates.',
      children: [
        ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            final current = settings.value.theme;
            return SectionCard(
              icon: Icons.palette_outlined,
              title: 'Theme',
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'system', label: Text('System')),
                    ButtonSegment(value: 'light', label: Text('Light')),
                    ButtonSegment(value: 'dark', label: Text('Dark')),
                  ],
                  selected: {current},
                  onSelectionChanged: (sel) => settings.setTheme(sel.first),
                ),
              ],
            );
          },
        ),
        UpdateCard(updates: updates),
      ],
    );
  }
}
