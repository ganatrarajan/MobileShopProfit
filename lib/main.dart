import 'package:flutter/material.dart';
import 'core/config/env_config.dart';
import 'core/routes/app_routes.dart';
import 'core/services/install_referrer_service.dart';
import 'core/services/profit_visibility_service.dart';
import 'core/storage/preferences_storage.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_notifier.dart';
import 'core/widgets/app_lock_verify_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EnvConfig.init();
  await ProfitVisibilityService().init();
  InstallReferrerService().captureReferralCodeIfNeeded();
  runApp(const MobileShopProfitApp());
}

class AppFocusObserver extends NavigatorObserver {
  void _unfocus() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    _unfocus();
    super.didPop(route, previousRoute);
  }

  @override
  void didPush(Route route, Route? previousRoute) {
    _unfocus();
    super.didPush(route, previousRoute);
  }

  @override
  void didRemove(Route route, Route? previousRoute) {
    _unfocus();
    super.didRemove(route, previousRoute);
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    _unfocus();
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}

class MobileShopProfitApp extends StatefulWidget {
  const MobileShopProfitApp({super.key});

  @override
  State<MobileShopProfitApp> createState() => _MobileShopProfitAppState();
}

class _MobileShopProfitAppState extends State<MobileShopProfitApp> with WidgetsBindingObserver {
  final PreferencesStorage _prefs = PreferencesStorage();
  bool _needsLockOnResume = false;
  bool _isLockShowing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _needsLockOnResume = true;
    } else if (state == AppLifecycleState.resumed) {
      if (_needsLockOnResume && !_isLockShowing) {
        _checkAndShowAppLock();
      }
    }
  }

  Future<void> _checkAndShowAppLock() async {
    _needsLockOnResume = false;
    final bool isLockEnabled = await _prefs.isAppLockEnabled();

    if (isLockEnabled && AppRoutes.navigatorKey.currentContext != null) {
      _isLockShowing = true;
      await AppRoutes.navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const AppLockVerifyScreen()),
      );
      _isLockShowing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeNotifier.instance,
      builder: (context, mode, child) {
        return MaterialApp(
          title: 'MyRepairHub',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: mode,
          navigatorKey: AppRoutes.navigatorKey,
          initialRoute: AppRoutes.splash,
          onGenerateRoute: AppRoutes.generateRoute,
          navigatorObservers: [AppFocusObserver()],
        );
      },
    );
  }
}
