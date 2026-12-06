import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:grad_project/login/login_screen.dart';
import 'package:grad_project/otp/otp_screen.dart';
import 'package:grad_project/services/auth_service.dart';

void main() {
  testWidgets(
    'OtpScreen verifies 6-digit code via AuthService and navigates to LoginScreen',
    (tester) async {
      String? capturedEmail;
      String? capturedToken;

      final mockClient = MockClient((request) async {
        expect(request.url.toString(), 'http://10.0.2.2:8000/api/v1/auth/verify-otp');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedEmail = body['email'] as String?;
        capturedToken = body['token'] as String?;
        return http.Response(
          jsonEncode({'user': {'id': 'user-1'}, 'session': null}),
          200,
        );
      });

      final authService = AuthService(
        baseUrl: 'http://10.0.2.2:8000/api/v1',
        client: mockClient,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: OtpScreen(
            email: 'alex@example.com',
            authService: authService,
          ),
        ),
      );
      await tester.pump();

      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(6));
      for (var i = 0; i < 6; i++) {
        await tester.enterText(fields.at(i), '${i + 1}');
      }
      await tester.pump();

      await tester.tap(find.text('Verify'));
      await tester.pumpAndSettle();

      expect(capturedEmail, 'alex@example.com');
      expect(capturedToken, '123456');
      expect(find.byType(LoginScreen), findsOneWidget);
    },
  );

  testWidgets(
    'OtpScreen resends code via AuthService and back / change email pop cleanly',
    (tester) async {
      String? resendEmail;

      final mockClient = MockClient((request) async {
        expect(request.url.toString(), 'http://10.0.2.2:8000/api/v1/auth/resend-otp');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        resendEmail = body['email'] as String?;
        return http.Response(
          jsonEncode({'message': 'Verification code resent'}),
          202,
        );
      });

      final authService = AuthService(
        baseUrl: 'http://10.0.2.2:8000/api/v1',
        client: mockClient,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => OtpScreen(
                        email: 'alex@example.com',
                        authService: authService,
                        resendCooldownDuration: Duration.zero,
                      ),
                    ),
                  );
                },
                child: const Text('Go OTP'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Go OTP'));
      await tester.pumpAndSettle();
      expect(find.byType(OtpScreen), findsOneWidget);

      await tester.tap(find.text('Resend code'));
      await tester.pumpAndSettle();
      expect(resendEmail, 'alex@example.com');
      expect(find.text('Verification code resent'), findsOneWidget);

      await tester.ensureVisible(find.text('Change email address'));
      await tester.tap(find.text('Change email address'));
      await tester.pumpAndSettle();
      expect(find.byType(OtpScreen), findsNothing);
      expect(find.text('Go OTP'), findsOneWidget);

      // Verify top-left back (<) also pops cleanly.
      await tester.tap(find.text('Go OTP'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(OtpScreen), findsNothing);
      expect(find.text('Go OTP'), findsOneWidget);
    },
  );
}
