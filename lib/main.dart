import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/scan_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RfidApp());
}

class RfidApp extends StatefulWidget {
  const RfidApp({super.key});

  @override
  State<RfidApp> createState() => _RfidAppState();
}

class _RfidAppState extends State<RfidApp> {
  final ScanController controller = ScanController();

  @override
  void initState() {
    super.initState();
    controller.init();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RFID Reader',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0B5FFF),
        useMaterial3: true,
      ),
      home: HomeScreen(controller: controller),
    );
  }
}
