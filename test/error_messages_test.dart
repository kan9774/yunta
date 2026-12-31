import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yunta/auth_gateway.dart';
import 'package:yunta/error_messages.dart';

void main() {
  group('mensajes de error reales', () {
    test('auth usa traducciones conocidas y conserva el motivo desconocido', () {
      expect(
        authErrorMessage(
          const AuthException('Invalid login credentials', code: 'invalid_credentials'),
        ),
        'Correo o contraseña incorrectos.',
      );
      expect(
        authErrorMessage(
          const AuthException(
            'Email rate limit exceeded',
            code: 'over_email_send_rate_limit',
          ),
        ),
        contains('Demasiados intentos'),
      );
      expect(
        authErrorMessage(
          const AuthException('Custom server reason', code: 'unexpected_failure'),
        ),
        'Custom server reason',
      );
    });

    test('PostgrestException expone el mensaje real del servidor', () {
      expect(
        realErrorMessage(
          const PostgrestException(
            message: 'No existe un grupo con el código ABCD1234.',
          ),
        ),
        'No existe un grupo con el código ABCD1234.',
      );
      expect(
        realErrorMessage(StateError('sin conexión con el servidor')),
        'sin conexión con el servidor',
      );
    });
  });
}
