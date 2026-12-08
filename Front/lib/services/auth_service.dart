import 'dart:convert';
import 'package:http/http.dart' as http;

class AuthResult {
  final bool success;
  final String message;
  final String? accessToken;
  final String? refreshToken;
  final String? userId;
  final bool confirmationRequired;
  final String? errorCode;

  const AuthResult({
    required this.success,
    required this.message,
    this.accessToken,
    this.refreshToken,
    this.userId,
    this.confirmationRequired = false,
    this.errorCode,
  });

  bool get hasSession =>
      success && accessToken?.isNotEmpty == true && refreshToken?.isNotEmpty == true;
}

class AuthService {
  final String baseUrl;
  final http.Client _client;
  AuthResult? _session;

  AuthService({
    required this.baseUrl,
    http.Client? client,
  }) : _client = client ?? http.Client();

  AuthResult? get session => _session;

  void keepSession(AuthResult result) {
    if (!result.hasSession) {
      throw ArgumentError('A complete session is required');
    }
    _session = result;
  }

  void clearSession() => _session = null;

  void close() => _client.close();

  Map<String, String> get _headers => const {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Uri _uri(String path) {
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$cleanBase$cleanPath');
  }

  Future<Map<String, dynamic>> readProfile() async {
    final accessToken = _session?.accessToken;
    if (accessToken == null) throw StateError('Sign in first');
    final response = await _client.get(
      _uri('/profiles/me'),
      headers: {..._headers, 'Authorization': 'Bearer $accessToken'},
    );
    final data = _decodeMap(response.body);
    if (response.statusCode != 200 || data['id'] != _session?.userId) {
      throw StateError('Unable to load the signed-in profile');
    }
    return data;
  }

  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.post(
        _uri('/auth/login'),
        headers: _headers,
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
        }),
      );

      final Map<String, dynamic> data = _decodeMap(response.body);

      if (response.statusCode == 200) {
        final session = data['session'] as Map<String, dynamic>?;
        final user = data['user'] as Map<String, dynamic>?;

        final result = AuthResult(
          success: true,
          message: 'Signed in successfully',
          accessToken: session?['access_token'] as String?,
          refreshToken: session?['refresh_token'] as String?,
          userId: user?['id']?.toString(),
          confirmationRequired: data['confirmation_required'] == true,
        );
        return result.hasSession
            ? result
            : const AuthResult(success: false, message: 'Sign in returned an incomplete session.');
      }

      return AuthResult(
        success: false,
        message: _extractErrorMessage(
          data,
          fallback: response.statusCode == 401
              ? 'Invalid email or password'
              : 'Sign in failed (${response.statusCode})',
        ),
      );
    } catch (_) {
      return const AuthResult(
        success: false,
        message: 'Unable to reach the server. Check your connection or base URL.',
      );
    }
  }

  Future<AuthResult> register({
    required String email,
    required String password,
    String? username,
    String? fullName,
  }) async {
    try {
      final Map<String, dynamic> payload = {
        'email': email.trim(),
        'password': password,
      };

      final trimmedUsername = username?.trim();
      if (trimmedUsername != null && trimmedUsername.isNotEmpty) {
        payload['username'] = trimmedUsername;
      }

      final trimmedFullName = fullName?.trim();
      if (trimmedFullName != null && trimmedFullName.isNotEmpty) {
        payload['full_name'] = trimmedFullName;
      }

      final response = await _client.post(
        _uri('/auth/register'),
        headers: _headers,
        body: jsonEncode(payload),
      );

      final Map<String, dynamic> data = _decodeMap(response.body);

      if (response.statusCode == 201 || response.statusCode == 200) {
        final session = data['session'] as Map<String, dynamic>?;
        final user = data['user'] as Map<String, dynamic>?;
        final needsOtp =
            data['confirmation_required'] == true || session == null;

        final result = AuthResult(
          success: true,
          message: needsOtp
              ? 'Account created. Enter the 6-digit verification code sent to your email.'
              : 'Account created successfully',
          accessToken: session?['access_token'] as String?,
          refreshToken: session?['refresh_token'] as String?,
          userId: user?['id']?.toString(),
          confirmationRequired: needsOtp,
        );
        return needsOtp || result.hasSession
            ? result
            : const AuthResult(success: false, message: 'Registration returned an incomplete session.');
      }

      final error = data['error'];
      return AuthResult(
        success: false,
        errorCode: error is Map<String, dynamic> ? error['code'] as String? : null,
        message: _extractErrorMessage(
          data,
          fallback: response.statusCode == 409
              ? 'Email is already registered'
              : 'Registration failed (${response.statusCode})',
        ),
      );
    } catch (_) {
      return const AuthResult(
        success: false,
        message: 'Unable to reach the server. Check your connection or base URL.',
      );
    }
  }

  Future<AuthResult> verifySignupOtp({
    required String email,
    required String token,
  }) async {
    try {
      final response = await _client.post(
        _uri('/auth/verify-otp'),
        headers: _headers,
        body: jsonEncode({
          'email': email.trim(),
          'token': token.trim(),
        }),
      );

      final Map<String, dynamic> data = _decodeMap(response.body);

      if (response.statusCode == 200) {
        final session = data['session'] as Map<String, dynamic>?;
        final user = data['user'] as Map<String, dynamic>?;

        return AuthResult(
          success: true,
          message: 'Email verified successfully',
          accessToken: session?['access_token'] as String?,
          refreshToken: session?['refresh_token'] as String?,
          userId: user?['id']?.toString(),
        );
      }

      return AuthResult(
        success: false,
        message: _extractErrorMessage(
          data,
          fallback: 'Invalid or expired verification code',
        ),
      );
    } catch (_) {
      return const AuthResult(
        success: false,
        message: 'Unable to verify code right now.',
      );
    }
  }

  Future<AuthResult> resendSignupOtp({required String email}) async {
    try {
      final response = await _client.post(
        _uri('/auth/resend-otp'),
        headers: _headers,
        body: jsonEncode({
          'email': email.trim(),
        }),
      );

      final Map<String, dynamic> data = _decodeMap(response.body);

      if (response.statusCode == 202 || response.statusCode == 200) {
        return AuthResult(
          success: true,
          message: data['message']?.toString() ??
              'If this email has an unconfirmed account, a verification code will be sent.',
        );
      }

      return AuthResult(
        success: false,
        message: _extractErrorMessage(
          data,
          fallback: 'Could not resend verification code',
        ),
      );
    } catch (_) {
      return const AuthResult(
        success: false,
        message: 'Unable to resend verification code right now.',
      );
    }
  }

  Map<String, dynamic> _decodeMap(String body) {
    if (body.isEmpty) return const {};
    final decoded = jsonDecode(body);
    return decoded is Map<String, dynamic> ? decoded : const {};
  }

  String _extractErrorMessage(
      Map<String, dynamic> data, {
        required String fallback,
      }) {
    final error = data['error'];
    if (error is Map<String, dynamic>) {
      final msg = error['message'];
      if (msg is String && msg.isNotEmpty) return msg;
    }
    final detail = data['detail'];
    if (detail is String && detail.isNotEmpty) return detail;
    if (detail is Map<String, dynamic>) {
      final msg = detail['message'] ?? detail['error'];
      if (msg is String && msg.isNotEmpty) return msg;
    }
    final message = data['message'] ?? (error is String ? error : null);
    if (message is String && message.isNotEmpty) return message;
    return fallback;
  }
}
