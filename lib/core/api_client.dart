import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../screens/auth/login_screen.dart';
import '../services/auth_service.dart';
import '../services/fcm_service.dart';

class ApiClient {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const String _definedBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static const String appEnv = String.fromEnvironment(
    'APP_ENV',
    defaultValue: kReleaseMode ? 'production' : 'development',
  );

  static const String supportPhone = String.fromEnvironment(
    'SUPPORT_PHONE',
    defaultValue: '',
  );

  static const String supportEmail = String.fromEnvironment(
    'SUPPORT_EMAIL',
    defaultValue: 'retribusi.pkplh@kuduskab.go.id',
  );

  static bool _isHandlingUnauthorized = false;

  /// Menentukan base URL API berdasarkan --dart-define=API_BASE_URL atau APP_ENV.
  /// - production: HTTPS
  /// - emulator: http://10.0.2.2:8000/api/mobile
  /// - development (web/desktop): http://127.0.0.1:8000/api/mobile
  static String get baseUrl {
    if (_definedBaseUrl.isNotEmpty) {
      return _definedBaseUrl.replaceAll(RegExp(r'/+$'), '');
    }

    if (appEnv == 'production') {
      return 'https://retribusi.kuduskab.go.id/api/mobile';
    }

    if (appEnv == 'emulator' ||
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)) {
      return 'http://10.0.2.2:8000/api/mobile';
    }

    return 'http://127.0.0.1:8000/api/mobile';
  }

  /// Root origin server (misal: https://retribusi.kuduskab.go.id) untuk aset storage.
  static String get originBaseUrl {
    final uri = Uri.parse(baseUrl);
    final portSegment =
        uri.hasPort && uri.port != 80 && uri.port != 443 ? ':${uri.port}' : '';
    return '${uri.scheme}://${uri.host}$portSegment';
  }

  /// Membangun URL gambar/dokumen backend dengan aman tanpa merusak path /storage/.
  static String? resolveStorageUrl(String? rawPath) {
    if (rawPath == null || rawPath.trim().isEmpty) return null;
    final trimmed = rawPath.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/storage/')) {
      return '$originBaseUrl$trimmed';
    }
    if (trimmed.startsWith('storage/')) {
      return '$originBaseUrl/$trimmed';
    }
    return '$originBaseUrl/storage/$trimmed';
  }

  static const Map<String, String> headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  static Future<Map<String, String>> authHeaders({
    bool jsonContent = true,
  }) async {
    final token = await AuthService.getToken();
    return {
      if (jsonContent) 'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<http.Response> get(
    String path, {
    Duration timeout = const Duration(seconds: 15),
    bool handleAuthErrors = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final hdrs = await authHeaders(jsonContent: false);
    final response = await http.get(uri, headers: hdrs).timeout(timeout);
    if (handleAuthErrors) {
      await _inspectResponseStatus(response);
    }
    return response;
  }

  static Future<http.Response> post(
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 15),
    bool handleAuthErrors = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final hdrs = await authHeaders(jsonContent: true);
    final response = await http
        .post(uri, headers: hdrs, body: body)
        .timeout(timeout);
    if (handleAuthErrors) {
      await _inspectResponseStatus(response);
    }
    return response;
  }

  static Future<http.Response> put(
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 15),
    bool handleAuthErrors = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final hdrs = await authHeaders(jsonContent: true);
    final response = await http
        .put(uri, headers: hdrs, body: body)
        .timeout(timeout);
    if (handleAuthErrors) {
      await _inspectResponseStatus(response);
    }
    return response;
  }

  static Future<http.Response> delete(
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 15),
    bool handleAuthErrors = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final hdrs = await authHeaders(jsonContent: true);
    final response = await http
        .delete(uri, headers: hdrs, body: body)
        .timeout(timeout);
    if (handleAuthErrors) {
      await _inspectResponseStatus(response);
    }
    return response;
  }

  static bool isNetworkException(Object error) {
    return error is SocketException ||
        error is TimeoutException ||
        error is http.ClientException;
  }

  static Future<void> handleAuthStatusCode(
    int statusCode, {
    String? message,
  }) async {
    if (statusCode == 401) {
      if (_isHandlingUnauthorized) return;
      _isHandlingUnauthorized = true;
      try {
        await AuthService.clearLocalSessionOnly();
        FcmService.messengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              message ?? 'Sesi Anda telah berakhir. Silakan login kembali.',
            ),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
        navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      } finally {
        _isHandlingUnauthorized = false;
      }
    } else if (statusCode == 403) {
      FcmService.messengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            message ?? 'Anda tidak memiliki izin untuk mengakses fitur ini.',
          ),
          backgroundColor: const Color(0xFFD97706),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  static Future<void> _inspectResponseStatus(http.Response response) async {
    if (response.statusCode == 401 || response.statusCode == 403) {
      await handleAuthStatusCode(response.statusCode);
    }
  }
}
