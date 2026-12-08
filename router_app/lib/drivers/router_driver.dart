import '../models/net_device.dart';

/// واجهة موحدة لأي راوتر. كل موديل (هواوي، ZTE، TP-Link...) له تنفيذ خاص.
abstract class RouterDriver {
  String get modelName;

  /// تسجيل الدخول لصفحة إعدادات الراوتر. ترمي [RouterException] لو فشل.
  Future<void> login(String username, String password);

  /// كل الأجهزة اللي الراوتر شايفها (المتصلة وغير المتصلة).
  Future<List<NetDevice>> connectedDevices();

  /// عناوين MAC المحظورة حالياً في الراوتر.
  Future<Set<String>> blockedMacs();

  Future<void> block(String mac);
  Future<void> unblock(String mac);
  Future<void> reboot();
  Future<void> logout();
}

class RouterException implements Exception {
  RouterException(this.message);
  final String message;
  @override
  String toString() => message;
}
