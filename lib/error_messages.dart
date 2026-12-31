import 'package:supabase_flutter/supabase_flutter.dart';

/// Devuelve el motivo real de un error, sin reemplazarlo por un texto genérico.
String realErrorMessage(Object error) {
  if (error is AuthException) {
    final message = error.message.trim();
    if (message.isNotEmpty) return message;
    final code = error.code?.trim();
    if (code != null && code.isNotEmpty) return 'Error de autenticación ($code).';
    return 'Error de autenticación (${error.statusCode ?? 'desconocido'}).';
  }
  if (error is PostgrestException) {
    final message = error.message.trim();
    final details = error.details?.toString().trim() ?? '';
    if (message.isNotEmpty && details.isNotEmpty && !message.contains(details)) {
      return '$message ($details)';
    }
    if (message.isNotEmpty) return message;
    if (details.isNotEmpty) return details;
    final hint = error.hint?.trim();
    if (hint != null && hint.isNotEmpty) return hint;
    final code = error.code?.trim();
    if (code != null && code.isNotEmpty) return 'Error de Supabase ($code).';
    return 'Error de Supabase.';
  }
  final text = error.toString().trim();
  for (final prefix in const [
    'Exception: ',
    'Error: ',
    'StateError: ',
    'Bad state: ',
  ]) {
    if (text.startsWith(prefix)) {
      final withoutPrefix = text.substring(prefix.length).trim();
      if (withoutPrefix.isNotEmpty) return withoutPrefix;
    }
  }
  if (text.isNotEmpty) return text;
  return 'Error desconocido.';
}
