import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunta/consent_store.dart';
import 'package:yunta/group_gateway.dart';
import 'package:yunta/main.dart';
import 'package:yunta/pedometer_service.dart';
import 'package:yunta/share_service.dart';

import 'fakes.dart';

List<DailySteps> _days() => [
  for (var i = 6; i >= 0; i--)
    DailySteps(
      date: DateTime(2026, 12, 30).subtract(Duration(days: i)),
      steps: (7 - i) * 1000,
    ),
];

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 2200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

YuntaApp _app(FakeGroupGateway groups, {FakeAuthGateway? auth}) => YuntaApp(
  service: FakePedometer(_days()),
  auth: auth ?? FakeAuthGateway(user: testUser),
  consentStore: FakeConsentStore({testUser.id: ConsentStatus.denied}),
  uploader: FakeStepsUploader(),
  groupGateway: groups,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(shareChannel, null);
  });

  group('corona del ranking', () {
    test('corona solo al primero con pasos y a todos si empatan', () {
      expect(shouldShowCrown(0, 0), isFalse);
      expect(shouldShowCrown(5000, 5000), isTrue);
      expect(shouldShowCrown(4000, 5000), isFalse);
      expect(topRankingSteps(const []), 0);
      expect(
        topRankingSteps(const [
          RankingEntry(name: 'Ana', totalSteps: 100),
          RankingEntry(name: 'Beto', totalSteps: 300),
        ]),
        300,
      );
    });

    test('ranking de lunes a domingo corona a ambos si empatan y no con 0', () {
      const zero = [RankingEntry(name: 'Ana', totalSteps: 0)];
      expect(shouldShowCrown(zero.first.totalSteps, topRankingSteps(zero)), isFalse);
      const tied = [
        RankingEntry(name: 'Ana', totalSteps: 5000),
        RankingEntry(name: 'Beto', totalSteps: 5000),
        RankingEntry(name: 'Carla', totalSteps: 0),
      ];
      final top = topRankingSteps(tied);
      expect(shouldShowCrown(tied[0].totalSteps, top), isTrue);
      expect(shouldShowCrown(tied[1].totalSteps, top), isTrue);
      expect(shouldShowCrown(tied[2].totalSteps, top), isFalse);
    });
  });

  testWidgets('crear grupo, mostrar código, ranking, compartir y salir', (
    tester,
  ) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway(user: testUser);
    addTearDown(auth.dispose);
    final groups = FakeGroupGateway(
      ranking: const [
        RankingEntry(name: 'Ana', totalSteps: 5000),
        RankingEntry(name: 'Beto', totalSteps: 5000),
        RankingEntry(name: 'Carla', totalSteps: 0),
      ],
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(shareChannel, (call) async {
          expect(call.method, 'shareText');
          final args = call.arguments as Map;
          expect(args['text'], contains('NEWCODE1'));
          return true;
        });

    await tester.pumpWidget(_app(groups, auth: auth));
    await tester.pumpAndSettle();

    expect(groups.fetchCalls, 1);
    expect(find.text('Crear grupo'), findsOneWidget);
    expect(find.text('Unirse con código'), findsOneWidget);

    await tester.tap(find.byKey(const Key('create-group-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('group-name-input')),
      'Los caminantes',
    );
    await tester.tap(find.byKey(const Key('group-name-confirm')));
    await tester.pumpAndSettle();

    expect(groups.createdNames, ['Los caminantes']);
    expect(find.text('Los caminantes'), findsOneWidget);
    expect(find.byKey(const Key('group-invite-code')), findsOneWidget);
    expect(find.text('NEWCODE1'), findsOneWidget);
    expect(find.text('Ranking semanal'), findsOneWidget);
    expect(find.text('De lunes a domingo (fecha local)'), findsOneWidget);
    expect(find.byKey(const Key('crown-Ana')), findsOneWidget);
    expect(find.byKey(const Key('crown-Beto')), findsOneWidget);
    expect(find.byKey(const Key('crown-Carla')), findsNothing);
    expect(find.text('Carla'), findsOneWidget);
    expect(find.text('0 pasos'), findsOneWidget);

    await tester.tap(find.byKey(const Key('share-code-button')));
    await tester.pumpAndSettle();
    expect(find.text('Código de invitación listo para compartir.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('leave-group-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-leave-confirm')));
    await tester.pumpAndSettle();

    expect(groups.leaveCalls, 1);
    expect(find.byKey(const Key('create-group-button')), findsOneWidget);
  });

  testWidgets('unirse con código lo pasa en mayúsculas y refresca al deslizar', (
    tester,
  ) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway(user: testUser);
    addTearDown(auth.dispose);
    final groups = FakeGroupGateway(
      ranking: const [RankingEntry(name: 'Ana', totalSteps: 1000)],
    );

    await tester.pumpWidget(_app(groups, auth: auth));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('join-group-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('group-code-input')),
      'abc12345',
    );
    await tester.tap(find.byKey(const Key('group-code-confirm')));
    await tester.pumpAndSettle();

    expect(groups.joinedCodes, ['ABC12345']);
    expect(find.text('Grupo de amigos'), findsOneWidget);
    expect(groups.rankingCalls, 1);

    await tester.fling(
      find.byType(ListView),
      const Offset(0, 500),
      1000,
    );
    await tester.pumpAndSettle();
    expect(groups.fetchCalls, greaterThanOrEqualTo(2));
    expect(groups.rankingCalls, greaterThanOrEqualTo(2));
  });

  testWidgets('muestra el motivo real de error al crear o unirse a un grupo', (
    tester,
  ) async {
    _useTallViewport(tester);
    final auth = FakeAuthGateway(user: testUser);
    addTearDown(auth.dispose);
    final groups = FakeGroupGateway()
      ..createFailure = const GroupFailure(
        'El nombre del grupo debe tener entre 1 y 80 caracteres.',
      )
      ..joinFailure = const GroupFailure(
        'No existe un grupo con el código XYZ.',
      );

    await tester.pumpWidget(_app(groups, auth: auth));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('create-group-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('group-name-input')), 'Corto');
    await tester.tap(find.byKey(const Key('group-name-confirm')));
    await tester.pumpAndSettle();
    expect(
      find.text('El nombre del grupo debe tener entre 1 y 80 caracteres.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('join-group-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('group-code-input')), 'XYZ');
    await tester.tap(find.byKey(const Key('group-code-confirm')));
    await tester.pumpAndSettle();
    expect(
      find.text('No existe un grupo con el código XYZ.'),
      findsOneWidget,
    );
  });
}
