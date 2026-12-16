import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/support_qr_editor.dart';

void main() {
  testWidgets('empty QR is a centered upload surface; busy state is local', (tester) async {
    final controller = TextEditingController();
    final busy = ValueNotifier(false);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      SupportQrEditor(controller: controller, busy: busy))));
    expect(find.text('Upload QR'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(find.byTooltip('Remove QR'), findsNothing);
    busy.value = true;
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Upload QR'), findsNothing);
    busy.value = false;
    await tester.pump();
    expect(find.text('Upload QR'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    busy.dispose();
  });
}
