import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../drivers/detect.dart';
import 'credential_store.dart';
import 'new_device_check.dart';
import 'notifier.dart';

const _taskName = 'check_new_devices';

/// بيشغّل/يوقف الفحص الدوري في الخلفية (أندرويد بس).
/// أندرويد مش بيسمح بأقل من 15 دقيقة، والميعاد تقريبي مش مظبوط.
class BackgroundScheduler {
  bool get supported => Platform.isAndroid;

  Future<void> init() async {
    if (supported) await Workmanager().initialize(backgroundDispatcher);
  }

  Future<void> enable() async {
    if (!supported) return;
    await Workmanager().registerPeriodicTask(
      _taskName,
      _taskName,
      frequency: const Duration(minutes: 15),
      // الراوتر بيتوصله من واي فاي البيت بس.
      constraints: Constraints(networkType: NetworkType.unmetered),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  }

  Future<void> disable() async {
    if (supported) await Workmanager().cancelByUniqueName(_taskName);
  }
}

/// نقطة البداية اللي أندرويد بينادي عليها والتطبيق مقفول.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await _runCheck();
    } catch (_) {
      // غالباً الموبايل مش على واي فاي البيت — نستنى المرة الجاية.
    }
    return true;
  });
}

Future<void> _runCheck() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  if (!(prefs.getBool('backgroundEnabled') ?? false)) return;
  if (!(prefs.getBool('notifyEnabled') ?? false)) return;

  // لو التطبيق مفتوح وشغال دلوقتي، هو اللي بيفحص. الراوتر بيسمح بجلسة
  // واحدة بس، فمندخلش عليه مرتين في نفس الوقت.
  final lastForeground = prefs.getInt('lastForegroundCheck') ?? 0;
  final refreshSeconds = prefs.getInt('refreshSeconds') ?? 30;
  final idleMs = DateTime.now().millisecondsSinceEpoch - lastForeground;
  if (idleMs < refreshSeconds * 2000) return;

  final password = await CredentialStore().read();
  if (password == null) return;

  final driver = await detectRouter(prefs.getString('host') ?? '192.168.1.1');
  await driver.login(prefs.getString('username') ?? 'admin', password);
  try {
    final nicknames = Map.fromEntries((prefs.getStringList('nicknames') ?? [])
        .map((e) => e.split('|'))
        .where((e) => e.length == 2)
        .map((e) => MapEntry(e[0], e[1])));
    final notifier = Notifier();
    await checkForNewDevices(
      prefs: prefs,
      driver: driver,
      onNew: (d, name, blocked) =>
          notifier.newDevice(d, name: nicknames[d.mac] ?? name, blocked: blocked),
    );
  } finally {
    await driver.logout();
  }
}
