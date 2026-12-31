import 'package:material_ui/material_ui.dart';

import 'error_messages.dart';
import 'formatting.dart';
import 'group_gateway.dart';
import 'pedometer_service.dart';
import 'share_service.dart';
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
    this.groupGateway,
    this.accountUserId,
  });

  final PedometerService service;
  final String? accountName;
  final String? accountUserId;
  final VoidCallback? onSignOut;
  final bool syncEnabled;
  final SyncOutcome? syncOutcome;
  final bool syncing;
  final VoidCallback? onEnableSync;
  final VoidCallback? onRetrySync;
  final VoidCallback? onRefreshed;
  final GroupGateway? groupGateway;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<DailySteps>? _days;
  DateTime? _updatedAt;
  PedometerException? _error;
  bool _loading = true;

  Group? _group;
  List<RankingEntry> _ranking = const [];
  bool _groupBusy = false;
  String? _groupError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  Future<void> _refresh({bool userInitiated = false}) async {
    setState(() => _loading = true);
    await Future.wait([_loadSteps(), _loadGroup()]);
    if (userInitiated) widget.onRefreshed?.call();
  }

  Future<void> _loadSteps() async {
    try {
      final days = await widget.service.fetchLast7Days();
      if (!mounted) return;
      setState(() {
        _days = days;
        _updatedAt = DateTime.now();
        _error = null;
        _loading = false;
      });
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

  Future<void> _loadGroup() async {
    final gateway = widget.groupGateway;
    if (gateway == null) return;
    try {
      final group = await gateway.fetchMyGroup();
      var ranking = const <RankingEntry>[];
      if (group != null) {
        ranking = await gateway.weeklyRanking(group.id);
      }
      if (!mounted) return;
      setState(() {
        _group = group;
        _ranking = ranking;
        _groupError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _groupError = _groupFailureMessage(error));
    }
  }

  String _groupFailureMessage(Object error) =>
      error is GroupFailure ? error.message : realErrorMessage(error);

  Future<void> _runGroupAction(
    Future<({Group? group, List<RankingEntry> ranking})> Function(
      GroupGateway gateway,
    )
    action,
  ) async {
    final gateway = widget.groupGateway;
    if (gateway == null || _groupBusy) return;
    setState(() {
      _groupBusy = true;
      _groupError = null;
    });
    try {
      final result = await action(gateway);
      if (!mounted) return;
      setState(() {
        _group = result.group;
        _ranking = result.ranking;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _groupError = _groupFailureMessage(error));
    } finally {
      if (mounted) setState(() => _groupBusy = false);
    }
  }

  Future<void> _createGroup() async {
    final name = await _askText(
      title: 'Crear grupo',
      label: 'Nombre del grupo',
      confirmLabel: 'Crear',
      inputKey: const Key('group-name-input'),
      confirmKey: const Key('group-name-confirm'),
      maxLength: 80,
    );
    if (name == null || !mounted) return;
    await _runGroupAction((gateway) async {
      final group = await gateway.createGroup(name);
      final ranking = await gateway.weeklyRanking(group.id);
      return (group: group, ranking: ranking);
    });
  }

  Future<void> _joinGroup() async {
    final code = await _askText(
      title: 'Unirse a un grupo',
      label: 'Código de invitación',
      confirmLabel: 'Unirse',
      inputKey: const Key('group-code-input'),
      confirmKey: const Key('group-code-confirm'),
      maxLength: 16,
      uppercase: true,
    );
    if (code == null || !mounted) return;
    await _runGroupAction((gateway) async {
      final group = await gateway.joinGroup(code);
      final ranking = await gateway.weeklyRanking(group.id);
      return (group: group, ranking: ranking);
    });
  }

  Future<void> _leaveGroup() async {
    final group = _group;
    if (group == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Salir del grupo'),
        content: Text(
          group.ownerId == widget.accountUserId
              ? 'Sos el creador: si salís, el grupo "${group.name}" se elimina para todos.'
              : '¿Querés salir de "${group.name}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('group-leave-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final current = _group;
    if (current == null) return;
    await _runGroupAction((gateway) async {
      await gateway.leaveGroup(current);
      return (group: null, ranking: const <RankingEntry>[]);
    });
  }

  Future<void> _shareCode() async {
    final group = _group;
    if (group == null) return;
    final shared = await shareInviteCode(
      groupName: group.name,
      code: group.inviteCode,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            shared
                ? 'Código de invitación listo para compartir.'
                : 'Código copiado: ${group.inviteCode}',
          ),
        ),
      );
  }

  Future<String?> _askText({
    required String title,
    required String label,
    required String confirmLabel,
    required Key inputKey,
    required Key confirmKey,
    required int maxLength,
    bool uppercase = false,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _TextPromptDialog(
        title: title,
        label: label,
        confirmLabel: confirmLabel,
        inputKey: inputKey,
        confirmKey: confirmKey,
        maxLength: maxLength,
        uppercase: uppercase,
      ),
    );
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
              if (widget.groupGateway != null) ...[
                const SizedBox(height: 16),
                _GroupCard(
                  group: _group,
                  ranking: _ranking,
                  busy: _groupBusy,
                  error: _groupError,
                  onCreate: _createGroup,
                  onJoin: _joinGroup,
                  onShare: _shareCode,
                  onLeave: _leaveGroup,
                ),
              ],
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

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.label,
    required this.confirmLabel,
    required this.inputKey,
    required this.confirmKey,
    required this.maxLength,
    required this.uppercase,
  });

  final String title;
  final String label;
  final String confirmLabel;
  final Key inputKey;
  final Key confirmKey;
  final int maxLength;
  final bool uppercase;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  final _controller = TextEditingController();
  String? _validationError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    var value = _controller.text.trim();
    if (widget.uppercase) value = value.toUpperCase();
    if (value.isEmpty) {
      setState(() => _validationError = 'Ingresá un valor.');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: widget.inputKey,
        controller: _controller,
        autofocus: true,
        textCapitalization: widget.uppercase
            ? TextCapitalization.characters
            : TextCapitalization.sentences,
        maxLength: widget.maxLength,
        decoration: InputDecoration(
          labelText: widget.label,
          errorText: _validationError,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: widget.confirmKey,
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.ranking,
    required this.busy,
    required this.error,
    required this.onCreate,
    required this.onJoin,
    required this.onShare,
    required this.onLeave,
  });

  final Group? group;
  final List<RankingEntry> ranking;
  final bool busy;
  final String? error;
  final VoidCallback onCreate;
  final VoidCallback onJoin;
  final VoidCallback onShare;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final current = group;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              current == null ? 'Grupo y ranking' : current.name,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            if (current == null)
              Text(
                'Creá un grupo o unite con un código para competir esta semana.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else ...[
              Text(
                'Código de invitación',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SelectableText(
                  current.inviteCode,
                  key: const Key('group-invite-code'),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const Key('share-code-button'),
                    onPressed: busy ? null : onShare,
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Compartir código'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('leave-group-button'),
                    onPressed: busy ? null : onLeave,
                    icon: const Icon(Icons.exit_to_app),
                    label: const Text('Salir del grupo'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Divider(height: 1, color: colors.outlineVariant),
              const SizedBox(height: 14),
              Text(
                'Ranking semanal',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'De lunes a domingo (fecha local)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              if (ranking.isEmpty)
                Text(
                  'Todavía no hay miembros en el ranking.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else
                _RankingList(ranking: ranking),
            ],
            if (current == null) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const Key('create-group-button'),
                    onPressed: busy ? null : onCreate,
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('Crear grupo'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('join-group-button'),
                    onPressed: busy ? null : onJoin,
                    icon: const Icon(Icons.login),
                    label: const Text('Unirse con código'),
                  ),
                ],
              ),
            ],
            if (busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (error != null) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('group-error'),
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  error!,
                  style: TextStyle(color: colors.onErrorContainer),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RankingList extends StatelessWidget {
  const _RankingList({required this.ranking});

  final List<RankingEntry> ranking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final top = topRankingSteps(ranking);
    return Column(
      children: [
        for (var i = 0; i < ranking.length; i++) ...[
          if (i > 0) Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 30,
                  child: shouldShowCrown(ranking[i].totalSteps, top)
                      ? Icon(
                          Icons.emoji_events,
                          key: Key('crown-${ranking[i].name}'),
                          color: Colors.amber.shade700,
                          size: 22,
                          semanticLabel: 'Corona',
                        )
                      : Text(
                          '${i + 1}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                ),
                Expanded(
                  child: Text(
                    ranking[i].name,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: i == 0 && top > 0
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                Text(
                  '${formatSteps(ranking[i].totalSteps)} pasos',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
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
