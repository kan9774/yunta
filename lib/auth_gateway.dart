import 'package:supabase_flutter/supabase_flutter.dart';

import 'error_messages.dart';

class AppUser {
  const AppUser({required this.id, required this.email, required this.name});

  final String id;
  final String email;
  final String name;
}

enum SignUpOutcome { signedIn, confirmationRequired }

/// Error de autenticación con un mensaje listo para mostrar en la pantalla.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class AuthGateway {
  AppUser? get currentUser;

  Stream<AppUser?> authStateChanges();

  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
    required String name,
  });

  Future<void> signIn({required String email, required String password});

  Future<void> signOut();
}

/// Implementación real con supabase_flutter (sesión persistente incluida).
class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this._client);

  final SupabaseClient _client;

  @override
  AppUser? get currentUser => _toAppUser(_client.auth.currentUser);

  @override
  Stream<AppUser?> authStateChanges() => _client.auth.onAuthStateChange.map(
    (state) => _toAppUser(state.session?.user),
  );

  @override
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'name': name.trim()},
      );
      return response.session == null
          ? SignUpOutcome.confirmationRequired
          : SignUpOutcome.signedIn;
    } on AuthException catch (error) {
      throw AuthFailure(authErrorMessage(error));
    } catch (error) {
      throw AuthFailure(
        'No se pudo crear la cuenta: ${realErrorMessage(error)}',
      );
    }
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (error) {
      throw AuthFailure(authErrorMessage(error));
    } catch (error) {
      throw AuthFailure(
        'No se pudo iniciar sesión: ${realErrorMessage(error)}',
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (_) {
      // Si no hay red igual cerramos la sesión local.
      await _client.auth.signOut(scope: SignOutScope.local);
    }
  }

  static AppUser? _toAppUser(User? user) {
    if (user == null) return null;
    final email = user.email ?? '';
    final metadataName = user.userMetadata?['name'];
    final name = metadataName is String && metadataName.trim().isNotEmpty
        ? metadataName.trim()
        : email.split('@').first;
    return AppUser(id: user.id, email: email, name: name);
  }

}

/// Traduce los códigos conocidos de Supabase Auth y conserva el motivo real
/// del servidor cuando no hay una traducción conocida.
String authErrorMessage(AuthException error) {
  final code = error.code?.toLowerCase() ?? '';
  final message = error.message.toLowerCase();
  if (code == 'invalid_credentials' || message.contains('invalid login')) {
    return 'Correo o contraseña incorrectos.';
  }
  if (code == 'email_exists' ||
      code == 'user_already_exists' ||
      message.contains('already registered') ||
      message.contains('already been registered')) {
    return 'Ya existe una cuenta con ese correo.';
  }
  if (code == 'weak_password' || message.contains('password')) {
    return 'La contraseña es demasiado débil (mínimo 6 caracteres).';
  }
  if (code == 'email_not_confirmed' ||
      message.contains('email not confirmed')) {
    return 'Confirmá tu correo antes de iniciar sesión.';
  }
  if (code == 'over_email_send_rate_limit' ||
      code == 'over_request_rate_limit' ||
      message.contains('rate limit')) {
    return 'Demasiados intentos seguidos. Esperá un momento y probá de nuevo.';
  }
  if (code == 'email_address_invalid' ||
      code == 'validation_failed' ||
      message.contains('invalid email') ||
      message.contains('unable to validate email')) {
    return 'El correo electrónico no es válido.';
  }
  if (code == 'signup_disabled' ||
      code == 'email_provider_disabled' ||
      message.contains('signups not allowed')) {
    return 'El registro con correo está desactivado en Supabase.';
  }
  return realErrorMessage(error);
}
