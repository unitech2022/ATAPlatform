import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_router_app/drivers/demo_driver.dart';
import 'package:we_router_app/models/net_device.dart';
import 'package:we_router_app/services/new_device_check.dart';
import 'package:we_router_app/services/notifier.dart';
import 'package:we_router_app/services/router_controller.dart';

class FakeNotifier extends Notifier {
  final sent = <String>[];
  bool grant = true;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => grant;

  @override
  Future<void> newDevice(NetDevice d, {required String name, required bool blocked}) async {
    sent.add('${d.mac}|$name|${blocked ? 'blocked' : 'new'}');
  }
}

const mine = [
  'A4:5E:60:11:22:33', '3C:28:6D:44:55:66', '00:1A:2B:77:88:99', '70:3A:CB:12:34:56',
];

void main() {
  group('background check', () {
    test('notifies once per new device', () async {
      SharedPreferences.setMockInitialValues({'trusted': mine});
      final prefs = await SharedPreferences.getInstance();
      final driver = DemoDriver();
      final sent = <String>[];
      Future<void> onNew(NetDevice d, String name, bool blocked) async =>
          sent.add('${d.mac}|$name|$blocked');

      // أول فحص: مفيش غير أجهزتي.
      expect(await checkForNewDevices(prefs: prefs, driver: driver, onNew: onNew), isEmpty);
      // تاني فحص: جهاز غريب ظهر.
      await checkForNewDevices(prefs: prefs, driver: driver, onNew: onNew);
      expect(sent, ['DE:AD:BE:EF:00:01|android-7f3a|false']);
      // تالت فحص: نفس الجهاز لسه موجود — مفيش إشعار مكرر.
      await checkForNewDevices(prefs: prefs, driver: driver, onNew: onNew);
      expect(sent.length, 1);
      expect(prefs.getStringList('notified'), ['DE:AD:BE:EF:00:01']);
    });

    test('auto-blocks when enabled', () async {
      SharedPreferences.setMockInitialValues({'trusted': mine, 'autoBlock': true});
      final prefs = await SharedPreferences.getInstance();
      final driver = DemoDriver();
      final sent = <bool>[];
      Future<void> onNew(NetDevice d, String name, bool blocked) async => sent.add(blocked);

      await checkForNewDevices(prefs: prefs, driver: driver, onNew: onNew);
      await checkForNewDevices(prefs: prefs, driver: driver, onNew: onNew);
      expect(sent, [true]);
      expect(await driver.blockedMacs(), {'DE:AD:BE:EF:00:01'});
    });

    test('does nothing before the user marks their devices', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final driver = DemoDriver();
      var calls = 0;
      Future<void> onNew(NetDevice d, String name, bool blocked) async => calls++;
      await checkForNewDevices(prefs: prefs, driver: driver, onNew: onNew);
      await checkForNewDevices(prefs: prefs, driver: driver, onNew: onNew);
      expect(calls, 0);
    });
  });

  group('app running', () {
    test('asks permission on first login, then notifies on new device', () async {
      SharedPreferences.setMockInitialValues({'trusted': mine});
      final n = FakeNotifier();
      final c = RouterController(notifier: n);
      await c.load();
      await c.connect('demo', 'admin', '');
      expect(c.notifyEnabled, isTrue);
      expect(n.sent, isEmpty);

      await c.refresh();
      expect(n.sent, ['DE:AD:BE:EF:00:01|android-7f3a|new']);
      await c.refresh();
      expect(n.sent.length, 1, reason: 'no duplicate notification');

      // لو علّمت عليه "جهازي" وبعدين شلته، يتبعت إشعار جديد.
      final d = c.devices.firstWhere((x) => x.mac == 'DE:AD:BE:EF:00:01');
      await c.trust(d);
      await c.untrust(d);
      await c.refresh();
      expect(n.sent.length, 2);
      await c.disconnect();
    });

    test('no notification when permission is denied', () async {
      SharedPreferences.setMockInitialValues({'trusted': mine});
      final n = FakeNotifier()..grant = false;
      final c = RouterController(notifier: n);
      await c.load();
      await c.connect('demo', 'admin', '');
      await c.refresh();
      expect(c.notifyEnabled, isFalse);
      expect(n.sent, isEmpty);
      expect(await c.setNotifyEnabled(true), isFalse);
      await c.disconnect();
    });
  });
}
