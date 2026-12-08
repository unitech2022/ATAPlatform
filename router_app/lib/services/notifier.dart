import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/net_device.dart';

/// إشعارات الموبايل (بتظهر في شريط الإشعارات حتى لو التطبيق مش قدامك).
class Notifier {
  late final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    await _plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ));
    _ready = true;
  }

  /// بيطلب إذن الإشعارات من المستخدم. بيرجع true لو وافق.
  Future<bool> requestPermission() async {
    await init();
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? true;
    }
    if (Platform.isIOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    return false;
  }

  Future<void> newDevice(NetDevice d, {required String name, required bool blocked}) async {
    await init();
    final where = [if (d.ip.isNotEmpty) d.ip, d.mac].join(' • ');
    await _plugin.show(
      d.mac.hashCode & 0x7fffffff, // إشعار واحد لكل جهاز
      blocked ? '🚫 تم حظر جهاز غريب' : '⚠️ جهاز جديد اتصل بالشبكة',
      '$name\n$where',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'new_devices',
          'أجهزة جديدة',
          channelDescription: 'تنبيه لما جهاز جديد يتصل بالراوتر',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(''),
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }
}
