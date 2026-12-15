import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_client.dart';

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

  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel _highImportanceChannel =
      AndroidNotificationChannel(
        'high_importance_channel',
        'Notifikasi Retribusi Kudus',
        description:
            'Notifikasi penting pengambilan sampah, tagihan, pengajuan, dan pengumuman Dinas PKPLH Kudus.',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

  static bool _localNotificationsInitialized = false;

  static bool get isSupportedPlatform =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static Future<void> _initLocalNotifications() async {
    if (_localNotificationsInitialized || kIsWeb) return;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(settings: initSettings);

    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(_highImportanceChannel);
      await androidPlugin?.requestNotificationsPermission();
    }

    _localNotificationsInitialized = true;
  }

  static Future<bool> _isNotificationTypeEnabled(String? type) async {
    final prefs = await SharedPreferences.getInstance();
    switch (type) {
      case 'pengambilan_sampah':
        return prefs.getBool('notif_pengambilan') ?? true;
      case 'tagihan':
        return prefs.getBool('notif_tagihan') ?? true;
      case 'pengajuan_disetujui':
      case 'pengajuan':
        return prefs.getBool('notif_status') ?? true;
      default:
        return true;
    }
  }

  static Future<void> _showLocalNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb || !_localNotificationsInitialized) return;

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _highImportanceChannel.id,
        _highImportanceChannel.name,
        channelDescription: _highImportanceChannel.description,
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        icon: '@mipmap/ic_launcher',
        styleInformation: BigTextStyleInformation(body),
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _localNotifications.show(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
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
      await _initLocalNotifications();

      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );

      final messaging = FirebaseMessaging.instance;

      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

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
      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        debugPrint(
          'FCM Foreground message: ${message.notification?.title} - ${message.notification?.body} (data: ${message.data})',
        );

        final type = message.data['type']?.toString();
        final allowed = await _isNotificationTypeEnabled(type);
        if (!allowed) {
          debugPrint('FCM: Notifikasi tipe "$type" dinonaktifkan oleh user.');
          return;
        }

        final title =
            message.notification?.title ??
            message.data['title']?.toString() ??
            'Notifikasi Retribusi Kudus';
        final body =
            message.notification?.body ?? message.data['body']?.toString() ?? '';

        // 1. Tampilkan notifikasi sistem heads-up (muncul di status bar & berbunyi meski sedang foreground / tertutup dialog)
        await _showLocalNotification(
          title: title,
          body: body,
          payload: jsonEncode(message.data),
        );

        // 2. Tampilkan banner SnackBar ringan sebagai penanda in-app
        messengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (body.isNotEmpty)
                  Text(body, style: const TextStyle(fontSize: 12)),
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
      final prefs = await SharedPreferences.getInstance();
      final authToken = prefs.getString('token');
      if (authToken == null) return;

      String? fcmToken = explicitToken ?? prefs.getString('fcm_token');
      if ((fcmToken == null || fcmToken.isEmpty) && isSupportedPlatform) {
        try {
          // ignore: deprecated_member_use
          fcmToken = await FirebaseMessaging.instance.getToken();
          if (fcmToken != null && fcmToken.isNotEmpty) {
            await prefs.setString('fcm_token', fcmToken);
          }
        } catch (_) {}
      }
      if (fcmToken == null || fcmToken.isEmpty) return;

      final url = Uri.parse('${ApiClient.baseUrl}/fcm-token');
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $authToken',
            },
            body: jsonEncode({'fcm_token': fcmToken}),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        debugPrint('FCM Token synced successfully with backend');
      }
    } catch (e) {
      debugPrint('FCM Sync Token Error: $e');
    }
  }
}
