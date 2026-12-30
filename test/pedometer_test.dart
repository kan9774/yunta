import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunta/formatting.dart';
import 'package:yunta/pedometer_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pedometerChannel, null);
  });

  group('estimación y formato', () {
    test('convierte pasos a km con 75 cm por paso', () {
      expect(estimateKilometers(0), 0);
      expect(estimateKilometers(-10), 0);
      expect(estimateKilometers(1000), closeTo(0.75, 1e-9));
      expect(estimateKilometers(7000), closeTo(5.25, 1e-9));
      expect(estimateKilometers(1000, strideMeters: 0.8), closeTo(0.8, 1e-9));
    });

    test('formatea pasos con puntos y km con coma', () {
      expect(formatSteps(0), '0');
      expect(formatSteps(999), '999');
      expect(formatSteps(1000), '1.000');
      expect(formatSteps(1234567), '1.234.567');
      expect(formatKm(5.625), '5,63');
      expect(formatKm(0), '0,00');
    });

    test('etiqueta Hoy, Ayer y día de semana', () {
      final day = DateTime(2026, 12, 30); // miércoles
      expect(dayLabel(day, 0), 'Hoy');
      expect(dayLabel(day, 1), 'Ayer');
      expect(dayLabel(day.subtract(const Duration(days: 2)), 2), 'Lun');
      expect(formatDayMonth(day), '30/12');
      expect(formatTime(DateTime(2026, 12, 30, 9, 5)), '09:05');
    });
  });

  group('CoreMotionPedometerService', () {
    const service = CoreMotionPedometerService();

    test('ordena los días y convierte los pasos', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pedometerChannel, (call) async {
            return [
              {'date': '2026-12-30', 'steps': 5000},
              {'date': '2026-12-24', 'steps': 1000},
              {'date': '2026-12-29', 'steps': 4000},
              {'date': '2026-12-25', 'steps': 2000},
              {'date': '2026-12-26', 'steps': 3000},
              {'date': '2026-12-27', 'steps': 3500},
              {'date': '2026-12-28', 'steps': 4500},
            ];
          });

      final days = await service.fetchLast7Days();

      expect(days, hasLength(7));
      expect(days.first.date, DateTime(2026, 12, 24));
      expect(days.first.steps, 1000);
      expect(days.last.date, DateTime(2026, 12, 30));
      expect(days.last.steps, 5000);
    });

    test('traduce permiso denegado a error de permiso', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pedometerChannel, (call) async {
            throw PlatformException(code: 'permission_denied');
          });

      await expectLater(
        service.fetchLast7Days(),
        throwsA(
          isA<PedometerException>()
              .having((e) => e.kind, 'kind', PedometerErrorKind.permission)
              .having(
                (e) => e.message,
                'message',
                contains('Movimiento y fitness'),
              ),
        ),
      );
    });

    test('traduce unavailable y errores desconocidos', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pedometerChannel, (call) async {
            throw PlatformException(code: 'unavailable');
          });
      await expectLater(
        service.fetchLast7Days(),
        throwsA(
          isA<PedometerException>().having(
            (e) => e.kind,
            'kind',
            PedometerErrorKind.unavailable,
          ),
        ),
      );

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pedometerChannel, (call) async {
            throw PlatformException(code: 'query_failed', message: 'boom');
          });
      await expectLater(
        service.fetchLast7Days(),
        throwsA(
          isA<PedometerException>().having(
            (e) => e.kind,
            'kind',
            PedometerErrorKind.unknown,
          ),
        ),
      );
    });

    test('rechaza respuestas incompletas o inválidas', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pedometerChannel, (call) async {
            return [
              {'date': '2026-12-30', 'steps': 5000},
            ];
          });
      await expectLater(
        service.fetchLast7Days(),
        throwsA(isA<PedometerException>()),
      );

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pedometerChannel, (call) async {
            return List.generate(
              7,
              (i) => {
                'date': i == 0 ? '2026-02-31' : '2026-12-2$i',
                'steps': 10,
              },
            );
          });
      await expectLater(
        service.fetchLast7Days(),
        throwsA(isA<PedometerException>()),
      );
    });

    test(
      'sin implementación nativa (fuera de iOS) avisa no disponible',
      () async {
        await expectLater(
          service.fetchLast7Days(),
          throwsA(
            isA<PedometerException>().having(
              (e) => e.kind,
              'kind',
              PedometerErrorKind.unavailable,
            ),
          ),
        );
      },
    );
  });
}
