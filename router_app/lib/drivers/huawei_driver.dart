import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/net_device.dart';
import 'http_session.dart';
import 'router_driver.dart';

/// روابط صفحات راوتر هواوي (HG8145V5 / HG8245 / DN8245 من WE).
///
/// لو حاجة مش شغالة على الفيرموير بتاعك: افتح 192.168.1.1 من كروم على
/// الكمبيوتر، اضغط F12 ← Network، اعمل الحركة من الصفحة (مثلاً إضافة MAC
/// Filter) وشوف الرابط والبيانات اللي اتبعتت، وعدّل القيم هنا.
class HuaweiEndpoints {
  static const randCount = '/asp/GetRandCount.asp';
  static const login = '/login.cgi';
  static const logout = '/logout.cgi?RequestFile=html/logout.html';
  static const devices = [
    '/html/bbsp/common/GetLanUserDevInfo.asp',
    '/html/bbsp/common/getlanuserinfo.asp',
  ];
  static const macFilterPage = '/html/bbsp/wlanmacfilter/wlanmacfilter.asp';
  static const macFilterRequestFile = 'html/bbsp/wlanmacfilter/wlanmacfilter.asp';

  /// شبكات الواي فاي: 1 = 2.4GHz ، 5 = 5GHz (في أغلب الموديلات).
  static const wlanIndexes = [1, 5];
  static String macFilterObject(int wlan) =>
      'InternetGatewayDevice.LANDevice.1.WLANConfiguration.$wlan.X_HW_WlanMacFilter';

  static const securityObject = 'InternetGatewayDevice.X_HW_Security';
  static const rebootObject = 'InternetGatewayDevice.X_HW_DEBUG.SMP.DM.ResetBoard';
  static const rebootRequestFile = 'html/ssmp/devmanage/cmccdevicereset.asp';
}

class HuaweiDriver implements RouterDriver {
  HuaweiDriver(String host) : _s = HttpSession('http://$host');

  final HttpSession _s;

  @override
  String get modelName => 'Huawei (HG8145V5 / HG8245)';

  static final _macRe = RegExp(r'([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}');
  static final _ipRe = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

  // ---------------------------------------------------------------- login

  Future<String> _randToken() async =>
      (await _s.post(HuaweiEndpoints.randCount, {})).trim();

  @override
  Future<void> login(String username, String password) async {
    // الفيرموير القديم بيبعت الباسورد base64، والأحدث base64(sha256).
    final encodings = [
      base64.encode(utf8.encode(password)),
      base64.encode(utf8.encode(sha256.convert(utf8.encode(password)).toString())),
    ];
    for (final encoded in encodings) {
      _s.cookies
        ..clear()
        ..['Cookie'] = 'body:Language:english:id=-1';
      try {
        await _s.get('/');
        final token = await _randToken();
        await _s.post(HuaweiEndpoints.login, {
          'UserName': username,
          'PassWord': encoded,
          'Language': 'english',
          'x.X_HW_Token': token,
        });
      } catch (_) {
        throw RouterException('مش قادر أوصل للراوتر. اتأكد إنك متصل بشبكة الواي فاي بتاعته.');
      }
      if ((_s.cookies['Cookie'] ?? '').contains('sid=')) return;
    }
    throw RouterException('اسم المستخدم أو كلمة السر غلط.');
  }

  /// توكن الحماية اللي لازم يتبعت مع أي تعديل.
  Future<String> _actionToken() async {
    final page = await _s.get(HuaweiEndpoints.macFilterPage);
    final m = RegExp(r'''hwonttoken["']?\s+value=["']([^"']+)''').firstMatch(page) ??
        RegExp(r'''onttoken["']?\s*(?:value)?\s*[=:]\s*["']([^"']+)''').firstMatch(page);
    return m?.group(1) ?? await _randToken();
  }

  // -------------------------------------------------------------- parsing

  /// صفحات هواوي بترجع بيانات جوه JavaScript بالشكل:
  ///   new USERDevice("...","192\x2e168\x2e1\x2e5","aa\x3abb...",...)
  /// الدالة دي بتطلع كل الاستدعاءات دي كقوائم نصوص.
  static List<List<String>> _jsObjects(String body, [String? ctor]) {
    final re = RegExp('new\\s+${ctor ?? r'\w+'}\\s*\\(([^)]*)\\)');
    return re.allMatches(body).map((m) {
      return RegExp(r'"((?:[^"\\]|\\.)*)"')
          .allMatches(m.group(1)!)
          .map((a) => _unescape(a.group(1)!))
          .toList();
    }).toList();
  }

  static String _unescape(String s) => s.replaceAllMapped(
        RegExp(r'\\x([0-9A-Fa-f]{2})|\\(.)'),
        (m) => m.group(1) != null
            ? String.fromCharCode(int.parse(m.group(1)!, radix: 16))
            : m.group(2)!,
      );

