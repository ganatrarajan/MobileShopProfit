import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class InstallReferrerService {
  static final InstallReferrerService _instance = InstallReferrerService._internal();
  factory InstallReferrerService() => _instance;
  InstallReferrerService._internal();

  static const MethodChannel _channel = MethodChannel('com.repairehub/install_referrer');
  static const String _keyPendingCode = 'pending_install_referral_code';
  static const String _keyChecked = 'install_referrer_checked_v1';

  Future<String?> captureReferralCodeIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_keyPendingCode);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    if (prefs.getBool(_keyChecked) == true) {
      return null;
    }

    try {
      final rawReferrer = await _channel.invokeMethod<String>('getInstallReferrer');
      await prefs.setBool(_keyChecked, true);
      final extracted = extractReferralCode(rawReferrer);
      if (extracted != null && extracted.isNotEmpty) {
        await prefs.setString(_keyPendingCode, extracted);
        return extracted;
      }
    } catch (_) {}
    return null;
  }

  Future<String?> getPendingReferralCode() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyPendingCode);
    if (saved != null && saved.isNotEmpty) {
      return saved;
    }
    return captureReferralCodeIfNeeded();
  }

  Future<void> clearPendingReferralCode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyPendingCode);
  }

  static String? extractReferralCode(String? rawReferrer) {
    if (rawReferrer == null || rawReferrer.trim().isEmpty) return null;
    final decoded = Uri.decodeComponent(rawReferrer.trim());

    // 1. Direct REF_<code> anywhere in string
    final refMatch = RegExp(r'REF_([A-Za-z0-9]+)', caseSensitive: false).firstMatch(decoded);
    if (refMatch != null && refMatch.group(1) != null) {
      return refMatch.group(1)!.toUpperCase();
    }

    // 2. Query param form: ref=<code> or referral_code=<code> or referrer=<code>
    if (decoded.contains('=')) {
      try {
        final params = Uri.splitQueryString(decoded);
        for (final key in ['referral_code', 'ref', 'referrer', 'code']) {
          final val = params[key]?.trim();
          if (val != null && val.isNotEmpty) {
            if (val.toUpperCase().startsWith('REF_')) {
              return val.substring(4).toUpperCase();
            }
            if (!val.contains('google-play') && !val.contains('organic') && val.length <= 24) {
              return val.toUpperCase();
            }
          }
        }
      } catch (_) {}
    }

    return null;
  }
}
