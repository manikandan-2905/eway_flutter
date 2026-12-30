import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/invoice_models.dart';
import 'secure_storage_service.dart';

class PingResult {
  final bool online;
  final int latencyMs;
  final List<InvoiceRecord> invoices;

  const PingResult({
    required this.online,
    required this.latencyMs,
    required this.invoices,
  });
}

class InvoiceApiService {
  InvoiceApiService._();

  static const Duration _timeout = Duration(seconds: 10);

  static Uri _endpoint(String baseUrl, String path) {
    final cleanBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final prefix = AppConfig.apiPrefix;
    return Uri.parse('$cleanBase$prefix$path');
  }

  static Map<String, String> _headers({bool jsonBody = false}) {
    final headers = <String, String>{
      'Accept': 'application/json',
    };
    if (jsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    final apiKey = AppConfig.appApiKey;
    if (apiKey.isNotEmpty) {
      headers['x-api-key'] = apiKey;
    }
    return headers;
  }

  static Future<PingResult> pingAndFetchInvoices(String baseUrl) async {
    final stopwatch = Stopwatch()..start();
    try {
      final res = await http
          .get(_endpoint(baseUrl, '/invoices'), headers: _headers())
          .timeout(_timeout);
      stopwatch.stop();

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        final list = decoded is List
            ? decoded
                .map((e) =>
                    InvoiceRecord.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList()
            : <InvoiceRecord>[];
        return PingResult(
          online: true,
          latencyMs: stopwatch.elapsedMilliseconds,
          invoices: list,
        );
      }
      return PingResult(
        online: false,
        latencyMs: stopwatch.elapsedMilliseconds,
        invoices: const [],
      );
    } catch (_) {
      stopwatch.stop();
      return PingResult(
        online: false,
        latencyMs: stopwatch.elapsedMilliseconds,
        invoices: const [],
      );
    }
  }

  static Future<void> fetchProductCatalog(String baseUrl) async {
    try {
      final res = await http
          .get(_endpoint(baseUrl, '/invoices/products'), headers: _headers())
          .timeout(_timeout);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);
          AppConfig.updateCatalogFromBackend(map);
          await SecureStorageService.saveCachedCatalog(map);
        }
      }
    } catch (_) {
      // Keep local fallback catalog when offline
    }
  }

  static Future<bool> verifyAdminPin(String baseUrl, String pin) async {
    final res = await http
        .post(
          _endpoint(baseUrl, '/admin/verify-pin'),
          headers: _headers(jsonBody: true),
          body: jsonEncode({'pin': pin}),
        )
        .timeout(_timeout);
    try {
      final decoded = jsonDecode(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return decoded is Map && decoded['success'] == true;
      }
      final msg = decoded is Map
          ? (decoded['message'] ?? 'Invalid PIN').toString()
          : 'Invalid PIN';
      throw Exception(msg);
    } on FormatException {
      if (res.statusCode == 404) {
        throw Exception(
          'Admin API not found on this server (404). Deploy updated backend or switch to Local URL.',
        );
      }
      throw Exception('Unexpected server response (HTTP ${res.statusCode}).');
    }
  }

  static Future<void> saveAdminConfig(
    String baseUrl, {
    required String pin,
    required Map<String, ProductTypeConfig> productTypes,
    required Map<String, List<ProductVariety>> productVarieties,
    required CompanyInfo companyInfo,
    required String action,
    required String summary,
    Map<String, dynamic>? details,
  }) async {
    final res = await http
        .put(
          _endpoint(baseUrl, '/admin/config'),
          headers: _headers(jsonBody: true),
          body: jsonEncode({
            'pin': pin,
            'productTypes': {
              for (final e in productTypes.entries) e.key: e.value.toJson(),
            },
            'productVarieties': {
              for (final e in productVarieties.entries)
                e.key: e.value.map((v) => v.toJson()).toList(),
            },
            'companyInfo': companyInfo.toJson(),
            'action': action,
            'summary': summary,
            'details': details ?? <String, dynamic>{},
          }),
        )
        .timeout(_timeout);

    final decoded = jsonDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300 && decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      AppConfig.updateCatalogFromBackend(map);
      await SecureStorageService.saveCachedCatalog(map);
      return;
    }
    final msg = decoded is Map
        ? (decoded['message'] ?? 'Failed to update configuration').toString()
        : 'Failed to update configuration';
    throw Exception(msg);
  }

  static Future<List<Map<String, dynamic>>> fetchAdminHistory(
    String baseUrl,
  ) async {
    final res = await http
        .get(_endpoint(baseUrl, '/admin/history'), headers: _headers())
        .timeout(_timeout);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final decoded = jsonDecode(res.body);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }
    throw Exception('Failed to load admin history (HTTP ${res.statusCode})');
  }

  static Future<InvoiceRecord> createInvoice(
    String baseUrl,
    InvoiceRecord draft, {
    required bool generateEway,
  }) async {
    final res = await http
        .post(
          _endpoint(baseUrl, '/invoices'),
          headers: _headers(jsonBody: true),
          body: jsonEncode(draft.toCreatePayload(generateEway: generateEway)),
        )
        .timeout(const Duration(seconds: 20));

    final decoded = jsonDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300 && decoded is Map) {
      return InvoiceRecord.fromJson(Map<String, dynamic>.from(decoded));
    }
    final msg = decoded is Map
        ? (decoded['message'] ?? 'Failed to save invoice').toString()
        : 'Failed to save invoice';
    throw Exception(msg);
  }

  static Future<InvoiceRecord> generateEwayForInvoice(
    String baseUrl,
    String invoiceId,
  ) async {
    final res = await http
        .post(
          _endpoint(baseUrl, '/invoices/$invoiceId/generate-eway'),
          headers: _headers(jsonBody: true),
        )
        .timeout(const Duration(seconds: 20));

    final decoded = jsonDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300 && decoded is Map) {
      return InvoiceRecord.fromJson(Map<String, dynamic>.from(decoded));
    }
    final msg = decoded is Map
        ? (decoded['message'] ?? 'Failed to generate E-Way Bill').toString()
        : 'Failed to generate E-Way Bill';
    throw Exception(msg);
  }

  static Future<void> deleteInvoice(String baseUrl, String invoiceId) async {
    final res = await http
        .delete(_endpoint(baseUrl, '/invoices/$invoiceId'), headers: _headers())
        .timeout(_timeout);

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to delete invoice (HTTP ${res.statusCode})');
    }
  }
}
