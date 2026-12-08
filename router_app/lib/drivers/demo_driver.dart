import '../models/net_device.dart';
import 'router_driver.dart';

/// راوتر وهمي لتجربة التطبيق من غير راوتر حقيقي.
class DemoDriver implements RouterDriver {
  final Set<String> _blocked = {};
  int _calls = 0;

  @override
  String get modelName => 'وضع التجربة';

  @override
  Future<void> login(String username, String password) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  @override
  Future<List<NetDevice>> connectedDevices() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _calls++;
    return [
      NetDevice(mac: 'A4:5E:60:11:22:33', ip: '192.168.1.2', hostName: 'iPhone', connection: ConnectionKind.wifi),
      NetDevice(mac: '3C:28:6D:44:55:66', ip: '192.168.1.3', hostName: 'Galaxy-S24', connection: ConnectionKind.wifi),
      NetDevice(mac: '00:1A:2B:77:88:99', ip: '192.168.1.4', hostName: 'DESKTOP-PC', connection: ConnectionKind.cable),
      NetDevice(mac: '70:3A:CB:12:34:56', ip: '192.168.1.5', hostName: 'Smart-TV', online: false, connection: ConnectionKind.wifi),
      // جهاز غريب بيظهر بعد أول تحديث.
      if (_calls > 1)
        NetDevice(mac: 'DE:AD:BE:EF:00:01', ip: '192.168.1.23', hostName: 'android-7f3a', connection: ConnectionKind.wifi),
    ].where((d) => !_blocked.contains(d.mac) || !d.online).toList();
  }

  @override
  Future<Set<String>> blockedMacs() async => {..._blocked};

  @override
  Future<void> block(String mac) async => _blocked.add(mac);

  @override
  Future<void> unblock(String mac) async => _blocked.remove(mac);

  @override
  Future<void> reboot() async {}

  @override
  Future<void> logout() async {}
}
