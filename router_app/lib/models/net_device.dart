/// جهاز متصل بالراوتر.
class NetDevice {
  NetDevice({
    required this.mac,
    this.ip = '',
    this.hostName = '',
    this.online = true,
    this.connection = ConnectionKind.unknown,
  });

  /// عنوان MAC بحروف كبيرة ومفصول بـ ":" (مثلاً AA:BB:CC:DD:EE:FF).
  final String mac;
  final String ip;
  final String hostName;
  final bool online;
  final ConnectionKind connection;

  static String normalizeMac(String raw) {
    final hex = raw.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toUpperCase();
    if (hex.length != 12) return raw.toUpperCase();
    return List.generate(6, (i) => hex.substring(i * 2, i * 2 + 2)).join(':');
  }
}

enum ConnectionKind { wifi, cable, unknown }
