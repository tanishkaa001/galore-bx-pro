import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ble/ble_log.dart';
import 'mk/mk_registry.dart';
import 'ui/pages/ble_scan_page.dart';
import 'ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Copy Bluetooth log lines into the app so they can be seen on the phone.
  final originalDebugPrint = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null && message.startsWith('[BXP-Nordic]')) {
      BleLog.add(message);
    }
    originalDebugPrint(message, wrapWidth: wrapWidth);
  };
  SystemChrome.setSystemUIOverlayStyle(AppTheme.systemOverlayStyle);
  await MkRegistry.load();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
    debugShowCheckedModeBanner: false,
      title: 'Galore BX Pro',
      theme: AppTheme.materialTheme,
      builder: AppTheme.chromeBuilder,
      home: const BleScanPage(),
    );
  }
}
