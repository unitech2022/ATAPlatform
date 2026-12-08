import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/background_check.dart';
import 'services/credential_store.dart';
import 'services/notifier.dart';
import 'services/router_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final notifier = Notifier();
  final background = BackgroundScheduler();
  try {
    await notifier.init();
    await background.init();
  } catch (_) {
    // التطبيق يكمل عادي من غير إشعارات لو حصلت مشكلة.
  }
  final controller = RouterController(
    notifier: notifier,
    credentials: CredentialStore(),
    background: background,
  );
  await controller.load();
  runApp(RouterApp(controller: controller));
}

class RouterApp extends StatelessWidget {
  const RouterApp({super.key, required this.controller});

  final RouterController controller;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF5B2C83); // بنفسجي قريب من لون WE
    return MaterialApp(
      title: 'راوتر WE',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true),
      darkTheme: ThemeData(
          colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.dark),
      home: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => controller.connected
            ? HomeScreen(controller: controller)
            : LoginScreen(controller: controller),
      ),
    );
  }
}
