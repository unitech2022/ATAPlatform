import 'package:flutter/material.dart';

import '../services/router_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final RouterController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات والحماية')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) => ListView(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.shield),
              title: const Text('حظر تلقائي للأجهزة الغريبة'),
              subtitle: const Text(
                  'أي جهاز مش متعلّم عليه "جهازي" هيتحظر أول ما التطبيق يشوفه'),
              value: c.autoBlock,
              onChanged: c.trusted.isEmpty ? null : c.setAutoBlock,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.notifications_active_outlined),
              title: const Text('إشعار لما جهاز جديد يتصل'),
              subtitle: const Text('بيظهر في شريط الإشعارات بتاع الموبايل'),
              value: c.notifyEnabled,
              onChanged: (v) async {
                final ok = await c.setNotifyEnabled(v);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text(
                          'لازم تسمح للتطبيق بالإشعارات من إعدادات الموبايل')));
                }
              },
            ),
            if (c.backgroundSupported)
              SwitchListTile(
                secondary: const Icon(Icons.nightlight_outlined),
                title: const Text('افحص والتطبيق مقفول'),
                subtitle: Text(!c.passwordSaved
                    ? 'لازم تعلّم على "افتكر كلمة السر" وانت بتسجل دخول'
                    : 'كل 15 دقيقة تقريباً، والموبايل على واي فاي البيت'),
                value: c.backgroundEnabled,
                onChanged: c.passwordSaved && c.notifyEnabled
                    ? c.setBackgroundEnabled
                    : null,
              ),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('التحديث كل'),
              trailing: DropdownButton<int>(
                value: c.refreshSeconds,
                onChanged: (v) => c.setRefreshSeconds(v!),
                items: const [
                  DropdownMenuItem(value: 15, child: Text('15 ثانية')),
                  DropdownMenuItem(value: 30, child: Text('30 ثانية')),
                  DropdownMenuItem(value: 60, child: Text('دقيقة')),
                  DropdownMenuItem(value: 300, child: Text('5 دقايق')),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: Text('أجهزتي الموثوقة: ${c.trusted.length}'),
              subtitle: const Text('علّم على كل جهاز من الشاشة الرئيسية'),
            ),
            const Divider(),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('نصايح مهمة عشان محدش يخترق الشبكة',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const _Tip(
              icon: Icons.password,
              text: 'غيّر باسورد الواي فاي لباسورد طويل (12 حرف أو أكتر) فيه أرقام وحروف. '
                  'الحظر بالـ MAC ممكن يتلف عليه، لكن الباسورد القوي هو الحماية الحقيقية.',
            ),
            const _Tip(
              icon: Icons.wifi_protected_setup,
              text: 'اقفل WPS من إعدادات الراوتر — ده أسهل طريق بيستخدمه اللي بيسرقوا الواي فاي.',
            ),
            const _Tip(
              icon: Icons.admin_panel_settings_outlined,
              text: 'غيّر باسورد صفحة الراوتر نفسها (admin) عن الباسورد اللي على الاستيكر.',
            ),
            const _Tip(
              icon: Icons.security,
              text: 'خلي نوع التشفير WPA2 أو WPA3، ومتستخدمش WEP أبداً.',
            ),
          ],
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) =>
      ListTile(leading: Icon(icon), title: Text(text, style: const TextStyle(fontSize: 14)));
}
