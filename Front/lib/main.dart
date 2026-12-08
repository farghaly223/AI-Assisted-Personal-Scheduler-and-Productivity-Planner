import 'package:flutter/material.dart';

import 'theme/app_theme.dart';
import 'login/login_screen.dart';
import 'services/auth_service.dart';


void main() {
  runApp(const DaylaApp());
}

class DaylaApp extends StatefulWidget {
  const DaylaApp({super.key, this.authService});

  final AuthService? authService;

  @override
  State<DaylaApp> createState() => _DaylaAppState();
}

class _DaylaAppState extends State<DaylaApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final AuthService _authService = widget.authService ??
      AuthService(baseUrl: 'http://10.0.2.2:8000/api/v1');

  LoginScreen _login() => LoginScreen(
        authService: _authService,
        onAuthenticated: _openProfile,
      );

  void _openProfile(AuthResult session) {
    _authService.keepSession(session);
    final profile = _authService.readProfile();
    _navigator.currentState!.pushAndRemoveUntil<void>(
      MaterialPageRoute(builder: (_) => Scaffold(
        appBar: AppBar(
          title: const Text('Profile'),
          actions: [
            IconButton(onPressed: _signOut, icon: const Icon(Icons.logout), tooltip: 'Sign out'),
          ],
        ),
        body: Center(child: FutureBuilder<Map<String, dynamic>>(
          future: profile,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Text('Profile could not be loaded.');
            final data = snapshot.data;
            if (data == null) return const CircularProgressIndicator();
            return Text(data['full_name']?.toString() ?? data['username']?.toString() ?? 'Signed in');
          },
        )),
      )),
      (_) => false,
    );
  }

  void _signOut() {
    _authService.clearSession();
    _navigator.currentState!.pushAndRemoveUntil<void>(
      MaterialPageRoute(builder: (_) => _login()),
      (_) => false,
    );
  }

  @override
  void dispose() {
    if (widget.authService == null) _authService.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DAYLA',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      navigatorKey: _navigator,
      home: _login(),
    );
  }
}
