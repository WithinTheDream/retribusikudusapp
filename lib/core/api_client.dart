class ApiClient {
  /// Konfigurasi URL API:
  /// - Default pengembangan lokal: http://127.0.0.1:8000/api/mobile (pakai `adb reverse tcp:8000 tcp:8000` untuk HP via USB)
  /// - Build produksi / rilis:
  ///   `flutter build apk --release --dart-define=API_BASE_URL=https://domain-anda.go.id/api/mobile`
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000/api/mobile',
  );

  static const Map<String, String> headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  /// Mengembalikan origin server tanpa suffix `/api/mobile` atau `/api`.
  static String get serverOrigin {
    final uri = Uri.tryParse(baseUrl);
    if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
      final portPart = uri.hasPort ? ':${uri.port}' : '';
      return '${uri.scheme}://${uri.host}$portPart';
    }
    return baseUrl.replaceFirst(RegExp(r'/api(/mobile)?/?$'), '');
  }

  /// Mengubah path media relatif (misal `banners/abc.jpg`, `storage/pengambilan_sampah/x.jpg`, `/storage/...`, atau full URL)
  /// menjadi URL gambar valid yang mengarah ke server aktif.
  static String? resolveMediaUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final parsed = Uri.tryParse(trimmed);
      // Jika server mengembalikan URL localhost/127.0.0.1 sementara aplikasi berjalan terhadap host lain (misal LAN/produksi),
      // sesuaikan origin-nya ke serverOrigin aktif.
      if (parsed != null &&
          (parsed.host == 'localhost' || parsed.host == '127.0.0.1')) {
        return '$serverOrigin${parsed.path}${parsed.hasQuery ? '?${parsed.query}' : ''}';
      }
      return trimmed;
    }

    final cleanPath = trimmed.startsWith('/') ? trimmed.substring(1) : trimmed;
    if (cleanPath.startsWith('storage/')) {
      return '$serverOrigin/$cleanPath';
    }
    return '$serverOrigin/storage/$cleanPath';
  }
}
