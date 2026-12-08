import 'package:flutter/material.dart';

import '../drivers/router_driver.dart';
import '../services/router_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.controller});

  final RouterController controller;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final _host = TextEditingController(text: widget.controller.host);
  late final _user = TextEditingController(text: widget.controller.username);
  late final _pass = TextEditingController(text: widget.controller.savedPassword ?? '');
  late bool _remember = widget.controller.passwordSaved;
  bool _loading = false;
  bool _showPass = false;
  String? _error;

  Future<void> _login({bool demo = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.controller
          .connect(demo ? 'demo' : _host.text, _user.text, _pass.text,
              remember: !demo && _remember);
    } on RouterException catch (e) {
      _error = e.message;
    } catch (e) {
      _error = 'حصل خطأ: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.router_rounded, size: 72, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text('التحكم في راوتر WE',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    'لازم تكون متصل بواي فاي الراوتر.\n'
                    'اسم المستخدم وكلمة السر مكتوبين على الاستيكر اللي تحت الراوتر.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _host,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'عنوان الراوتر',
                      prefixIcon: Icon(Icons.lan_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _user,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'اسم المستخدم',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pass,
                    obscureText: !_showPass,
                    textDirection: TextDirection.ltr,
                    onSubmitted: (_) => _login(),
                    decoration: InputDecoration(
                      labelText: 'كلمة السر',
                      prefixIcon: const Icon(Icons.lock_outline),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _showPass = !_showPass),
                      ),
                    ),
                  ),
                  CheckboxListTile(
                    value: _remember,
                    onChanged: (v) => setState(() => _remember = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('افتكر كلمة السر'),
                    subtitle: const Text('لازم عشان الإشعارات توصلك والتطبيق مقفول'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Card(
                      color: theme.colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_error!,
                            style: TextStyle(color: theme.colorScheme.onErrorContainer)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _loading ? null : _login,
                    icon: _loading
                        ? const SizedBox(
                            width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.login),
                    label: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('دخول'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _loading ? null : () => _login(demo: true),
                    child: const Text('جرّب التطبيق من غير راوتر'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
