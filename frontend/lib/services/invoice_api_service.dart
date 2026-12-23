import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/invoice_models.dart';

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

  static Future<PingResult> pingAndFetchInvoices(String baseUrl) async {
    final stopwatch = Stopwatch()..start();
    try {
      final res = await http
          .get(
            _endpoint(baseUrl, '/invoices'),
            headers: const {'Accept': 'application/json'},
          )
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

  static Future<InvoiceRecord> createInvoice(
    String baseUrl,
    InvoiceRecord draft, {
    required bool generateEway,
  }) async {
    final res = await http
        .post(
          _endpoint(baseUrl, '/invoices'),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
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
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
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
        .delete(
          _endpoint(baseUrl, '/invoices/$invoiceId'),
          headers: const {'Accept': 'application/json'},
        )
        .timeout(_timeout);

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to delete invoice (HTTP ${res.statusCode})');
    }
  }
}
