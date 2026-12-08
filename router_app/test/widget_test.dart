import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_router_app/main.dart';
import 'package:we_router_app/services/router_controller.dart';

void main() {
  testWidgets('demo mode: trust devices, detect and block intruder', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final c = RouterController();
    await tester.runAsync(c.load);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RouterApp(controller: c));
    expect(find.text('التحكم في راوتر WE'), findsOneWidget);

    await tester.tap(find.text('جرّب التطبيق من غير راوتر'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('أول مرة؟'), findsOneWidget);
    await tester.tap(find.text('كلهم بتوعي'));
    await tester.pumpAndSettle();
    expect(c.trusted.length, 4);

    c.refresh();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(c.intruders.single.hostName, 'android-7f3a');
    expect(find.text('فيه 1 جهاز غريب متصل بالشبكة!'), findsOneWidget);

    c.block(c.intruders.single);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(c.intruders, isEmpty);
    expect(c.blocked, {'DE:AD:BE:EF:00:01'});
    await c.disconnect();
    await tester.pumpAndSettle();
  });
}
