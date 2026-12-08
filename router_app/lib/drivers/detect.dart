import 'demo_driver.dart';
import 'http_session.dart';
import 'huawei_driver.dart';
import 'router_driver.dart';

/// بيفتح صفحة الراوتر ويحدد الموديل تلقائياً.
Future<RouterDriver> detectRouter(String host) async {
  if (host.trim().toLowerCase() == 'demo') return DemoDriver();

  final s = HttpSession('http://$host');
  String page;
  try {
    page = (await s.get('/')).toLowerCase();
  } catch (_) {
    throw RouterException(
        'مش لاقي الراوتر على $host.\nاتأكد إن الموبايل متصل بواي فاي البيت.');
  } finally {
    s.close();
  }

  if (page.contains('huawei') ||
      page.contains('getrandcount') ||
      page.contains('hg8145') ||
      page.contains('hg8245')) {
    return HuaweiDriver(host);
  }
  if (page.contains('zte') || page.contains('_type=logindata')) {
    throw RouterException(
        'الراوتر ده ZTE. لسه مش مدعوم في التطبيق — ابعتلي الموديل وهضيفه.');
  }
  if (page.contains('tp-link') || page.contains('tplink')) {
    throw RouterException(
        'الراوتر ده TP-Link. لسه مش مدعوم في التطبيق — ابعتلي الموديل وهضيفه.');
  }
  // مش متأكدين: نجرب هواوي لأنه الأشهر مع WE.
  return HuaweiDriver(host);
}
