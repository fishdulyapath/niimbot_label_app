import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'services/printer_service.dart';

void main() {
  // The niim_blue_flutter client polls the printer with a background heartbeat
  // timer and fires info-query packets on connect. Some models (e.g. B31) don't
  // answer every query within the library's timeout, so it throws
  // "Timeout waiting response (...)" from a Timer/Future that has no local
  // handler — which surfaces as an app-crashing *unhandled* async exception.
  //
  // These are non-fatal: connection and printing still proceed. We guard the
  // root zone so such background timeouts are logged instead of crashing, while
  // still letting genuine framework errors show through in debug.
  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();

      final defaultOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (_isPrinterTimeout(details.exception)) {
          debugPrint('Ignored printer timeout: ${details.exception}');
          return;
        }
        defaultOnError?.call(details);
      };

      runApp(const NiimbotLabelApp());
    },
    (error, stack) {
      if (_isPrinterTimeout(error)) {
        debugPrint('Ignored printer timeout: $error');
        return;
      }
      // Re-surface anything unexpected so it's still visible in logs.
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    },
  );
}

/// The niim_blue_flutter heartbeat/info-poll timeouts we intentionally swallow.
bool _isPrinterTimeout(Object error) =>
    error is Exception &&
    error.toString().contains('Timeout waiting response');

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
