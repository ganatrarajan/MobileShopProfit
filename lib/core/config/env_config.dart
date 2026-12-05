import 'package:package_info_plus/package_info_plus.dart';

class EnvConfig {
  static String get baseUrl => 'https://myrepairhub.noviqe.in/api/v1';
  // static String get baseUrl => 'http://192.168.31.211:8000/api/v1';
  // static String get baseUrl => 'http://127.0.0.1:8000/api/v1';

  /// Base Web Domain URL derived dynamically from API baseUrl
  static String get webBaseUrl => baseUrl.replaceAll('/api/v1', '');

  /// Public Legal & Policy Web Links
  static String get privacyPolicyWebUrl => '$webBaseUrl/privacy-policy';
  static String get termsWebUrl => '$webBaseUrl/terms-and-conditions';
  static String get deleteAccountWebUrl => '$webBaseUrl/delete-account';

  static const String appName = 'MyRepairHub';

  static String _currentAppVersion = '1.0.0';
  static String _buildNumber = '1';

  static String get currentAppVersion => _currentAppVersion;
  static String get buildNumber => _buildNumber;

  /// Loads the app version dynamically from the platform package info (pubspec.yaml / build config)
  static Future<void> init() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _currentAppVersion = info.version;
      _buildNumber = info.buildNumber;
    } catch (_) {}
  }
}
