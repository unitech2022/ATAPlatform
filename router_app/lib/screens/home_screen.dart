import 'dart:async';

import 'package:flutter/material.dart';

import '../models/net_device.dart';
import '../services/router_controller.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});

  final RouterController controller;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  RouterController get c => widget.controller;
  StreamSubscription<NetDevice>? _sub;
  bool _askedFirstSetup = false;

  @override
  void initState() {
    super.initState();
    _sub = c.newIntruders.listen((d) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: Colors.red.shade700,
        content: Text(c.autoBlock
            ? '🚫 تم حظر جهاز غريب تلقائياً: ${c.displayName(d)}'
            : '⚠️ جهاز غريب دخل على الشبكة: ${c.displayName(d)}'),
        action: c.autoBlock
            ? null
            : SnackBarAction(
                label: 'احظره', textColor: Colors.white, onPressed: () => c.block(d)),
        duration: const Duration(seconds: 8),
      ));
    });
    c.addListener(_maybeAskFirstSetup);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAskFirstSetup());
  }

  @override
  void dispose() {
    _sub?.cancel();
    c.removeListener(_maybeAskFirstSetup);
    super.dispose();
  }

  /// أول مرة: نسأل المستخدم هل كل الأجهزة الحالية بتاعته.
  void _maybeAskFirstSetup() {
    if (_askedFirstSetup || !c.needsFirstSetup || !mounted) return;
    _askedFirstSetup = true;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('أول مرة؟'),
        content: Text(
          'فيه ${c.devices.length} جهاز ظاهرين في الراوتر دلوقتي.\n\n'
          'لو كلهم بتوعك (موبايلات البيت، اللابتوب، التليفزيون...) اضغط "كلهم بتوعي"، '
          'وبعد كده أي جهاز جديد يدخل هيتعلّم عليه إنه غريب.\n\n'
          'لو فيه جهاز مش عارفه، اضغط "هختار بنفسي" وعلّم على أجهزتك واحد واحد.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('هختار بنفسي')),
          FilledButton(
            onPressed: () {
              c.trustAllCurrent();
              Navigator.pop(ctx);
            },
            child: const Text('كلهم بتوعي'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmReboot() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة تشغيل الراوتر؟'),
        content: const Text('النت هيقطع دقيقتين تقريباً، وكل الأجهزة هتفصل وترجع تتصل.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('أيوه')),
        ],
      ),
    );
    if (ok == true) await c.reboot();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final intruders = c.intruders;
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('راوتر WE'),
                  Text(c.modelName, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'تحديث',
                  onPressed: c.busy ? null : c.refresh,
                  icon: c.busy
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    switch (v) {
                      case 'settings':
                        Navigator.push(context, MaterialPageRoute(
                            builder: (_) => SettingsScreen(controller: c)));
                      case 'reboot':
                        _confirmReboot();
                      case 'logout':
                        c.disconnect();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'settings', child: Text('الإعدادات والحماية')),
                    PopupMenuItem(value: 'reboot', child: Text('إعادة تشغيل الراوتر')),
                    PopupMenuItem(value: 'logout', child: Text('خروج')),
                  ],
                ),
              ],
              bottom: TabBar(tabs: [
                Tab(text: 'الكل (${c.onlineDevices.length})'),
                Tab(text: 'غرباء (${intruders.length})'),
                Tab(text: 'محظورين (${c.blocked.length})'),
              ]),
            ),
            body: Column(
              children: [
                if (c.error != null)
                  MaterialBanner(
                    backgroundColor: Theme.of(context).colorScheme.errorContainer,
                    content: Text(c.error!),
                    actions: [TextButton(onPressed: c.refresh, child: const Text('حاول تاني'))],
                  ),
                if (intruders.isNotEmpty)
                  _IntruderBanner(count: intruders.length, onBlockAll: () async {
                    for (final d in intruders) {
                      await c.block(d);
                    }
                  }),
                Expanded(
                  child: TabBarView(children: [
                    _DeviceList(controller: c, devices: _sorted(c.devices),
                        empty: 'مفيش أجهزة'),
                    _DeviceList(controller: c, devices: intruders,
                        empty: c.trusted.isEmpty
                            ? 'علّم على أجهزتك الأول عشان نعرف مين الغريب'
                            : 'الشبكة آمنة 👍 مفيش أجهزة غريبة'),
                    _DeviceList(controller: c, devices: c.blockedDevices,
                        empty: 'مفيش أجهزة محظورة'),
                  ]),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<NetDevice> _sorted(List<NetDevice> list) {
    int rank(NetDevice d) => switch (c.statusOf(d)) {
          DeviceStatus.intruder => d.online ? 0 : 3,
          DeviceStatus.trusted => d.online ? 1 : 4,
          DeviceStatus.blocked => 5,
        };
    return [...list]..sort((a, b) => rank(a).compareTo(rank(b)));
  }
}

class _IntruderBanner extends StatelessWidget {
  const _IntruderBanner({required this.count, required this.onBlockAll});

  final int count;
  final VoidCallback onBlockAll;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.red.shade700,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Text('فيه $count جهاز غريب متصل بالشبكة!',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          FilledButton.tonal(onPressed: onBlockAll, child: const Text('احظرهم')),
        ],
      ),
    );
  }
}

