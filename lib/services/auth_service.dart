import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_client.dart';
import 'fcm_service.dart';

class AuthService {
  static Future<Map<String, dynamic>> login(
    String username,
    String password,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiClient.baseUrl}/login'),
        headers: ApiClient.headers,
        body: jsonEncode({'email_or_username': username, 'password': password}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success']) {
        final prefs = await SharedPreferences.getInstance();
        final user = data['data']['user'] as Map<String, dynamic>;
        await prefs.setString('token', data['data']['token']);
        await prefs.setString('role', user['role']?.toString() ?? 'user');
        await prefs.setString('nama', user['nama_lengkap']?.toString() ?? '');
        await prefs.setString('username', user['username']?.toString() ?? '');
        await prefs.setString('email', user['email']?.toString() ?? '');
        await prefs.setString('no_hp', user['no_hp']?.toString() ?? '');

        // Sinkronisasi token FCM ke server
        FcmService.syncTokenWithBackend();

        return {'success': true, 'role': user['role']};
      } else {
        return {'success': false, 'message': data['message'] ?? 'Login Gagal'};
      }
    } catch (e) {
      return {'success': false, 'message': 'Terjadi kesalahan jaringan: $e'};
    }
  }

  static Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey('token');
  }

  /// Memvalidasi apakah token yang tersimpan masih aktif di server.
  /// Mengembalikan `false` (dan menghapus sesi lokal) hanya jika server menolak dengan 401.
  /// Jika perangkat sedang offline/timeout, tetap mengembalikan `true` agar mode offline tetap berjalan.
  static Future<bool> validateSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    if (token == null || token.isEmpty) return false;

    try {
      final response = await http
          .get(
            Uri.parse('${ApiClient.baseUrl}/profile'),
            headers: {...ApiClient.headers, 'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 401) {
        await prefs.clear();
        return false;
      }

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final u = body['data'];
        if (u is Map<String, dynamic>) {
          if (u['nama_lengkap'] != null) {
            await prefs.setString('nama', u['nama_lengkap'].toString());
          }
          if (u['username'] != null) {
            await prefs.setString('username', u['username'].toString());
          }
          if (u['email'] != null) {
            await prefs.setString('email', u['email'].toString());
          }
          if (u['no_hp'] != null) {
            await prefs.setString('no_hp', u['no_hp'].toString());
          }
          if (u['role'] != null) {
            await prefs.setString('role', u['role'].toString());
          }
        }
      }
      return true;
    } catch (_) {
      // Offline / jaringan tidak tersedia -> biarkan tetap masuk agar fitur offline tetap bisa digunakan
      return true;
    }
  }

  static Future<String?> getRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('role');
  }

  static Future<String?> getUserName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('nama');
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');

    if (token != null) {
      try {
        await http.post(
          Uri.parse('${ApiClient.baseUrl}/logout'),
          headers: {...ApiClient.headers, 'Authorization': 'Bearer $token'},
        );
      } catch (e) {
        // Abaikan error jaringan saat logout
      }
    }

    await prefs.clear();
  }
}
