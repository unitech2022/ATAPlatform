import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drivers/detect.dart';
import '../drivers/router_driver.dart';
import '../models/net_device.dart';

/// حالة الجهاز من وجهة نظر صاحب الشبكة.
enum DeviceStatus { trusted, intruder, blocked }

/// بيدير الاتصال بالراوتر، والأجهزة الموثوقة، واكتشاف الأجهزة الغريبة.
class RouterController extends ChangeNotifier {
  RouterDriver? _driver;
  SharedPreferences? _prefs;
  Timer? _timer;

  List<NetDevice> devices = [];
  Set<String> blocked = {};
  Set<String> trusted = {};
  Map<String, String> nicknames = {};
  bool autoBlock = false;
  int refreshSeconds = 30;

  bool busy = false;
  String? error;
  DateTime? lastUpdate;

  /// أجهزة غريبة جديدة ظهرت من آخر تحديث (للتنبيه).
  final StreamController<NetDevice> _newIntruders = StreamController.broadcast();
  Stream<NetDevice> get newIntruders => _newIntruders.stream;
  final Set<String> _alerted = {};

  bool get connected => _driver != null;
  String get modelName => _driver?.modelName ?? '';
  String host = '192.168.1.1';
  String username = 'admin';

  Future<void> load() async {
    final p = _prefs = await SharedPreferences.getInstance();
    trusted = (p.getStringList('trusted') ?? []).toSet();
    nicknames = Map.fromEntries((p.getStringList('nicknames') ?? [])
        .map((e) => e.split('|'))
        .where((e) => e.length == 2)
        .map((e) => MapEntry(e[0], e[1])));
    autoBlock = p.getBool('autoBlock') ?? false;
    refreshSeconds = p.getInt('refreshSeconds') ?? 30;
    host = p.getString('host') ?? host;
    username = p.getString('username') ?? username;
  }

  Future<void> _save() async {
    final p = _prefs;
    if (p == null) return;
    await p.setStringList('trusted', trusted.toList());
    await p.setStringList(
        'nicknames', nicknames.entries.map((e) => '${e.key}|${e.value}').toList());
    await p.setBool('autoBlock', autoBlock);
    await p.setInt('refreshSeconds', refreshSeconds);
    await p.setString('host', host);
    await p.setString('username', username);
  }

  // ------------------------------------------------------------ connection

  Future<void> connect(String host, String username, String password) async {
    this.host = host.trim();
    this.username = username.trim();
    final driver = await detectRouter(this.host);
    await driver.login(this.username, password);
    _driver = driver;
    await _save();
    await refresh();
    _startTimer();
  }

  Future<void> disconnect() async {
    _timer?.cancel();
    await _driver?.logout();
    _driver = null;
    devices = [];
    blocked = {};
    notifyListeners();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: refreshSeconds), (_) => refresh(silent: true));
  }

  Future<void> refresh({bool silent = false}) async {
    final d = _driver;
    if (d == null || (busy && silent)) return;
    busy = true;
    if (!silent) notifyListeners();
    try {
      final results = await Future.wait([d.connectedDevices(), d.blockedMacs()]);
      devices = results[0] as List<NetDevice>;
      blocked = results[1] as Set<String>;
      error = null;
      lastUpdate = DateTime.now();
      await _handleIntruders();
    } on RouterException catch (e) {
      error = e.message;
    } catch (e) {
      error = 'حصل خطأ: $e';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _handleIntruders() async {
    // أول مرة: مفيش أجهزة موثوقة لسه، فمنعتبرش حد غريب لحد ما المستخدم يحدد.
    if (trusted.isEmpty) return;
    for (final dev in devices.where((x) => x.online && statusOf(x) == DeviceStatus.intruder)) {
      if (autoBlock) {
        try {
          await _driver!.block(dev.mac);
          blocked.add(dev.mac);
        } catch (_) {}
      }
      if (_alerted.add(dev.mac)) _newIntruders.add(dev);
    }
  }

  // --------------------------------------------------------------- queries

  DeviceStatus statusOf(NetDevice d) {
    if (blocked.contains(d.mac)) return DeviceStatus.blocked;
    if (trusted.contains(d.mac)) return DeviceStatus.trusted;
    return DeviceStatus.intruder;
  }

  String displayName(NetDevice d) =>
      nicknames[d.mac] ?? (d.hostName.isNotEmpty ? d.hostName : 'جهاز غير معروف');

  bool get needsFirstSetup => trusted.isEmpty && devices.isNotEmpty;

  List<NetDevice> get onlineDevices => devices.where((d) => d.online).toList();

  List<NetDevice> get intruders => trusted.isEmpty
      ? []
      : devices.where((d) => d.online && statusOf(d) == DeviceStatus.intruder).toList();

  /// المحظورين، حتى لو مش ظاهرين في قائمة الأجهزة.
  List<NetDevice> get blockedDevices => blocked
      .map((mac) => devices.firstWhere((d) => d.mac == mac,
          orElse: () => NetDevice(mac: mac, online: false)))
      .toList();

  // --------------------------------------------------------------- actions

  Future<void> _run(Future<void> Function() action) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } on RouterException catch (e) {
      error = e.message;
    } catch (e) {
      error = 'حصل خطأ: $e';
    }
    busy = false;
    await refresh();
  }

  Future<void> block(NetDevice d) => _run(() async {
        await _driver!.block(d.mac);
        trusted.remove(d.mac);
        await _save();
      });

  Future<void> unblock(NetDevice d) => _run(() => _driver!.unblock(d.mac));

  Future<void> trust(NetDevice d) async {
    trusted.add(d.mac);
    await _save();
    notifyListeners();
  }

  Future<void> untrust(NetDevice d) async {
    trusted.remove(d.mac);
    _alerted.remove(d.mac);
    await _save();
    notifyListeners();
  }

  Future<void> trustAllCurrent() async {
    trusted.addAll(devices.map((d) => d.mac));
    await _save();
    notifyListeners();
  }

  Future<void> rename(NetDevice d, String name) async {
    if (name.trim().isEmpty) {
      nicknames.remove(d.mac);
    } else {
      nicknames[d.mac] = name.trim();
    }
    await _save();
    notifyListeners();
  }

  Future<void> setAutoBlock(bool v) async {
    autoBlock = v;
    await _save();
    notifyListeners();
    if (v) await refresh();
  }

  Future<void> setRefreshSeconds(int s) async {
    refreshSeconds = s;
    await _save();
    if (connected) _startTimer();
    notifyListeners();
  }

  Future<void> reboot() async {
    await _driver?.reboot();
    await disconnect();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _newIntruders.close();
    super.dispose();
  }
}
