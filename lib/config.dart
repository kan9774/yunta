/// Configuración pública de Supabase inyectada en compilación con:
/// `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`.
///
/// Nunca debe usarse una clave `service_role` en la app ni en el repo.
class AppConfig {
  const AppConfig({required this.supabaseUrl, required this.supabaseAnonKey});

  factory AppConfig.fromEnvironment() => const AppConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  final String supabaseUrl;
  final String supabaseAnonKey;

  String get _url => supabaseUrl.trim();
  String get _key => supabaseAnonKey.trim();

  bool get isConfigured => _url.isNotEmpty && _key.isNotEmpty;

  /// Devuelve un mensaje de error si la configuración no sirve para iniciar.
  String? get validationError {
    if (!isConfigured) {
      return 'Falta configurar SUPABASE_URL y SUPABASE_ANON_KEY con --dart-define.';
    }
    final uri = Uri.tryParse(_url);
    if (uri == null ||
        !(uri.scheme == 'https' || uri.scheme == 'http') ||
        uri.host.isEmpty) {
      return 'SUPABASE_URL no es una URL válida.';
    }
    if (_key.toLowerCase().contains('service_role')) {
      return 'No uses la clave service_role en la app: solo la anon/publishable key.';
    }
    return null;
  }
}
