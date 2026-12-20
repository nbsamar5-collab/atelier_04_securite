import 'package:flutter/material.dart';

import 'screens/security_audit_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Atelier04App());
}

class Atelier04App extends StatelessWidget {
  const Atelier04App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Atelier 04 - Sécurité',
      theme: ThemeData.dark(useMaterial3: true),
      home: const SecurityAuditScreen(),
    );
  }
}