class _DeviceList extends StatelessWidget {
  const _DeviceList({required this.controller, required this.devices, required this.empty});

  final RouterController controller;
  final List<NetDevice> devices;
  final String empty;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: devices.isEmpty
          ? ListView(children: [
              const SizedBox(height: 120),
              Center(child: Text(empty, textAlign: TextAlign.center)),
            ])
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: devices.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
              itemBuilder: (_, i) => _DeviceTile(controller: controller, device: devices[i]),
            ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.controller, required this.device});

  final RouterController controller;
  final NetDevice device;

  @override
  Widget build(BuildContext context) {
    final status = controller.statusOf(device);
    final (color, label) = switch (status) {
      DeviceStatus.trusted => (Colors.green, 'جهازي'),
      DeviceStatus.intruder => controller.trusted.isEmpty
          ? (Colors.grey, 'غير محدد')
          : (Colors.red, 'غريب'),
      DeviceStatus.blocked => (Colors.blueGrey, 'محظور'),
    };
    final icon = switch (device.connection) {
      ConnectionKind.wifi => Icons.wifi,
      ConnectionKind.cable => Icons.cable,
      ConnectionKind.unknown => Icons.devices_other,
    };
    return ListTile(
      onTap: () => _showActions(context),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(icon, color: color),
      ),
      title: Text(controller.displayName(device)),
      subtitle: Text(
        [if (device.ip.isNotEmpty) device.ip, device.mac].join('  •  '),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.right,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Chip(
            label: Text(label, style: TextStyle(color: color, fontSize: 12)),
            visualDensity: VisualDensity.compact,
            side: BorderSide(color: color),
            backgroundColor: Colors.transparent,
          ),
          if (!device.online && status != DeviceStatus.blocked)
            const Text('مش متصل', style: TextStyle(fontSize: 11)),
        ],
      ),
    );
  }

  void _showActions(BuildContext context) {
    final c = controller;
    final d = device;
    final status = c.statusOf(d);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(c.displayName(d),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('IP: ${d.ip.isEmpty ? '-' : d.ip}\nMAC: ${d.mac}',
                  textDirection: TextDirection.ltr, textAlign: TextAlign.right),
            ),
            const Divider(),
            if (status != DeviceStatus.trusted && status != DeviceStatus.blocked)
              ListTile(
                leading: const Icon(Icons.verified_user, color: Colors.green),
                title: const Text('ده جهازي (موثوق)'),
                onTap: () {
                  c.trust(d);
                  Navigator.pop(ctx);
                },
              ),
            if (status == DeviceStatus.trusted)
              ListTile(
                leading: const Icon(Icons.remove_moderator_outlined),
                title: const Text('شيله من أجهزتي'),
                onTap: () {
                  c.untrust(d);
                  Navigator.pop(ctx);
                },
              ),
            if (status != DeviceStatus.blocked)
              ListTile(
                leading: const Icon(Icons.block, color: Colors.red),
                title: const Text('احظر الجهاز ده', style: TextStyle(color: Colors.red)),
                subtitle: const Text('هيتقطع عنه النت، حتى لو متصل من أكسس بوينت'),
                onTap: () {
                  c.block(d);
                  Navigator.pop(ctx);
                },
              )
            else
              ListTile(
                leading: const Icon(Icons.lock_open),
                title: const Text('فك الحظر'),
                onTap: () {
                  c.unblock(d);
                  Navigator.pop(ctx);
                },
              ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('غيّر الاسم'),
              onTap: () {
                Navigator.pop(ctx);
                _rename(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context) async {
    final field = TextEditingController(text: controller.nicknames[device.mac] ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم الجهاز'),
        content: TextField(
          controller: field,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'مثلاً: موبايل أحمد'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, field.text), child: const Text('حفظ')),
        ],
      ),
    );
    if (name != null) await controller.rename(device, name);
  }
}
