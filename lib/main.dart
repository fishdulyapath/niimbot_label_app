import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'services/printer_service.dart';

void main() {
  runApp(const NiimbotLabelApp());
}

class NiimbotLabelApp extends StatelessWidget {
  const NiimbotLabelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => PrinterService(),
      child: MaterialApp(
        title: 'NIIMBOT Label Printer',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.indigo,
        ),
        home: const HomeScreen(),
      ),
    );
  }
}
