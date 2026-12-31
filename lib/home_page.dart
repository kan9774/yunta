import 'package:material_ui/material_ui.dart';

import 'formatting.dart';
import 'pedometer_service.dart';
import 'sync_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.service,
    this.accountName,
    this.onSignOut,
    this.syncEnabled = false,
    this.syncOutcome,
    this.syncing = false,
    this.onEnableSync,
    this.onRetrySync,
    this.onRefreshed,
  });

  final PedometerService service;
  final String? accountName;
  final VoidCallback? onSignOut;
  final bool syncEnabled;
  final SyncOutcome? syncOutcome;
  final bool syncing;
  final VoidCallback? onEnableSync;
  final VoidCallback? onRetrySync;
  final VoidCallback? onRefreshed;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<DailySteps>? _days;
  DateTime? _updatedAt;
  PedometerException? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  Future<void> _refresh({bool userInitiated = false}) async {
    setState(() => _loading = true);
    try {
      final days = await widget.service.fetchLast7Days();
      if (!mounted) return;
      setState(() {
        _days = days;
        _updatedAt = DateTime.now();
        _error = null;
        _loading = false;
      });
      if (userInitiated) widget.onRefreshed?.call();
    } on PedometerException catch (error) {
      _showFailure(error);
    } catch (_) {
      _showFailure(
        const PedometerException(
          PedometerErrorKind.unknown,
          'No se pudieron leer los pasos. Probá de nuevo.',
        ),
      );
    }
  }

  void _showFailure(PedometerException error) {
    if (!mounted) return;
    if (_days == null) {
      setState(() {
        _error = error;
        _loading = false;
      });
      return;
    }
    // Si ya había datos, los conservamos y avisamos del fallo al actualizar.
    setState(() => _loading = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.message)));
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _refresh(userInitiated: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              _Header(
                loading: _loading,
                onRefresh: () => _refresh(userInitiated: true),
                accountName: widget.accountName,
                onSignOut: widget.onSignOut,
              ),
              const SizedBox(height: 16),
              _SyncCard(
                enabled: widget.syncEnabled,
                outcome: widget.syncOutcome,
                syncing: widget.syncing,
                onEnable: widget.onEnableSync,
                onRetry: widget.onRetrySync,
              ),
              const SizedBox(height: 16),
              if (days == null && _loading)
                const _LoadingCard()
              else if (days == null)
                _ErrorCard(
                  error:
                      _error ??
                      const PedometerException(
                        PedometerErrorKind.unknown,
                        'No se pudieron leer los pasos. Probá de nuevo.',
                      ),
                  onRetry: () => _refresh(userInitiated: true),
                )
              else ...[
                _TodayCard(day: days.last, updatedAt: _updatedAt),
                const SizedBox(height: 16),
                _WeekCard(days: days),
                const SizedBox(height: 20),
                _PrivacyNote(syncEnabled: widget.syncEnabled),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.loading,
    required this.onRefresh,
    this.accountName,
    this.onSignOut,
  });

  final bool loading;
  final VoidCallback onRefresh;
  final String? accountName;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Yunta',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            if (onSignOut != null)
              IconButton(
                key: const Key('sign-out-button'),
                tooltip: 'Cerrar sesión',
                onPressed: onSignOut,
                icon: const Icon(Icons.logout),
              ),
            FilledButton.icon(
              key: const Key('refresh-button'),
              onPressed: loading ? null : onRefresh,
              icon: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: const Text('Actualizar'),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          accountName != null && accountName!.isNotEmpty
              ? 'Hola, $accountName'
              : 'Pasos en grupo',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SyncCard extends StatelessWidget {
  const _SyncCard({
    required this.enabled,
    required this.outcome,
    required this.syncing,
    this.onEnable,
    this.onRetry,
  });

  final bool enabled;
  final SyncOutcome? outcome;
  final bool syncing;
  final VoidCallback? onEnable;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (!enabled) {
      return Card(
        elevation: 0,
        color: colors.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              Icon(Icons.cloud_off_outlined, color: colors.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sincronización desactivada',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'No se sube nada a tu cuenta.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const Key('enable-sync-button'),
                onPressed: onEnable,
                child: const Text('Activar'),
              ),
            ],
          ),
        ),
      );
    }

    if (syncing) {
      return Card(
        elevation: 0,
        color: colors.secondaryContainer,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Expanded(child: Text('Sincronizando pasos con tu cuenta…')),
            ],
          ),
        ),
      );
    }

    final result = outcome;
    if (result == null || result.status == SyncStatus.notSignedIn) {
      return const SizedBox.shrink();
    }

    if (result.status == SyncStatus.failed) {
      return Card(
        elevation: 0,
        color: colors.errorContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              Icon(Icons.cloud_off_outlined, color: colors.onErrorContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  result.errorMessage ??
                      'No se pudo sincronizar. Se reintentará después.',
                  style: TextStyle(color: colors.onErrorContainer),
                ),
              ),
              TextButton(
                key: const Key('retry-sync-button'),
                onPressed: onRetry,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    if (result.status == SyncStatus.synced) {
      final time = result.finishedAt;
      return Card(
        elevation: 0,
        color: colors.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            key: const Key('sync-ok'),
            children: [
              Icon(
                Icons.cloud_done_outlined,
                color: colors.onSecondaryContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  time == null
                      ? 'Pasos sincronizados con tu cuenta.'
                      : 'Pasos sincronizados con tu cuenta a las ${formatTime(time)}.',
                  style: TextStyle(color: colors.onSecondaryContainer),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 20),
            Text(
              'Leyendo pasos del iPhone…',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Si es la primera vez, iOS pide permiso de «Movimiento y fitness».',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.error, required this.onRetry});

  final PedometerException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (IconData icon, String title) = switch (error.kind) {
      PedometerErrorKind.permission => (
        Icons.privacy_tip_outlined,
        'Permiso de pasos',
      ),
      PedometerErrorKind.unavailable => (
        Icons.directions_walk,
        'Sin contador de pasos',
      ),
      PedometerErrorKind.unknown => (
        Icons.error_outline,
        'No se pudieron leer los pasos',
      ),
    };
    return Card(
      elevation: 0,
      color: colors.errorContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 32, color: colors.onErrorContainer),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.onErrorContainer,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error.message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onErrorContainer,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('retry-button'),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.day, required this.updatedAt});

  final DailySteps day;
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final onContainer = colors.onPrimaryContainer;
    return Card(
      elevation: 0,
      color: colors.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'PASOS DE HOY',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: onContainer,
                    ),
                  ),
                ),
                if (updatedAt != null)
                  Text(
                    'Actualizado ${formatTime(updatedAt!)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: onContainer.withValues(alpha: 0.75),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatSteps(day.steps),
                style: theme.textTheme.displayLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1,
                  color: onContainer,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'pasos',
              style: theme.textTheme.titleMedium?.copyWith(color: onContainer),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.route_outlined, size: 20, color: onContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '≈ ${formatKm(day.estimatedKm)} km estimados',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: onContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Estimado con una zancada promedio de 75 cm.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: onContainer.withValues(alpha: 0.75),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.days});

  final List<DailySteps> days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final totalSteps = days.fold<int>(0, (sum, day) => sum + day.steps);
    final totalKm = estimateKilometers(totalSteps);
    final maxSteps = days.fold<int>(
      0,
      (highest, day) => day.steps > highest ? day.steps : highest,
    );
    final newestFirst = days.reversed.toList();

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Últimos 7 días',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${formatSteps(totalSteps)} pasos · ${formatKm(totalKm)} km estimados',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < newestFirst.length; i++) ...[
              if (i > 0) Divider(height: 1, color: colors.outlineVariant),
              _DayRow(
                day: newestFirst[i],
                daysAgo: i,
                maxSteps: maxSteps,
                isToday: i == 0,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.day,
    required this.daysAgo,
    required this.maxSteps,
    required this.isToday,
  });

  final DailySteps day;
  final int daysAgo;
  final int maxSteps;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dayLabel(day.date, daysAgo),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                    color: isToday ? colors.primary : colors.onSurface,
                  ),
                ),
                Text(
                  formatDayMonth(day.date),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: maxSteps > 0 ? day.steps / maxSteps : 0,
                minHeight: 10,
                backgroundColor: colors.surfaceContainerHighest,
                color: isToday
                    ? colors.primary
                    : colors.primary.withValues(alpha: 0.45),
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 82,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatSteps(day.steps),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${formatKm(day.estimatedKm)} km',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote({required this.syncEnabled});

  final bool syncEnabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_outline, size: 16, color: muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            syncEnabled
                ? 'CoreMotion lee los pasos en este iPhone. Con tu consentimiento '
                      'se suben solo los pasos por día a tu cuenta; sin GPS ni '
                      'otros datos.'
                : 'CoreMotion lee los pasos en este iPhone. Sin tu consentimiento '
                      'no se sube nada: los datos quedan solo en el teléfono.',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ),
      ],
    );
  }
}
