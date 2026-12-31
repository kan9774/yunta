import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_gateway.dart';
import 'auth_page.dart';
import 'config.dart';
import 'consent_page.dart';
import 'consent_store.dart';
import 'group_gateway.dart';
import 'home_page.dart';
import 'pedometer_service.dart';
import 'setup_page.dart';
import 'sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  final configError = config.validationError;
  if (configError != null) {
    runApp(YuntaApp(configError: configError));
    return;
  }

  try {
    await Supabase.initialize(
      url: config.supabaseUrl.trim(),
      publishableKey: config.supabaseAnonKey.trim(),
    );
  } catch (_) {
    runApp(
      const YuntaApp(
        configError:
            'No se pudo inicializar Supabase. Revisá la URL y la clave.',
      ),
    );
    return;
  }

  final client = Supabase.instance.client;
  runApp(
    YuntaApp(
      auth: SupabaseAuthGateway(client),
      consentStore: const SharedPreferencesConsentStore(),
      uploader: SupabaseStepsUploader(client),
      groupGateway: SupabaseGroupGateway(client),
    ),
  );
}

class YuntaApp extends StatefulWidget {
  const YuntaApp({
    super.key,
    this.service,
    this.auth,
    this.consentStore,
    this.uploader,
    this.groupGateway,
    this.configError,
  });

  /// Inyectables para tests; en la app real usan CoreMotion y Supabase.
  final PedometerService? service;
  final AuthGateway? auth;
  final ConsentStore? consentStore;
  final StepsUploader? uploader;
  final GroupGateway? groupGateway;
  final String? configError;

  @override
  State<YuntaApp> createState() => _YuntaAppState();
}

class _YuntaAppState extends State<YuntaApp> with WidgetsBindingObserver {
  late final PedometerService _pedometer;
  late final SyncService _sync;

  StreamSubscription<AppUser?>? _authSub;
  AppUser? _user;
  bool _authReady = false;
  ConsentStatus _consent = ConsentStatus.unknown;
  bool _consentLoading = false;
  bool _showConsent = false;
  SyncOutcome? _lastSync;
  bool _syncing = false;

  bool get _hasDependencies =>
      widget.auth != null &&
      widget.consentStore != null &&
      widget.uploader != null;

  @override
  void initState() {
    super.initState();
    _pedometer = widget.service ?? const CoreMotionPedometerService();
    if (widget.configError != null || !_hasDependencies) return;

    _sync = SyncService(
      auth: widget.auth!,
      consentStore: widget.consentStore!,
      pedometer: _pedometer,
      uploader: widget.uploader!,
    );

    WidgetsBinding.instance.addObserver(this);
    _user = widget.auth!.currentUser;
    _authReady = true;
    _consentLoading = _user != null;
    _authSub = widget.auth!.authStateChanges().listen(
      _onAuthChanged,
      onError: (_) {},
    );
    if (_user != null) {
      unawaited(_loadConsent(_user!));
    }
  }

  @override
  void dispose() {
    if (widget.configError == null && _hasDependencies) {
      WidgetsBinding.instance.removeObserver(this);
    }
    unawaited(_authSub?.cancel());
    super.dispose();
  }

  void _onAuthChanged(AppUser? user) {
    if (!mounted) return;
    final changed = _user?.id != user?.id;
    setState(() {
      _user = user;
      _authReady = true;
      if (changed) {
        _consent = ConsentStatus.unknown;
        _consentLoading = user != null;
        _showConsent = false;
        _lastSync = null;
        _syncing = false;
      }
    });
    if (changed && user != null) {
      unawaited(_loadConsent(user));
    }
  }

  Future<void> _loadConsent(AppUser user) async {
    ConsentStatus status;
    try {
      status = await widget.consentStore!.statusFor(user.id);
    } catch (_) {
      status = ConsentStatus.unknown;
    }
    if (!mounted || _user?.id != user.id) return;
    setState(() {
      _consent = status;
      _consentLoading = false;
    });
    if (status == ConsentStatus.granted) {
      unawaited(_runSync());
    }
  }

  Future<void> _acceptConsent() async {
    final user = _user;
    if (user == null) return;
    await widget.consentStore!.setStatus(user.id, ConsentStatus.granted);
    if (!mounted || _user?.id != user.id) return;
    setState(() {
      _consent = ConsentStatus.granted;
      _showConsent = false;
    });
    unawaited(_runSync());
  }

  Future<void> _declineConsent() async {
    final user = _user;
    if (user == null) return;
    await widget.consentStore!.setStatus(user.id, ConsentStatus.denied);
    if (!mounted || _user?.id != user.id) return;
    setState(() {
      _consent = ConsentStatus.denied;
      _showConsent = false;
    });
  }

  void _enableSync() {
    setState(() => _showConsent = true);
  }

  Future<void> _runSync() async {
    if (!_hasDependencies || widget.configError != null) return;
    if (_syncing || _user == null || _consent != ConsentStatus.granted) return;
    final userId = _user!.id;
    setState(() => _syncing = true);
    final outcome = await _sync.syncNow();
    if (!mounted || _user?.id != userId) return;
    setState(() {
      _syncing = false;
      _lastSync = outcome;
    });
  }

  Future<void> _signOut() async {
    try {
      await widget.auth!.signOut();
    } catch (_) {
      // Si falla la red, igual volvemos al login localmente.
    }
    if (!mounted) return;
    setState(() {
      _user = null;
      _authReady = true;
      _consent = ConsentStatus.unknown;
      _consentLoading = false;
      _showConsent = false;
      _lastSync = null;
      _syncing = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _user != null &&
        _consent == ConsentStatus.granted &&
        !_showConsent) {
      unawaited(_runSync());
    }
  }

  @override
  Widget build(BuildContext context) {
    final error =
        widget.configError ??
        (!_hasDependencies
            ? 'Falta configurar SUPABASE_URL y SUPABASE_ANON_KEY.'
            : null);
    return MaterialApp(
      title: 'Yunta',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F7A5A)),
      ),
      home: error != null ? SetupPage(message: error) : _buildHome(),
    );
  }

  Widget _buildHome() {
    if (!_authReady) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final user = _user;
    if (user == null) {
      return AuthPage(auth: widget.auth!);
    }
    if (_consentLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_consent == ConsentStatus.unknown || _showConsent) {
      return ConsentPage(
        onAccept: () => unawaited(_acceptConsent()),
        onDecline: () => unawaited(_declineConsent()),
      );
    }
    final syncEnabled = _consent == ConsentStatus.granted;
    return HomePage(
      service: _pedometer,
      accountName: user.name,
      accountUserId: user.id,
      groupGateway: widget.groupGateway,
      onSignOut: () => unawaited(_signOut()),
      syncEnabled: syncEnabled,
      syncOutcome: _lastSync,
      syncing: _syncing,
      onEnableSync: _enableSync,
      onRetrySync: () => unawaited(_runSync()),
      onRefreshed: syncEnabled ? () => unawaited(_runSync()) : null,
    );
  }
}
