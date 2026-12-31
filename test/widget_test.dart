import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunta/consent_store.dart';
import 'package:yunta/main.dart';
import 'package:yunta/pedometer_service.dart';

import 'fakes.dart';

List<Map<String, Object>> _payload(int todaySteps) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return List.generate(7, (i) {
    final day = today.subtract(Duration(days: 6 - i));
    return {
      'date': '${day.year}-${_two(day.month)}-${_two(day.day)}',
      'steps': i == 6 ? todaySteps : (i + 1) * 1000,
    };
  });
}

String _two(int value) => value.toString().padLeft(2, '0');

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// App con sesión iniciada y sin permiso de subida, para los tests locales.
YuntaApp _localOnlyApp(FakeAuthGateway auth) => YuntaApp(
  auth: auth,
  consentStore: FakeConsentStore({testUser.id: ConsentStatus.denied}),
  uploader: FakeStepsUploader(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pedometerChannel, null);
  });

  testWidgets('muestra hoy, km estimados y los últimos 7 días, y actualiza', (
    tester,
  ) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway(user: testUser);
    addTearDown(auth.dispose);
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pedometerChannel, (call) async {
          calls++;
          expect(call.method, 'queryDailySteps');
          expect(call.arguments, {'days': 7});
          return _payload(calls == 1 ? 7000 : 9000);
        });

    await tester.pumpWidget(_localOnlyApp(auth));
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(find.text('PASOS DE HOY'), findsOneWidget);
    expect(find.text('7.000'), findsNWidgets(2));
    expect(find.text('≈ 5,25 km estimados'), findsOneWidget);
    expect(find.text('Últimos 7 días'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Ayer'), findsOneWidget);
    expect(find.text('28.000 pasos · 21,00 km estimados'), findsOneWidget);
    expect(find.text('5,25 km'), findsOneWidget);
    expect(find.text('1,50 km'), findsOneWidget);

    await tester.tap(find.byKey(const Key('refresh-button')));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('9.000'), findsNWidgets(2));
    expect(find.text('≈ 6,75 km estimados'), findsOneWidget);
    expect(find.text('30.000 pasos · 22,50 km estimados'), findsOneWidget);
  });

  testWidgets('explica el permiso denegado y permite reintentar', (
    tester,
  ) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway(user: testUser);
    addTearDown(auth.dispose);
    var allow = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pedometerChannel, (call) async {
          if (!allow) {
            throw PlatformException(
              code: 'permission_denied',
              message: 'Sin permiso',
            );
          }
          return _payload(12345);
        });

    await tester.pumpWidget(_localOnlyApp(auth));
    await tester.pumpAndSettle();

    expect(find.text('Permiso de pasos'), findsOneWidget);
    expect(find.textContaining('Movimiento y fitness'), findsOneWidget);
    expect(find.text('PASOS DE HOY'), findsNothing);

    allow = true;
    await tester.tap(find.byKey(const Key('retry-button')));
    await tester.pumpAndSettle();

    expect(find.text('Permiso de pasos'), findsNothing);
    expect(find.text('12.345'), findsNWidgets(2));
    expect(find.text('≈ 9,26 km estimados'), findsOneWidget);
    expect(find.text('33.345 pasos · 25,01 km estimados'), findsOneWidget);
  });
}
