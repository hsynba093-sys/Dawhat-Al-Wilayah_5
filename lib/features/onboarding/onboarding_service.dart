import 'package:shared_preferences/shared_preferences.dart';

/// حفظ حالة إتمام أو تخطي شاشة الترحيب القصيرة.
class OnboardingService {
  const OnboardingService();

  static const String seenKey = 'onboarding_seen';

  Future<bool> hasSeenWelcome() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(seenKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> markSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(seenKey, true);
    } catch (_) {
      // يستمر التطبيق بالعمل.
    }
  }
}