  @override
  Future<List<NetDevice>> connectedDevices() async {
    for (final path in HuaweiEndpoints.devices) {
      String body;
      try {
        body = await _s.get(path);
      } catch (_) {
        continue;
      }
      if (body.contains('login.cgi') || body.contains('loginbutton')) {
        throw RouterException('انتهت الجلسة، سجّل دخول تاني.');
      }
      final list = <NetDevice>[];
      for (final f in _jsObjects(body)) {
        final mac = f.firstWhere((x) => _macRe.hasMatch(x) && x.length <= 17,
            orElse: () => '');
        if (mac.isEmpty) continue;
        final ip = f.firstWhere((x) => _ipRe.hasMatch(x), orElse: () => '');
        final lower = f.map((x) => x.toLowerCase()).toList();
        final online = !lower.contains('offline');
        final conn = lower.any((x) => x.contains('wifi') || x.startsWith('ssid'))
            ? ConnectionKind.wifi
            : lower.any((x) => x.startsWith('eth') || x.startsWith('lan'))
                ? ConnectionKind.cable
                : ConnectionKind.unknown;
        // اسم الجهاز: أول نص "عادي" مش IP ولا MAC ولا كلمة معروفة.
        const known = {
          'online', 'offline', 'dhcp', 'static', 'wifi', 'eth', 'pc', 'phone',
          'pad', 'stb', 'camera', 'other', '--', '',
        };
        bool isName(String x) =>
            !known.contains(x.toLowerCase()) &&
            !_ipRe.hasMatch(x) &&
            !_macRe.hasMatch(x) &&
            !x.startsWith('InternetGatewayDevice') &&
            !RegExp(r'^(ssid|lan|eth|wlan)\d*$', caseSensitive: false).hasMatch(x) &&
            !RegExp(r'^[\d:\-\s]+$').hasMatch(x);
        // الترتيب المعتاد في هواوي: domain, IP, MAC, Port, IpType, DevType,
        // Status, PortType, Time, HostName ...
        final name = f.length > 9 && isName(f[9])
            ? f[9]
            : f.skip(3).firstWhere(isName, orElse: () => '');
        list.add(NetDevice(
          mac: NetDevice.normalizeMac(mac),
          ip: ip,
          hostName: name,
          online: online,
          connection: conn,
        ));
      }
      if (list.isNotEmpty || body.contains('USERDevice')) return list;
    }
    throw RouterException('مش قادر أقرا قائمة الأجهزة من الراوتر ده.');
  }

  /// MAC ← المسار بتاعه في الراوتر (محتاجينه عشان نشيل الحظر).
  Future<Map<String, List<String>>> _blockedEntries() async {
    final body = await _s.get(HuaweiEndpoints.macFilterPage);
    final result = <String, List<String>>{};
    for (final f in _jsObjects(body)) {
      final path = f.firstWhere(
          (x) => x.startsWith('InternetGatewayDevice') && x.contains('MacFilter'),
          orElse: () => '');
      final mac = f.firstWhere((x) => _macRe.hasMatch(x), orElse: () => '');
      if (path.isEmpty || mac.isEmpty) continue;
      result.putIfAbsent(NetDevice.normalizeMac(mac), () => []).add(path);
    }
    return result;
  }

  @override
  Future<Set<String>> blockedMacs() async => (await _blockedEntries()).keys.toSet();

  @override
  Future<void> block(String mac) async {
    mac = NetDevice.normalizeMac(mac);
    var token = await _actionToken();
    // تشغيل فلتر الـ MAC على وضع "القائمة السوداء" (Blacklist).
    await _s.post(
      '/set.cgi?x=${HuaweiEndpoints.securityObject}'
      '&RequestFile=${HuaweiEndpoints.macFilterRequestFile}',
      {'x.WlanMacFilterRight': '1', 'x.WlanMacFilterPolicy': '0', 'x.X_HW_Token': token},
    );
    for (final wlan in HuaweiEndpoints.wlanIndexes) {
      token = await _actionToken();
      try {
        await _s.post(
          '/addcfg.cgi?x=${HuaweiEndpoints.macFilterObject(wlan)}'
          '&RequestFile=${HuaweiEndpoints.macFilterRequestFile}',
          {'x.SourceMACAddress': mac, 'x.X_HW_Token': token},
        );
      } catch (_) {
        // شبكة 5GHz ممكن تكون مش موجودة في بعض الموديلات.
      }
    }
    if (!(await blockedMacs()).contains(mac)) {
      throw RouterException(
          'الراوتر مقبلش الحظر. ممكن الفيرموير مختلف — شوف ملف huawei_driver.dart.');
    }
  }

  @override
  Future<void> unblock(String mac) async {
    final paths = (await _blockedEntries())[NetDevice.normalizeMac(mac)] ?? [];
    for (final path in paths) {
      final token = await _actionToken();
      await _s.post(
        '/del.cgi?RequestFile=${HuaweiEndpoints.macFilterRequestFile}',
        {path: '', 'x.X_HW_Token': token},
      );
    }
  }

  @override
  Future<void> reboot() async {
    final token = await _actionToken();
    await _s.post(
      '/set.cgi?x=${HuaweiEndpoints.rebootObject}'
      '&RequestFile=${HuaweiEndpoints.rebootRequestFile}',
      {'x.X_HW_Token': token},
    );
  }

  @override
  Future<void> logout() async {
    try {
      await _s.post(HuaweiEndpoints.logout, {'x.X_HW_Token': await _actionToken()});
    } catch (_) {}
    _s.close();
  }
}
