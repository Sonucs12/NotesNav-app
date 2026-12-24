import 'package:flutter/material.dart';
import '../../../models/note_models.dart';
import '../models/workspace_models.dart';

class WorkspaceSetupScreen extends StatefulWidget {
  const WorkspaceSetupScreen({super.key, required this.initial, required this.onCreate});
  final UserProfileData initial;
  final Future<WorkspaceProfile?> Function(UserProfileData, String) onCreate;
  @override
  State<WorkspaceSetupScreen> createState() => _WorkspaceSetupScreenState();
}

class _WorkspaceSetupScreenState extends State<WorkspaceSetupScreen> {
  final _form = GlobalKey<FormState>();
  late final fields = [TextEditingController(text: widget.initial.university),
    TextEditingController(), TextEditingController(text: widget.initial.branch),
    TextEditingController(text: widget.initial.semester), TextEditingController()];
  bool busy = false;
  static const labels = ['University','Course (optional)','Branch','Semester','Subjects (comma separated, if not in index)'];
  Future<void> submit() async {
    if (busy || !_form.currentState!.validate()) return;
    setState(() => busy = true);
    final values = fields.map((f) => f.text.trim()).toList();
    try {
      final indexed = await widget.onCreate(UserProfileData(university: values[0],
        branch: values[2], semester: values[3]), values[1]);
      if (!mounted) return;
      final names = <String,String>{};
      for (final raw in values[4].split(',')) {
        final name = raw.trim();
        if (name.isNotEmpty) names[workspaceName(name)] = name;
      }
      if (indexed == null && names.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add your subjects to create a custom workspace.')));
        return;
      }
      Navigator.pop(context, indexed ?? WorkspaceProfile(university: values[0], course: values[1],
        branch: values[2], semester: values[3], subjects: names.entries.take(30).map((e) =>
          HierarchyItem(id: 'custom:${e.key}', name: e.value)).toList()));
    } finally { if (mounted) setState(() => busy = false); }
  }
  @override
  void dispose() { for (final c in fields) { c.dispose(); } super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Workspace setup')),
    body: SafeArea(child: Form(key: _form, child: ListView(padding: const EdgeInsets.all(20), children: [
      Text('Your study space', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      const Text('Use your course from NotesNav or enter your own academic details.'),
      const SizedBox(height: 24),
      for (var i=0;i<fields.length;i++) Padding(padding: const EdgeInsets.only(bottom: 16),
        child: TextFormField(controller: fields[i], maxLength: i == 4 ? 1500 : 120,
          decoration: InputDecoration(labelText: labels[i]),
          validator: (v) => i != 1 && i != 4 && (v?.trim().isEmpty ?? true) ? 'Required' : null)),
      FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Checking course…' : 'Create workspace')),
    ]))));
}
