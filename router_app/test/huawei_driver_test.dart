import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:we_router_app/drivers/detect.dart';
import 'package:we_router_app/drivers/huawei_driver.dart';
import 'package:we_router_app/drivers/router_driver.dart';

/// سيرفر بيقلّد راوتر هواوي HG8145V5 عشان نختبر الكود من غير راوتر حقيقي.
class FakeState {
  final wlan = <String>[];
  final lan = <String>[];
  final enabled = <String>{};
}

Future<HttpServer> fakeHuawei(FakeState st, {bool lanFilter = true, bool https = false}) async {
  final blocked = st.wlan;
  // شهادة self-signed للاختبار بس (زي اللي الراوتر الحقيقي بيستخدمها).
  final server = https
      ? await HttpServer.bindSecure(
          InternetAddress.loopbackIPv4,
          0,
          SecurityContext()
            ..useCertificateChain('test/fixtures/test_cert.pem')
            ..usePrivateKey('test/fixtures/test_key.pem'))
      : await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final body = await utf8.decoder.bind(req).join();
    final form = Uri.splitQueryString(body);
    final cookie = req.headers.value('cookie') ?? '';
    final loggedIn = cookie.contains('sid=abc');
    final res = req.response;
    final path = req.uri.path;
    if (path == '/') {
      res.write('<title>HUAWEI DN8245V</title>');
    } else if (path == '/asp/GetRandCount.asp') {
      res.write('﻿tok123');
    } else if (path == '/login.cgi') {
      if (form['UserName'] == 'admin' &&
          form['PassWord'] == base64.encode(utf8.encode('secret')) &&
          form['x.X_HW_Token'] == 'tok123') {
        res.headers.add('set-cookie', 'Cookie=sid=abc:Language:english:id=1;path=/');
      }
      res.write('<script>window.location="/index.asp";</script>');
    } else if (!loggedIn && path != '/') {
      res.write('<form action="login.cgi">');
    } else if (path == '/html/bbsp/common/GetLanUserDevInfo.asp') {
      res.write(r'''var UserDevinfo = new Array(
new USERDevice("InternetGatewayDevice\x2eLANDevice\x2e1\x2eX_HW_UserDev\x2e1","192\x2e168\x2e1\x2e5","a4\x3a5e\x3a60\x3a11\x3a22\x3a33","SSID1","DHCP","Phone","Online","WIFI","1\x3a20\x3a33","iPhone\x2dAhmed","",""),
new USERDevice("InternetGatewayDevice\x2eLANDevice\x2e1\x2eX_HW_UserDev\x2e2","192\x2e168\x2e1\x2e9","00\x3a1a\x3a2b\x3a77\x3a88\x3a99","LAN1","DHCP","PC","Offline","ETH","--","DESKTOP\x2d1","",""),
null);''');
    } else if (path == '/html/bbsp/wlanmacfilter/wlanmacfilter.asp') {
      res.write('<input type="hidden" name="onttoken" id="hwonttoken" value="act999">\n');
      for (var i = 0; i < blocked.length; i++) {
        res.write('new stMacFilter("InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.X_HW_WlanMacFilter.${i + 1}","${blocked[i]}"),\n');
      }
    } else if (path == '/html/bbsp/macfilter/macfilter.asp') {
      if (!lanFilter) {
        res.statusCode = 404;
      } else {
        res.write('<input type="hidden" name="onttoken" id="hwonttoken" value="act999">\n');
        for (var i = 0; i < st.lan.length; i++) {
          res.write('new stMacFilter("InternetGatewayDevice.X_HW_Security.MacFilter.${i + 1}","${st.lan[i]}"),\n');
        }
      }
    } else if (path == '/set.cgi') {
      if (lanFilter) expect(form['x.X_HW_Token'], 'act999');
      st.enabled.addAll(form.keys.where((k) => k.endsWith('FilterRight')));
    } else if (path == '/addcfg.cgi') {
      if (lanFilter) expect(form['x.X_HW_Token'], 'act999');
      final x = req.uri.queryParameters['x']!;
      if (x.contains('WLANConfiguration.1.')) blocked.add(form['x.SourceMACAddress']!);
      if (x == 'InternetGatewayDevice.X_HW_Security.MacFilter' && lanFilter) {
        st.lan.add(form['x.SourceMACAddress']!);
      }
    } else if (path == '/del.cgi') {
      if (lanFilter) expect(form['x.X_HW_Token'], 'act999');
      final key = form.keys.firstWhere((k) => k.startsWith('InternetGatewayDevice'));
      final list = key.contains('X_HW_Security') ? st.lan : st.wlan;
      list.removeAt(int.parse(key.split('.').last) - 1);
    }
    await res.close();
  });
  return server;
}

