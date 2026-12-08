import 'demo_driver.dart';
import 'http_session.dart';
import 'huawei_driver.dart';
import 'router_driver.dart';

/// بيفتح صفحة الراوتر ويحدد الموديل تلقائياً.
Future<RouterDriver> detectRouter(String host) async {
  if (host.trim().toLowerCase() == 'demo') return DemoDriver();

  host = host.trim().replaceFirst(RegExp(r'/+$'), '');
  // راوترات WE الجديدة (زي DN8245V) بتشتغل https، والقديمة http.
  final candidates =
      host.contains('://') ? [host] : ['https://$host', 'http://$host'];
  String? page;
  var baseUrl = candidates.first;
  for (final url in candidates) {
    final s = HttpSession(url);
    try {
      page = (await s.get('/')).toLowerCase();
      baseUrl = url;
      break;
    } catch (_) {
      // نجرب اللي بعده.
    } finally {
      s.close();
    }
  }
  if (page == null) {
    throw RouterException(
        'مش لاقي الراوتر على $host.\nاتأكد إن الموبايل متصل بواي فاي البيت.');
  }

  if (page.contains('huawei') ||
      page.contains('getrandcount') ||
      page.contains('dn8245') ||
      page.contains('hg8145') ||
      page.contains('hg8245')) {
    return HuaweiDriver(baseUrl);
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
  return HuaweiDriver(baseUrl);
}
