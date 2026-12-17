import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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
  static final Set<String> _recentMessageIds = <String>{};

  static bool get isSupportedPlatform =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static String get _platformName {
    if (kIsWeb) return 'web';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    return 'android';
  }

  /// Mengecek apakah messageId sudah pernah diproses agar tidak terjadi notifikasi ganda.
  @visibleForTesting
  static bool markMessageProcessed(String? messageId) {
    if (messageId == null || messageId.isEmpty) return true;
    if (_recentMessageIds.contains(messageId)) return false;
    if (_recentMessageIds.length >= 50) {
      _recentMessageIds.remove(_recentMessageIds.first);
    }
    _recentMessageIds.add(messageId);
    return true;
  }

  @visibleForTesting
  static void clearProcessedMessages() {
    _recentMessageIds.clear();
  }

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
      final androidPlugin =
          _localNotifications
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      await androidPlugin?.createNotificationChannel(_highImportanceChannel);
      await androidPlugin?.requestNotificationsPermission();
    }

    _localNotificationsInitialized = true;
  }

  static Future<bool> isNotificationTypeEnabled(String? type) async {
    final prefs = await SharedPreferences.getInstance();
    switch ((type ?? '').toLowerCase()) {
      case 'tagihan':
        return prefs.getBool('notif_tagihan') ?? true;
      case 'status':
      case 'pengajuan':
      case 'pengajuan_disetujui':
      case 'pengajuan_ditolak':
      case 'pengajuan_perbaikan':
        return prefs.getBool('notif_status') ?? true;
      case 'pengambilan':
      case 'pengambilan_sampah':
        return prefs.getBool('notif_pengambilan') ?? true;
      case 'pembayaran':
        return prefs.getBool('notif_pembayaran') ?? true;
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
      try {
        await _initLocalNotifications();
      } catch (e) {
        debugPrint('Local Notifications Init Warning: $e');
      }

      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );

      final messaging = FirebaseMessaging.instance;

      // Nonaktifkan alert bawaan iOS foreground agar tidak duplikat dengan local notification
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );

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
        if (!markMessageProcessed(message.messageId)) {
          return;
        }

        final type = (message.data['type'] ?? '').toString();
        final allowed = await isNotificationTypeEnabled(type);
        if (!allowed) {
          return;
        }

        final title =
            message.notification?.title ??
            message.data['title']?.toString() ??
            'Notifikasi Retribusi Kudus';
        final body =
            message.notification?.body ?? message.data['body']?.toString() ?? '';

        if (title.isEmpty && body.isEmpty) return;

        // Tampilkan heads-up local notification pada mobile; fallback SnackBar pada web / bila plugin belum aktif
        if (!kIsWeb && _localNotificationsInitialized) {
          await _showLocalNotification(
            title: title,
            body: body,
            payload: jsonEncode(message.data),
          );
        } else {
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
        }
      });
    } catch (e) {
      debugPrint('FCM Init Error (Firebase mungkin belum dikonfigurasi): $e');
    }
  }

  static Future<void> syncTokenWithBackend([String? explicitToken]) async {
    try {
      final authToken = await AuthService.getToken();
      if (authToken == null || authToken.isEmpty) return;

      final prefs = await SharedPreferences.getInstance();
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
