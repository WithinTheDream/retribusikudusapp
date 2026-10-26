import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_client.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  debugPrint('FCM Background message: ${message.messageId} - ${message.notification?.title}');
}

class FcmService {
  static final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

  static bool get isSupportedPlatform =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  static Future<void> initialize() async {
    if (!isSupportedPlatform) {
      debugPrint('FCM: Platform $defaultTargetPlatform belum didukung untuk Firebase Messaging, melewati init.');
      return;
    }

    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;

      // Request notification permission
      NotificationSettings settings = await messaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );
      debugPrint('FCM AuthorizationStatus: ${settings.authorizationStatus}');

      // Get initial device token
      // ignore: deprecated_member_use
      String? token = await messaging.getToken();
      if (token != null) {
        debugPrint('FCM Device Token: $token');
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fcm_token', token);
        await syncTokenWithBackend(token);
      }

      // Listen for token refresh
      // ignore: deprecated_member_use
      messaging.onTokenRefresh.listen((newToken) async {
        debugPrint('FCM Token Refreshed: $newToken');
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fcm_token', newToken);
        await syncTokenWithBackend(newToken);
      });

      // Listen for incoming foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('FCM Foreground message: ${message.notification?.title} - ${message.notification?.body}');
        final notification = message.notification;
        if (notification != null) {
          messengerKey.currentState?.showSnackBar(
            SnackBar(
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification.title ?? 'Notifikasi Retribusi Kudus',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  if (notification.body != null)
                    Text(notification.body!, style: const TextStyle(fontSize: 12)),
                ],
              ),
              backgroundColor: const Color(0xFF059669),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      });
    } catch (e) {
      debugPrint('FCM Init Error: $e');
    }
  }

  static Future<void> syncTokenWithBackend([String? explicitToken]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final authToken = prefs.getString('token');
      if (authToken == null) return;

      final fcmToken = explicitToken ?? prefs.getString('fcm_token');
      if (fcmToken == null || fcmToken.isEmpty) return;

      final url = Uri.parse('${ApiClient.baseUrl}/fcm-token');
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $authToken',
        },
        body: jsonEncode({'fcm_token': fcmToken}),
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        debugPrint('FCM Token synced successfully with backend');
      }
    } catch (e) {
      debugPrint('FCM Sync Token Error: $e');
    }
  }
}
