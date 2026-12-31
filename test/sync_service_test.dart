import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yunta/config.dart';
import 'package:yunta/consent_store.dart';
import 'package:yunta/pedometer_service.dart';
import 'package:yunta/sync_service.dart';

import 'fakes.dart';

List<DailySteps> _sevenDays() => [
  for (var i = 6; i >= 0; i--)
    DailySteps(
      date: DateTime(2026, 12, 30).subtract(Duration(days: i)),
      steps: (7 - i) * 1000,
    ),
];

void main() {
  group('SyncService', () {
    late FakeAuthGateway auth;
    late FakeConsentStore consent;
    late FakePedometer pedometer;
    late FakeStepsUploader uploader;

    SyncService build({DateTime Function()? clock}) => SyncService(
      auth: auth,
      consentStore: consent,
      pedometer: pedometer,
      uploader: uploader,
      clock: clock ?? () => DateTime(2026, 12, 30, 10, 30),
    );

    setUp(() {
      auth = FakeAuthGateway(user: testUser);
      consent = FakeConsentStore({testUser.id: ConsentStatus.granted});
      pedometer = FakePedometer(_sevenDays());
      uploader = FakeStepsUploader();
    });

    tearDown(() => auth.dispose());

    test('sin sesión no lee ni sube nada', () async {
      auth.setUser(null);
      final outcome = await build().syncNow();

      expect(outcome.status, SyncStatus.notSignedIn);
      expect(pedometer.calls, 0);
      expect(uploader.calls, isEmpty);
    });

    test('sin consentimiento no lee ni sube nada', () async {
      consent.statuses.clear();
      final outcome = await build().syncNow();

      expect(outcome.status, SyncStatus.consentRequired);
      expect(pedometer.calls, 0);
      expect(uploader.calls, isEmpty);
    });

    test('con consentimiento denegado no lee ni sube nada', () async {
      consent.statuses[testUser.id] = ConsentStatus.denied;
      final outcome = await build().syncNow();

      expect(outcome.status, SyncStatus.consentDenied);
      expect(pedometer.calls, 0);
      expect(uploader.calls, isEmpty);
    });

    test('con consentimiento sube los 7 días locales del usuario', () async {
      final outcome = await build().syncNow();

      expect(outcome.status, SyncStatus.synced);
      expect(outcome.uploadedDays, 7);
      expect(outcome.finishedAt, DateTime(2026, 12, 30, 10, 30));
      expect(pedometer.calls, 1);
      expect(uploader.calls, hasLength(1));
      final call = uploader.calls.single;
      expect(call.userId, testUser.id);
      expect(call.days, hasLength(7));
      expect(call.days.first.date, DateTime(2026, 12, 24));
      expect(call.days.last.date, DateTime(2026, 12, 30));
      expect(call.days.map((d) => isoDate(d.date)).toList(), [
        '2026-12-24',
        '2026-12-25',
        '2026-12-26',
        '2026-12-27',
        '2026-12-28',
        '2026-12-29',
        '2026-12-30',
      ]);
      expect(call.days.first.steps, 1000);
      expect(call.days.last.steps, 7000);
    });

    test('sin conexión no rompe y reintenta después', () async {
      uploader.failures.add(StateError('offline'));
      final service = build();

      final first = await service.syncNow();
      expect(first.status, SyncStatus.failed);
      expect(first.errorMessage, contains('reintentará'));

      final second = await service.syncNow();
      expect(second.status, SyncStatus.synced);
      expect(uploader.calls, hasLength(2));
    });

    test('si falla la lectura de pasos no sube y avisa', () async {
      pedometer.error = const PedometerException(
        PedometerErrorKind.permission,
        'sin permiso',
      );
      final outcome = await build().syncNow();

      expect(outcome.status, SyncStatus.failed);
      expect(outcome.errorMessage, contains('pasos'));
      expect(uploader.calls, isEmpty);
    });

    test('si el almacén de consentimiento falla, no sube', () async {
      final service = SyncService(
        auth: auth,
        consentStore: _ThrowingConsentStore(),
        pedometer: pedometer,
        uploader: uploader,
      );
      final outcome = await service.syncNow();

      expect(outcome.status, SyncStatus.consentRequired);
      expect(pedometer.calls, 0);
      expect(uploader.calls, isEmpty);
    });

    test(
      'dos llamadas simultáneas comparten una sola sincronización',
      () async {
        uploader.gate = Completer<void>();
        final service = build();

        final first = service.syncNow();
        final second = service.syncNow();
        expect(identical(first, second), isTrue);

        uploader.gate!.complete();
        final results = await Future.wait([first, second]);
        expect(results.every((r) => r.status == SyncStatus.synced), isTrue);
        expect(pedometer.calls, 1);
        expect(uploader.calls, hasLength(1));
      },
    );
  });

  group('SharedPreferencesConsentStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('guarda aceptación/negación por usuario', () async {
      const store = SharedPreferencesConsentStore();

      expect(await store.statusFor('a'), ConsentStatus.unknown);
      await store.setStatus('a', ConsentStatus.granted);
      await store.setStatus('b', ConsentStatus.denied);

      expect(await store.statusFor('a'), ConsentStatus.granted);
      expect(await store.statusFor('b'), ConsentStatus.denied);
      expect(await store.statusFor('c'), ConsentStatus.unknown);

      await store.setStatus('a', ConsentStatus.denied);
      expect(await store.statusFor('a'), ConsentStatus.denied);
    });
  });

  group('AppConfig', () {
    test('rechaza configuración faltante, URL inválida y service_role', () {
      expect(
        const AppConfig(supabaseUrl: '', supabaseAnonKey: '').validationError,
        isNotNull,
      );
      expect(
        const AppConfig(
          supabaseUrl: 'no-es-url',
          supabaseAnonKey: 'anon',
        ).validationError,
        isNotNull,
      );
      expect(
        const AppConfig(
          supabaseUrl: 'https://abc.supabase.co',
          supabaseAnonKey: 'eyJ.service_role.secret',
        ).validationError,
        contains('service_role'),
      );
      expect(
        const AppConfig(
          supabaseUrl: 'https://abc.supabase.co',
          supabaseAnonKey: 'sb_publishable_123',
        ).validationError,
        isNull,
      );
    });
  });
}

class _ThrowingConsentStore implements ConsentStore {
  @override
  Future<ConsentStatus> statusFor(String userId) async =>
      throw StateError('storage failure');

  @override
  Future<void> setStatus(String userId, ConsentStatus status) async {}
}
