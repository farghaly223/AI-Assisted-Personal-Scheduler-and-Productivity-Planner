import 'package:flutter/material.dart';

import 'theme/app_theme.dart';
import 'login/login_screen.dart';


void main() {
  runApp(const DaylaApp());
}

class DaylaApp extends StatelessWidget {
  const DaylaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DAYLA',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const LoginScreen(),
    );
  }
}
