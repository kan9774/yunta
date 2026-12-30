import 'package:material_ui/material_ui.dart';

import 'home_page.dart';
import 'pedometer_service.dart';

void main() {
  runApp(const YuntaApp());
}

class YuntaApp extends StatelessWidget {
  const YuntaApp({super.key, this.service});

  /// Inyectable solo para tests; en la app real usa CoreMotion.
  final PedometerService? service;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Yunta',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F7A5A)),
      ),
      home: HomePage(service: service ?? const CoreMotionPedometerService()),
    );
  }
}
