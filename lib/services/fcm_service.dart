import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_client.dart';
import 'auth_service.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  debugPrint(
    'FCM Background message: ${message.messageId} - ${message.notification?.title}',
  );
}

class FcmService {
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static bool get isSupportedPlatform =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static String get _platformName {
    if (kIsWeb) return 'web';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    return 'android';
  }

  static Future<void> initialize() async {
    if (!isSupportedPlatform) {
      debugPrint(
        'FCM: Platform $defaultTargetPlatform belum didukung untuk Firebase Messaging, melewati init.',
      );
      return;
    }

    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);

      // ignore: deprecated_member_use
      final String? token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fcm_token', token);
        await syncTokenWithBackend(token);
      }

      // ignore: deprecated_member_use
      messaging.onTokenRefresh.listen((newToken) async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fcm_token', newToken);
        await syncTokenWithBackend(newToken);
      });

      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        final notification = message.notification;
        if (notification == null) return;

        final type = (message.data['type'] ?? '').toString();
        final prefs = await SharedPreferences.getInstance();
        if (type == 'tagihan' && !(prefs.getBool('notif_tagihan') ?? true)) {
          return;
        }
        if (type == 'status' && !(prefs.getBool('notif_status') ?? true)) {
          return;
        }

        messengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notification.title ?? 'Notifikasi Retribusi Kudus',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (notification.body != null)
                  Text(
                    notification.body!,
                    style: const TextStyle(fontSize: 12),
                  ),
              ],
            ),
            backgroundColor: const Color(0xFF059669),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      });
    } catch (e) {
      debugPrint('FCM Init Error: $e');
    }
  }

  static Future<void> syncTokenWithBackend([String? explicitToken]) async {
    try {
      final authToken = await AuthService.getToken();
      if (authToken == null || authToken.isEmpty) return;

      final prefs = await SharedPreferences.getInstance();
      final fcmToken = explicitToken ?? prefs.getString('fcm_token');
      if (fcmToken == null || fcmToken.isEmpty) return;

      final url = Uri.parse('${ApiClient.baseUrl}/fcm-token');
      await http
          .post(
            url,
            headers: {
              ...ApiClient.headers,
              'Authorization': 'Bearer $authToken',
            },
            body: jsonEncode({
              'fcm_token': fcmToken,
              'platform': _platformName,
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('FCM Sync Token Error: $e');
    }
  }

  static Future<void> revokeTokenFromBackend({String? token}) async {
    try {
      final authToken = token ?? await AuthService.getToken();
      if (authToken == null || authToken.isEmpty) return;

      final prefs = await SharedPreferences.getInstance();
      final fcmToken = prefs.getString('fcm_token');

      final url = Uri.parse('${ApiClient.baseUrl}/fcm-token');
      await http
          .delete(
            url,
            headers: {
              ...ApiClient.headers,
              'Authorization': 'Bearer $authToken',
            },
            body: jsonEncode({
              if (fcmToken != null && fcmToken.isNotEmpty)
                'fcm_token': fcmToken,
            }),
          )
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('FCM Revoke Token Error: $e');
    }
  }
}
