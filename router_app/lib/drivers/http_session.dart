import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// عميل HTTP بسيط بيحفظ الكوكيز (الراوترات بتعتمد على كوكي الجلسة).
class HttpSession {
  HttpSession(this.baseUrl);

  final String baseUrl;
  final http.Client _client = http.Client();
  final Map<String, String> cookies = {};
  static const _timeout = Duration(seconds: 10);

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Map<String, String> _headers([Map<String, String>? extra]) => {
        if (cookies.isNotEmpty)
          'Cookie': cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
        'Referer': '$baseUrl/',
        ...?extra,
      };

  Future<String> get(String path) async {
    final res = await _client
        .get(_uri(path), headers: _headers())
        .timeout(_timeout);
    _storeCookies(res);
    return _decode(res);
  }

  Future<String> post(String path, Map<String, String> form,
      {Map<String, String>? headers}) async {
    final res = await _client
        .post(_uri(path),
            headers: _headers({
              'Content-Type': 'application/x-www-form-urlencoded',
              ...?headers,
            }),
            body: form)
        .timeout(_timeout);
    _storeCookies(res);
    return _decode(res);
  }

  String _decode(http.Response res) {
    // بعض الراوترات بترجع BOM في أول الرد.
    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    return body.replaceFirst('﻿', '');
  }

  void _storeCookies(http.Response res) {
    final raw = res.headers['set-cookie'];
    if (raw == null) return;
    const attrs = {'path', 'expires', 'domain', 'max-age', 'samesite'};
    for (final m in RegExp(r'(?:^|,)\s*([^=;,\s]+)=([^;]*)').allMatches(raw)) {
      final name = m.group(1)!;
      if (attrs.contains(name.toLowerCase())) continue;
      cookies[name] = m.group(2)!;
    }
  }

  void close() => _client.close();
}
