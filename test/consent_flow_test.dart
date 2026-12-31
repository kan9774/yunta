import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunta/auth_gateway.dart';
import 'package:yunta/consent_store.dart';
import 'package:yunta/main.dart';
import 'package:yunta/pedometer_service.dart';

import 'fakes.dart';

List<DailySteps> _days() => [
  for (var i = 6; i >= 0; i--)
    DailySteps(
      date: DateTime(2026, 12, 30).subtract(Duration(days: i)),
      steps: (7 - i) * 1000,
    ),
];

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('sin consentimiento no se sube nada; al aceptar sí', (
    tester,
  ) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway(user: testUser);
    addTearDown(auth.dispose);
    final consent = FakeConsentStore();
    final pedometer = FakePedometer(_days());
    final uploader = FakeStepsUploader();

    await tester.pumpWidget(
      YuntaApp(
        service: pedometer,
        auth: auth,
        consentStore: consent,
        uploader: uploader,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sincronizar tus pasos'), findsOneWidget);
    expect(find.textContaining('pasos por día'), findsWidgets);
    expect(uploader.calls, isEmpty);
    expect(pedometer.calls, 0);

    await tester.tap(find.byKey(const Key('consent-decline')));
    await tester.pumpAndSettle();

    expect(uploader.calls, isEmpty);
    expect(consent.statuses[testUser.id], ConsentStatus.denied);
    expect(find.text('Sincronización desactivada'), findsOneWidget);
    expect(find.text('PASOS DE HOY'), findsOneWidget);

    await tester.tap(find.byKey(const Key('enable-sync-button')));
    await tester.pumpAndSettle();
    expect(find.text('Sincronizar tus pasos'), findsOneWidget);
    expect(uploader.calls, isEmpty);

    await tester.tap(find.byKey(const Key('consent-accept')));
    await tester.pumpAndSettle();

    expect(consent.statuses[testUser.id], ConsentStatus.granted);
    expect(uploader.calls, hasLength(1));
    expect(uploader.calls.single.userId, testUser.id);
    expect(uploader.calls.single.days, hasLength(7));
    expect(find.byKey(const Key('sync-ok')), findsOneWidget);
  });

  testWidgets('sin conexión avisa, permite reintentar y reintenta al volver', (
    tester,
  ) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway(user: testUser);
    addTearDown(auth.dispose);
    final consent = FakeConsentStore({testUser.id: ConsentStatus.granted});
    final pedometer = FakePedometer(_days());
    final uploader = FakeStepsUploader()
      ..failures.addAll([StateError('offline'), StateError('offline')]);

    await tester.pumpWidget(
      YuntaApp(
        service: pedometer,
        auth: auth,
        consentStore: consent,
        uploader: uploader,
      ),
    );
    await tester.pumpAndSettle();

    expect(uploader.calls, hasLength(1));
    expect(find.byKey(const Key('retry-sync-button')), findsOneWidget);
    expect(find.textContaining('Se reintentará'), findsOneWidget);
    expect(find.text('PASOS DE HOY'), findsOneWidget);

    await tester.tap(find.byKey(const Key('retry-sync-button')));
    await tester.pumpAndSettle();
    expect(uploader.calls, hasLength(2));
    expect(find.byKey(const Key('retry-sync-button')), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(uploader.calls, hasLength(3));
    expect(find.byKey(const Key('sync-ok')), findsOneWidget);
  });

  testWidgets('login, consentimiento y cierre de sesión', (tester) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway();
    addTearDown(auth.dispose);
    final consent = FakeConsentStore();
    final pedometer = FakePedometer(_days());
    final uploader = FakeStepsUploader();

    await tester.pumpWidget(
      YuntaApp(
        service: pedometer,
        auth: auth,
        consentStore: consent,
        uploader: uploader,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('auth-email')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'ana@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('auth-password')),
      'secreta123',
    );
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(auth.signInCalls.single['email'], 'ana@example.com');
    expect(find.text('Sincronizar tus pasos'), findsOneWidget);
    expect(uploader.calls, isEmpty);

    await tester.tap(find.byKey(const Key('consent-accept')));
    await tester.pumpAndSettle();
    expect(find.text('PASOS DE HOY'), findsOneWidget);
    expect(uploader.calls, hasLength(1));

    await tester.tap(find.byKey(const Key('sign-out-button')));
    await tester.pumpAndSettle();
    expect(auth.signOutCalls, 1);
    expect(find.byKey(const Key('auth-email')), findsOneWidget);
  });

  testWidgets('registro pide nombre visible y muestra error de login', (
    tester,
  ) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway()..signUpFailure = null;
    addTearDown(auth.dispose);
    final uploader = FakeStepsUploader();

    await tester.pumpWidget(
      YuntaApp(
        service: FakePedometer(_days()),
        auth: auth,
        consentStore: FakeConsentStore(),
        uploader: uploader,
      ),
    );
    await tester.pumpAndSettle();

    auth.signInFailure = const AuthFailure('Correo o contraseña incorrectos.');
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'ana@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('auth-password')),
      'secreta123',
    );
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);

    await tester.tap(find.text('Crear cuenta').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth-name')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('auth-name')), 'Ana Pérez');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(auth.signUpCalls, hasLength(1));
    expect(auth.signUpCalls.single['name'], 'Ana Pérez');
    expect(auth.signUpCalls.single['email'], 'ana@example.com');
    expect(auth.signUpCalls.single['password'], 'secreta123');
    expect(find.text('Sincronizar tus pasos'), findsOneWidget);
    expect(uploader.calls, isEmpty);
  });

  testWidgets('muestra el motivo real en errores de login y registro', (
    tester,
  ) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway()
      ..signInFailure = StateError('Falla de red: host inalcanzable')
      ..signUpFailure = StateError('El correo ya está en uso en el servidor');
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      YuntaApp(
        service: FakePedometer(_days()),
        auth: auth,
        consentStore: FakeConsentStore(),
        uploader: FakeStepsUploader(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'ana@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('auth-password')),
      'secreta123',
    );
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Falla de red: host inalcanzable'), findsOneWidget);

    await tester.tap(find.text('Crear cuenta').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth-name')), 'Ana Pérez');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(
      find.text('El correo ya está en uso en el servidor'),
      findsOneWidget,
    );
  });
}
