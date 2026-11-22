import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme/delfan_theme.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/app_state_controller.dart';

class DelfanApp extends StatelessWidget {
  const DelfanApp({
    super.key,
    this.enableNativePlayerEngine = true,
  });

  final bool enableNativePlayerEngine;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final isPersian = controller.isPersian;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: controller.strings.appTitle,
      theme: DelfanTheme.dark(isPersian: isPersian),
      locale: Locale(isPersian ? 'fa' : 'en'),
      supportedLocales: const [
        Locale('fa'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return Directionality(
          textDirection: isPersian ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: AppShell(
        enableNativePlayerEngine: enableNativePlayerEngine,
      ),
    );
  }
}
