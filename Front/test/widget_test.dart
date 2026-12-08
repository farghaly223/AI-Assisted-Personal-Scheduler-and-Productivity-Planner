// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:grad_project/main.dart';
import 'package:grad_project/otp/otp_screen.dart';
import 'package:grad_project/services/auth_service.dart';

void main() {
  testWidgets('DAYLA app smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const DaylaApp());

    // Verify that the DAYLA screen renders.
    expect(find.text('DAYLA'), findsWidgets);
  });

  testWidgets('sign in keeps the session and opens the authenticated profile',
      (tester) async {
    final auth = AuthService(
      baseUrl: 'http://10.0.2.2:8000/api/v1',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          return http.Response(jsonEncode({
            'user': {'id': 'test-user'},
            'session': {'access_token': 'test-access', 'refresh_token': 'test-refresh'},
            'confirmation_required': false,
          }), 200);
        }
        expect(request.url.path, '/api/v1/profiles/me');
        expect(request.headers['authorization'], 'Bearer test-access');
        return http.Response(jsonEncode({'id': 'test-user', 'full_name': 'Test Student'}), 200);
      }),
    );
    await tester.pumpWidget(DaylaApp(authService: auth));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'student@example.com');
    await tester.enterText(fields.at(1), 'ExamplePassword1!');
    final signIn = find.text('Sign In');
    await tester.ensureVisible(signIn);
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(auth.session?.refreshToken, 'test-refresh');
    expect(find.text('Test Student'), findsOneWidget);
  });

  testWidgets('pending verification can be reopened from login', (tester) async {
    await tester.pumpWidget(const DaylaApp());
    await tester.enterText(find.byType(TextFormField).first, 'student@example.com');
    final verify = find.text('Verify email');
    await tester.ensureVisible(verify);
    await tester.tap(verify);
    await tester.pumpAndSettle();
    expect(tester.widget<OtpScreen>(find.byType(OtpScreen)).email, 'student@example.com');
    expect(find.text('Resend code'), findsOneWidget);
  });

  for (final duplicate in [false, true]) {
    testWidgets(
      duplicate
          ? 'duplicate registration can resend and complete verification'
          : 'registration with a session opens the authenticated profile',
      (tester) async {
        const email = 'student@example.com';
        const password = 'ExamplePassword1!';
        final sessionBody = jsonEncode({
          'user': {'id': 'test-user'},
          'session': {'access_token': 'test-access', 'refresh_token': 'test-refresh'},
          'confirmation_required': false,
        });
        final auth = AuthService(
          baseUrl: 'http://10.0.2.2:8000/api/v1',
          client: MockClient((request) async {
            switch (request.url.path) {
              case '/api/v1/auth/register':
                expect(jsonDecode(request.body)['email'], email);
                if (duplicate) {
                  return http.Response(jsonEncode({
                    'error': {'code': 'email_already_registered', 'message': 'Email is already registered'},
                  }), 409);
                }
                return http.Response(sessionBody, 201);
              case '/api/v1/auth/resend-otp':
                expect(jsonDecode(request.body)['email'], email);
                return http.Response(jsonEncode({'message': 'Verification code resent'}), 202);
              case '/api/v1/auth/verify-otp':
                expect(jsonDecode(request.body), {'email': email, 'token': '123456'});
                return http.Response(sessionBody, 200);
              default:
                expect(request.url.path, '/api/v1/profiles/me');
                expect(request.headers['authorization'], 'Bearer test-access');
                return http.Response(jsonEncode({'id': 'test-user', 'full_name': 'Test Student'}), 200);
            }
          }),
        );
        await tester.pumpWidget(DaylaApp(authService: auth));
        final register = find.text('Create an account');
        await tester.ensureVisible(register);
        await tester.tap(register);
        await tester.pumpAndSettle();

        final fields = find.byType(TextFormField);
        final inputs = ['Test Student', email, password, password];
        for (var i = 0; i < inputs.length; i++) {
          await tester.ensureVisible(fields.at(i));
          await tester.enterText(fields.at(i), inputs[i]);
        }
        final terms = find.byType(Checkbox);
        await tester.ensureVisible(terms);
        await tester.tap(terms);
        final submit = find.text('Create Account');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();

        if (duplicate) {
          await tester.tap(find.text('Verify email'));
          await tester.pumpAndSettle();
          expect(auth.session, isNull);
          final resend = find.text('Resend code');
          await tester.ensureVisible(resend);
          await tester.tap(resend);
          await tester.pumpAndSettle();
          expect(find.text('Verification code resent'), findsOneWidget);
          expect(find.textContaining('Resend in '), findsOneWidget);
          final codeFields = find.byType(TextField);
          for (var i = 0; i < 6; i++) {
            await tester.enterText(codeFields.at(i), '${i + 1}');
          }
          final verify = find.text('Verify');
          await tester.ensureVisible(verify);
          await tester.tap(verify);
          await tester.pumpAndSettle();
        }
        expect(auth.session?.userId, 'test-user');
        expect(find.text('Test Student'), findsOneWidget);
      },
    );
  }
}
