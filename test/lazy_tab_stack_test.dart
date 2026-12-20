import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/home/widgets/lazy_tab_stack.dart';

void main() {
  testWidgets('hidden tabs skip parent refreshes and receive fresh data on return', (tester) async {
    final builds = [0, 0];
    Widget screen(int index, int revision) => MaterialApp(home: Scaffold(
      body: LazyTabStack(index: index, children: [
        for (var i = 0; i < 2; i++) Builder(builder: (_) {
          builds[i]++;
          return Text('tab $i revision $revision');
        }),
      ]),
    ));
    await tester.pumpWidget(screen(0, 0));
    await tester.pumpWidget(screen(1, 1));
    final hidden = builds.first;
    await tester.pumpWidget(screen(1, 2));
    expect(builds.first, hidden);
    expect(find.text('tab 1 revision 2'), findsOneWidget);
    await tester.pumpWidget(screen(0, 3));
    expect(find.text('tab 0 revision 3'), findsOneWidget);
  });

  testWidgets('tabs mount only on visit and retain their state', (tester) async {
    final mounted = <int>[];
    final index = ValueNotifier<int>(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ValueListenableBuilder<int>(
      valueListenable: index,
      builder: (context, value, _) => LazyTabStack(index: value, children: [
        for (var i = 0; i < 3; i++) _Tab(id: i, onMount: () => mounted.add(i)),
      ]),
    ))));
    expect(mounted, [0]);
    await tester.tap(find.text('Tab 0: 0'));
    await tester.pump();
    index.value = 2;
    await tester.pump();
    expect(mounted, [0, 2]);
    expect(find.text('Tab 2: 0'), findsOneWidget);
    await tester.tap(find.text('Tab 2: 0'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Tab 2: 1'), findsOneWidget);
    expect(mounted, [0, 2]);
    index.value = 0;
    await tester.pump();
    expect(find.text('Tab 0: 1'), findsOneWidget);
    expect(mounted, [0, 2]);
  });
}

class _Tab extends StatefulWidget {
  const _Tab({required this.id, required this.onMount});
  final int id;
  final VoidCallback onMount;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  int count = 0;

  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => Center(child: TextButton(
    onPressed: () => setState(() => count++),
    child: Text('Tab ${widget.id}: $count'),
  ));
}