void main() {
  test('login, list devices, block and unblock', () async {
    final st = FakeState();
    final server = await fakeHuawei(st);
    final d = HuaweiDriver('127.0.0.1:${server.port}');

    await expectLater(d.login('admin', 'wrong'), throwsA(isA<RouterException>()));
    await d.login('admin', 'secret');

    final devices = await d.connectedDevices();
    expect(devices.length, 2);
    expect(devices[0].mac, 'A4:5E:60:11:22:33');
    expect(devices[0].ip, '192.168.1.5');
    expect(devices[0].hostName, 'iPhone-Ahmed');
    expect(devices[0].online, isTrue);
    expect(devices[1].online, isFalse);
    expect(devices[1].hostName, 'DESKTOP-1');

    expect(await d.blockedMacs(), isEmpty);
    await d.block('a4-5e-60-11-22-33');
    expect(await d.blockedMacs(), {'A4:5E:60:11:22:33'});
    // اتحظر من النت كله ومن الواي فاي، والفلترين اشتغلوا.
    expect(st.lan, ['A4:5E:60:11:22:33']);
    expect(st.wlan, ['A4:5E:60:11:22:33']);
    expect(st.enabled, {'x.MacFilterRight', 'x.WlanMacFilterRight'});

    // حظر جهاز تاني، وفك حظر الأول بس.
    await d.block('00:1A:2B:77:88:99');
    await d.unblock('A4:5E:60:11:22:33');
    expect(await d.blockedMacs(), {'00:1A:2B:77:88:99'});
    expect(st.lan, ['00:1A:2B:77:88:99']);
    await d.unblock('00:1A:2B:77:88:99');
    expect(await d.blockedMacs(), isEmpty);
    expect(st.lan, isEmpty);

    await server.close(force: true);
  });

  test('router without internet MAC filter: blocks Wi-Fi and warns', () async {
    final st = FakeState();
    final server = await fakeHuawei(st, lanFilter: false);
    final d = HuaweiDriver('127.0.0.1:${server.port}');
    await d.login('admin', 'secret');

    await expectLater(
        d.block('A4:5E:60:11:22:33'),
        throwsA(isA<RouterException>()
            .having((e) => e.message, 'message', contains('واي فاي الراوتر بس'))));
    expect(st.wlan, ['A4:5E:60:11:22:33']);
    expect(await d.blockedMacs(), {'A4:5E:60:11:22:33'});
    await server.close(force: true);
  });

  test('https router with self-signed certificate (DN8245V)', () async {
    final st = FakeState();
    final server = await fakeHuawei(st, https: true);
    // المستخدم بيكتب العنوان بس، والتطبيق بيجرب https الأول.
    final d = await detectRouter('127.0.0.1:${server.port}');
    expect(d, isA<HuaweiDriver>());
    await d.login('admin', 'secret');
    expect((await d.connectedDevices()).length, 2);
    await d.block('A4:5E:60:11:22:33');
    expect(st.lan, ['A4:5E:60:11:22:33']);
    await server.close(force: true);
  });

  test('old http router is still detected', () async {
    final server = await fakeHuawei(FakeState());
    final d = await detectRouter('127.0.0.1:${server.port}');
    await d.login('admin', 'secret');
    expect((await d.connectedDevices()).length, 2);
    await server.close(force: true);
  });
}
