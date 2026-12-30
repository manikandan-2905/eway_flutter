import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/app_config.dart';
import '../models/invoice_models.dart';

class SecureStorageService {
  SecureStorageService._();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const String _keyServerUrl = 'EWAY_SECURE_SERVER_URL';
  static const String _keyInvoicesCache = 'EWAY_SECURE_INVOICES_CACHE';
  static const String _keyCatalogCache = 'EWAY_SECURE_CATALOG_CACHE';

  /// Validates that remote URLs use HTTPS, allowing HTTP only for local/LAN hosts.
  static bool isAllowedServerUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
    if (uri.scheme == 'https') return true;
    if (uri.scheme == 'http') {
      final host = uri.host.toLowerCase();
      return host == 'localhost' ||
          host == '127.0.0.1' ||
          host == '10.0.2.2' ||
          host.startsWith('192.168.') ||
          host.startsWith('10.');
    }
    return false;
  }

  static Future<String> getServerUrl() async {
    try {
      final saved = await _storage.read(key: _keyServerUrl);
      if (saved != null && saved.trim().isNotEmpty && isAllowedServerUrl(saved)) {
        return saved.trim().replaceAll(RegExp(r'/+$'), '');
      }
    } catch (_) {
      // Fall back to configured default
    }
    return AppConfig.defaultServerUrl;
  }

  static Future<void> saveServerUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (!isAllowedServerUrl(cleaned)) {
      throw ArgumentError(
        'Use HTTPS for remote servers (HTTP is only allowed for local/LAN IPs).',
      );
    }
    await _storage.write(key: _keyServerUrl, value: cleaned);
  }

  static Future<List<InvoiceRecord>> getCachedInvoices() async {
    try {
      final raw = await _storage.read(key: _keyInvoicesCache);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .map((e) => InvoiceRecord.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {
      // Ignore corrupted cache
    }
    return [];
  }

  static Future<void> saveCachedInvoices(List<InvoiceRecord> invoices) async {
    try {
      final encoded = jsonEncode(invoices.map((e) => e.toCacheJson()).toList());
      await _storage.write(key: _keyInvoicesCache, value: encoded);
    } catch (_) {
      // Ignore storage write errors
    }
  }

  static Future<Map<String, dynamic>?> getCachedCatalog() async {
    try {
      final raw = await _storage.read(key: _keyCatalogCache);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Ignore corrupted cache
    }
    return null;
  }

  static Future<void> saveCachedCatalog(Map<String, dynamic> catalog) async {
    try {
      await _storage.write(key: _keyCatalogCache, value: jsonEncode(catalog));
    } catch (_) {
      // Ignore storage write errors
    }
  }
}
