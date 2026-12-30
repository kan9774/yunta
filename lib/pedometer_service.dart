import 'package:flutter/services.dart';

/// Canal nativo implementado en ios/Runner/AppDelegate.swift con CMPedometer.
const MethodChannel pedometerChannel = MethodChannel(
  'com.yunta.yunta/pedometer',
);

/// Días que muestra la pantalla (hoy incluido).
const int daysToShow = 7;

/// Zancada media usada solo para estimar kilómetros a partir de pasos.
const double defaultStrideMeters = 0.75;

enum PedometerErrorKind { unavailable, permission, unknown }

class PedometerException implements Exception {
  const PedometerException(this.kind, this.message);

  final PedometerErrorKind kind;
  final String message;

  @override
  String toString() => message;
}

/// Pasos de un día calendario local.
class DailySteps {
  const DailySteps({required this.date, required this.steps});

  /// Fecha local a medianoche.
  final DateTime date;
  final int steps;

  double get estimatedKm => estimateKilometers(steps);
}

/// Kilómetros estimados a partir de pasos (0,75 m por paso por defecto).
double estimateKilometers(
  int steps, {
  double strideMeters = defaultStrideMeters,
}) {
  if (steps <= 0) return 0;
  return steps * strideMeters / 1000;
}

abstract interface class PedometerService {
  /// Pasos de los últimos 7 días, del más antiguo a hoy (7 elementos).
  Future<List<DailySteps>> fetchLast7Days();
}

/// Lee los pasos del coprocesador de movimiento del iPhone vía CoreMotion.
class CoreMotionPedometerService implements PedometerService {
  const CoreMotionPedometerService();

  @override
  Future<List<DailySteps>> fetchLast7Days() async {
    try {
      final raw = await pedometerChannel.invokeListMethod<dynamic>(
        'queryDailySteps',
        {'days': daysToShow},
      );
      if (raw == null || raw.length != daysToShow) {
        throw const PedometerException(
          PedometerErrorKind.unknown,
          'CoreMotion no devolvió los 7 días esperados.',
        );
      }

      final days = <DailySteps>[];
      for (final entry in raw) {
        if (entry is! Map) {
          throw const PedometerException(
            PedometerErrorKind.unknown,
            'CoreMotion devolvió un formato inesperado.',
          );
        }
        final date = _parseDate(entry['date']);
        final steps = entry['steps'];
        if (date == null || steps is! num) {
          throw const PedometerException(
            PedometerErrorKind.unknown,
            'CoreMotion devolvió un formato inesperado.',
          );
        }
        days.add(DailySteps(date: date, steps: steps.toInt()));
      }
      days.sort((a, b) => a.date.compareTo(b.date));
      return days;
    } on MissingPluginException {
      throw const PedometerException(
        PedometerErrorKind.unavailable,
        'Este prototipo lee pasos únicamente en iPhone (CoreMotion).',
      );
    } on PlatformException catch (error) {
      throw _fromPlatformException(error);
    }
  }

  static DateTime? _parseDate(Object? value) {
    if (value is! String) return null;
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    final date = DateTime(year, month, day);
    // Rechaza fechas inválidas como 2026-02-31.
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  static PedometerException _fromPlatformException(PlatformException error) {
    switch (error.code) {
      case 'permission_denied':
        return const PedometerException(
          PedometerErrorKind.permission,
          'Sin permiso para leer pasos. Activá «Movimiento y fitness» para Yunta '
          'en Ajustes › Privacidad y seguridad › Movimiento y fitness y tocá '
          'Actualizar.',
        );
      case 'unavailable':
        return const PedometerException(
          PedometerErrorKind.unavailable,
          'Este iPhone no puede contar pasos con CoreMotion.',
        );
      default:
        return const PedometerException(
          PedometerErrorKind.unknown,
          'No se pudieron leer los pasos. Probá de nuevo.',
        );
    }
  }
}
