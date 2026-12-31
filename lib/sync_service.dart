import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_gateway.dart';
import 'consent_store.dart';
import 'pedometer_service.dart';

/// Sube los pasos diarios a Supabase. Inyectable para tests.
abstract interface class StepsUploader {
  Future<void> upload({required String userId, required List<DailySteps> days});
}

/// Upsert real en `public.daily_steps`.
///
/// El trigger `daily_steps_preserve_max` en la base garantiza que un upsert
/// nunca baje los pasos ya guardados para el mismo usuario y día.
class SupabaseStepsUploader implements StepsUploader {
  SupabaseStepsUploader(this._client);

  final SupabaseClient _client;

  @override
  Future<void> upload({
    required String userId,
    required List<DailySteps> days,
  }) async {
    if (days.isEmpty) return;
    final rows = [
      for (final day in days)
        {
          'user_id': userId,
          'day': isoDate(day.date),
          'steps': day.steps < 0 ? 0 : day.steps,
        },
    ];
    await _client.from('daily_steps').upsert(rows, onConflict: 'user_id,day');
  }
}

/// Fecha local en formato `YYYY-MM-DD` para la columna `day` (tipo date).
String isoDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

enum SyncStatus { synced, notSignedIn, consentRequired, consentDenied, failed }

class SyncOutcome {
  const SyncOutcome(
    this.status, {
    this.uploadedDays = 0,
    this.errorMessage,
    this.finishedAt,
  });

  final SyncStatus status;
  final int uploadedDays;
  final String? errorMessage;
  final DateTime? finishedAt;

  bool get isSynced => status == SyncStatus.synced;
}

/// Lógica de sincronización independiente de Flutter y de Supabase.
///
/// - Sin sesión o sin consentimiento aceptado no lee ni sube nada.
/// - Sin conexión devuelve [SyncStatus.failed] sin lanzar excepciones.
class SyncService {
  SyncService({
    required this.auth,
    required this.consentStore,
    required this.pedometer,
    required this.uploader,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthGateway auth;
  final ConsentStore consentStore;
  final PedometerService pedometer;
  final StepsUploader uploader;
  final DateTime Function() _clock;

  Future<SyncOutcome>? _inFlight;

  /// Ejecuta una sincronización. Si ya hay una en curso, devuelve esa misma.
  Future<SyncOutcome> syncNow() {
    final current = _inFlight;
    if (current != null) return current;
    final future = _sync().whenComplete(() => _inFlight = null);
    _inFlight = future;
    return future;
  }

  Future<SyncOutcome> _sync() async {
    final user = auth.currentUser;
    if (user == null) {
      return SyncOutcome(SyncStatus.notSignedIn, finishedAt: _clock());
    }

    ConsentStatus consent;
    try {
      consent = await consentStore.statusFor(user.id);
    } catch (_) {
      consent = ConsentStatus.unknown;
    }
    if (consent == ConsentStatus.denied) {
      return SyncOutcome(SyncStatus.consentDenied, finishedAt: _clock());
    }
    if (consent != ConsentStatus.granted) {
      return SyncOutcome(SyncStatus.consentRequired, finishedAt: _clock());
    }

    final List<DailySteps> days;
    try {
      days = await pedometer.fetchLast7Days();
    } catch (_) {
      return SyncOutcome(
        SyncStatus.failed,
        errorMessage:
            'No se pudieron leer los pasos del iPhone. Se reintentará después.',
        finishedAt: _clock(),
      );
    }

    try {
      await uploader.upload(userId: user.id, days: days);
    } catch (_) {
      return SyncOutcome(
        SyncStatus.failed,
        errorMessage: 'No se pudo conectar para sincronizar. Se reintentará al volver a la app.',
        finishedAt: _clock(),
      );
    }

    return SyncOutcome(
      SyncStatus.synced,
      uploadedDays: days.length,
      finishedAt: _clock(),
    );
  }
}
