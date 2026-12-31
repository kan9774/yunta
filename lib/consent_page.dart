import 'package:material_ui/material_ui.dart';

/// Pantalla de consentimiento previa al primer envío de pasos.
class ConsentPage extends StatelessWidget {
  const ConsentPage({
    super.key,
    required this.onAccept,
    required this.onDecline,
  });

  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.cloud_upload_outlined,
                    size: 40,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Sincronizar tus pasos',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Antes de subir nada por primera vez, revisá qué datos se envían.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Qué se sube',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const _Bullet(
                            icon: Icons.directions_walk,
                            text: 'Tus pasos por día de los últimos 7 días: fecha local y cantidad de pasos.',
                          ),
                          const SizedBox(height: 10),
                          const _Bullet(
                            icon: Icons.person_outline,
                            text: 'Se asocian a tu cuenta (correo y nombre visible).',
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'Para qué',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const _Bullet(
                            icon: Icons.backup_outlined,
                            text: 'Guardar un respaldo de tus pasos en tu cuenta y, más adelante, compartirlos con tu grupo. Todavía no hay grupos ni ranking.',
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'Qué NO se sube',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const _Bullet(
                            icon: Icons.location_off_outlined,
                            text: 'Nada de ubicación/GPS, contactos, salud de HealthKit ni otros datos.',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Si elegís «Ahora no», no se sube nada: los pasos siguen solo en este iPhone y podés activarlo más tarde.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('consent-accept'),
                      onPressed: onAccept,
                      icon: const Icon(Icons.check),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Aceptar y sincronizar'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      key: const Key('consent-decline'),
                      onPressed: onDecline,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Ahora no'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
      ],
    );
  }
}
