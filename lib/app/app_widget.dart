import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'theme/app_theme.dart';
import 'widgets/taos_splash_view.dart';

class AppWidget extends StatefulWidget {
  const AppWidget({super.key});

  @override
  State<AppWidget> createState() => _AppWidgetState();
}

class _AppWidgetState extends State<AppWidget> {
  bool _showMobileStartupSplash = !kIsWeb;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      Future.delayed(const Duration(milliseconds: 1600), () {
        if (mounted) {
          setState(() {
            _showMobileStartupSplash = false;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.themeModeNotifier,
      builder: (context, themeMode, _) {
        return MaterialApp.router(
          title: 'TAOS CRM',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          routeInformationParser: Modular.routeInformationParser,
          routerDelegate: Modular.routerDelegate,
          builder: (context, child) {
            final appContent = child ?? const SizedBox.shrink();
            if (kIsWeb) return appContent;

            return Stack(
              children: [
                appContent,
                IgnorePointer(
                  ignoring: !_showMobileStartupSplash,
                  child: AnimatedOpacity(
                    opacity: _showMobileStartupSplash ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOut,
                    child: const TaosSplashView(),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
