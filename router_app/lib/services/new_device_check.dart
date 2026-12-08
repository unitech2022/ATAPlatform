import 'package:shared_preferences/shared_preferences.dart';

import '../drivers/router_driver.dart';
import '../models/net_device.dart';

/// بيشوف هل فيه أجهزة جديدة (مش موثوقة، مش محظورة، ومتبعتش عنها إشعار قبل كده)،
/// وبيحظرها لو الحظر التلقائي شغال. بيستخدمه الفحص في الخلفية.
///
/// بيرجع الأجهزة الجديدة اللي لقاها.
Future<List<NetDevice>> checkForNewDevices({
  required SharedPreferences prefs,
  required RouterDriver driver,
  required Future<void> Function(NetDevice device, String name, bool blocked) onNew,
}) async {
  final trusted = (prefs.getStringList('trusted') ?? []).toSet();
  // لسه المستخدم محددش أجهزته، فمنعرفش مين الجديد.
  if (trusted.isEmpty) return [];
  final notified = (prefs.getStringList('notified') ?? []).toSet();
  final autoBlock = prefs.getBool('autoBlock') ?? false;

  final devices = await driver.connectedDevices();
  final blocked = await driver.blockedMacs();
  final fresh = devices
      .where((d) =>
          d.online &&
          !trusted.contains(d.mac) &&
          !blocked.contains(d.mac) &&
          !notified.contains(d.mac))
      .toList();

  for (final d in fresh) {
    var didBlock = false;
    if (autoBlock) {
      try {
        await driver.block(d.mac);
        didBlock = true;
      } catch (_) {
        didBlock = (await driver.blockedMacs()).contains(d.mac);
      }
    }
    notified.add(d.mac);
    await onNew(d, d.hostName.isNotEmpty ? d.hostName : 'جهاز غير معروف', didBlock);
  }
  if (fresh.isNotEmpty) await prefs.setStringList('notified', notified.toList());
  return fresh;
}
