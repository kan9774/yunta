import 'package:shared_preferences/shared_preferences.dart';

enum ConsentStatus { unknown, granted, denied }

/// Guarda en el dispositivo si el usuario aceptó subir sus pasos por día.
abstract interface class ConsentStore {
  Future<ConsentStatus> statusFor(String userId);

  Future<void> setStatus(String userId, ConsentStatus status);
}

class SharedPreferencesConsentStore implements ConsentStore {
  const SharedPreferencesConsentStore();

  static const _prefix = 'yunta.consent.v1.';

  @override
  Future<ConsentStatus> statusFor(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return switch (prefs.getString('$_prefix$userId')) {
      'granted' => ConsentStatus.granted,
      'denied' => ConsentStatus.denied,
      _ => ConsentStatus.unknown,
    };
  }

  @override
  Future<void> setStatus(String userId, ConsentStatus status) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_prefix$userId';
    switch (status) {
      case ConsentStatus.granted:
        await prefs.setString(key, 'granted');
      case ConsentStatus.denied:
        await prefs.setString(key, 'denied');
      case ConsentStatus.unknown:
        await prefs.remove(key);
    }
  }
}
