import '../config/app_config.dart';

enum BillType { normal, eway }

/// Supports both old (TN78V3214) and new (TN78VB3214) Indian vehicle numbers.
final RegExp vehicleNumberRegex = RegExp(r'^[A-Z]{2}\d{2}[A-Z]{1,2}\d{4}$');

/// Official GSTIN format: 15 alphanumeric characters.
final RegExp gstinRegex =
    RegExp(r'^\d{2}[A-Z]{5}\d{4}[A-Z]{1}[A-Z\d]{1}Z[A-Z\d]{1}$');

class ValidationUtils {
  ValidationUtils._();

  static String normalizeVehicle(String input) =>
      input.replaceAll(RegExp(r'\s+'), '').toUpperCase();

  static bool isValidVehicle(String input) {
    final cleaned = normalizeVehicle(input);
    return vehicleNumberRegex.hasMatch(cleaned);
  }

  static bool isValidPhone(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    return digits.length == 10;
  }

  static bool isValidPincode(String input) {
    final trimmed = input.trim();
    return RegExp(r'^\d{6}$').hasMatch(trimmed);
  }

  static bool isValidGstinOrUrp(String input) {
    final upper = input.trim().toUpperCase();
    if (upper.isEmpty || upper == 'URP') return true;
    return gstinRegex.hasMatch(upper);
  }

  /// Extracts state code from the first 2 digits of a 15-character GSTIN.
  static int resolveStateCode(String gstin, {int fallbackStateCode = 33}) {
    final upper = gstin.trim().toUpperCase();
    if (upper.length == 15) {
      final parsed = int.tryParse(upper.substring(0, 2));
      if (parsed != null && parsed > 0) return parsed;
    }
    return fallbackStateCode;
  }
}

class BillNumberHelper {
  BillNumberHelper._();

  static const String normalPrefix = 'NB-';
  static const String ewayPrefix = 'EWB-';

  static bool isEwayInvoice(InvoiceRecord inv) {
    final no = inv.invoiceNo.trim().toUpperCase();
    if (no.startsWith(ewayPrefix)) return true;
    if (no.startsWith(normalPrefix)) return false;
    return inv.hasEway ||
        inv.ewbStatus == 'GENERATED' ||
        inv.ewbStatus == 'FAILED';
  }

  static int? _extractSequenceNumber(String invoiceNo, String prefix) {
    final upper = invoiceNo.trim().toUpperCase();
    if (upper.startsWith(prefix)) {
      return int.tryParse(upper.substring(prefix.length).replaceAll(RegExp(r'\D'), ''));
    }
    return int.tryParse(upper.replaceAll(RegExp(r'\D'), ''));
  }

  static String nextBillNumber(List<InvoiceRecord> invoices, BillType type) {
    final prefix = type == BillType.eway ? ewayPrefix : normalPrefix;
    int maxSeq = 0;

    for (final inv in invoices) {
      final invIsEway = isEwayInvoice(inv);
      if ((type == BillType.eway && invIsEway) ||
          (type == BillType.normal && !invIsEway)) {
        final seq = _extractSequenceNumber(inv.invoiceNo, prefix);
        if (seq != null && seq > maxSeq) {
          maxSeq = seq;
        }
      }
    }

    final next = maxSeq + 1;
    return '$prefix${next.toString().padLeft(3, '0')}';
  }
}

class InvoiceItem {
  final String id;
  final String type;
  final String name;
  final String hsn;
  final String unit;
  final double qty;
  final double rate;
  final double cgstRate;
  final double sgstRate;
  final double igstRate;

  const InvoiceItem({
    required this.id,
    required this.type,
    required this.name,
    required this.hsn,
    required this.unit,
    required this.qty,
    required this.rate,
    required this.cgstRate,
    required this.sgstRate,
    required this.igstRate,
  });

  double get amount => qty * rate;

  factory InvoiceItem.fromJson(Map<String, dynamic> json) {
    final type = (json['type'] ?? 'POWDER').toString();
    final taxConfig =
        AppConfig.productTypes[type] ?? AppConfig.productTypes['POWDER']!;
    final cgst = (json['cgstRate'] as num?)?.toDouble() ?? taxConfig.cgst;
    final sgst = (json['sgstRate'] as num?)?.toDouble() ?? taxConfig.sgst;

    return InvoiceItem(
      id: (json['_id'] ?? json['id'] ?? DateTime.now().microsecondsSinceEpoch)
          .toString(),
      type: type,
      name: (json['name'] ?? '').toString(),
      hsn: (json['hsn'] ?? taxConfig.defaultHsn).toString(),
      unit: (json['unit'] ?? 'TON').toString(),
      qty: (json['qty'] as num?)?.toDouble() ?? 0,
      rate: (json['rate'] as num?)?.toDouble() ?? 0,
      cgstRate: cgst,
      sgstRate: sgst,
      igstRate: (json['igstRate'] as num?)?.toDouble() ?? (cgst + sgst),
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'name': name,
        'hsn': hsn,
        'unit': unit,
        'qty': qty,
        'rate': rate,
        'cgstRate': cgstRate,
        'sgstRate': sgstRate,
        'igstRate': igstRate,
      };
}

class InvoiceTotals {
  final double subtotal;
  final double cgst;
  final double sgst;
  final double igst;
  final double grandTotal;

  const InvoiceTotals({
    required this.subtotal,
    required this.cgst,
    required this.sgst,
    this.igst = 0,
    required this.grandTotal,
  });

  factory InvoiceTotals.fromItems(
    List<InvoiceItem> items, {
    bool isInterState = false,
  }) {
    double subtotal = 0;
    double cgst = 0;
    double sgst = 0;
    double igst = 0;

    for (final item in items) {
      final sub = item.qty * item.rate;
      final tax = AppConfig.productTypes[item.type] ??
          AppConfig.productTypes['POWDER']!;
      subtotal += sub;
      if (isInterState) {
        igst += (sub * (tax.cgst + tax.sgst)) / 100.0;
      } else {
        cgst += (sub * tax.cgst) / 100.0;
        sgst += (sub * tax.sgst) / 100.0;
      }
    }

    return InvoiceTotals(
      subtotal: subtotal,
      cgst: cgst,
      sgst: sgst,
      igst: igst,
      grandTotal: subtotal + cgst + sgst + igst,
    );
  }

  factory InvoiceTotals.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const InvoiceTotals(
        subtotal: 0,
        cgst: 0,
        sgst: 0,
        igst: 0,
        grandTotal: 0,
      );
    }
    return InvoiceTotals(
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0,
      cgst: (json['cgst'] as num?)?.toDouble() ?? 0,
      sgst: (json['sgst'] as num?)?.toDouble() ?? 0,
      igst: (json['igst'] as num?)?.toDouble() ?? 0,
      grandTotal: (json['grandTotal'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'subtotal': subtotal,
        'cgst': cgst,
        'sgst': sgst,
        'igst': igst,
        'grandTotal': grandTotal,
      };
}

class InvoiceRecord {
  final String id;
  final String invoiceNo;
  final String date;
  final String? dateTime;
  final String shipTo;
  final String buyerGstin;
  final String buyerAddress;
  final String buyerPincode;
  final String buyerPlace;
  final int buyerStateCode;
  final String customerPhone;
  final String vehicleNo;
  final int distanceKm;
  final List<InvoiceItem> items;
  final InvoiceTotals totals;
  final String? ewbNo;
  final String? ewbDate;
  final String? ewbValidUpto;
  final String ewbStatus;
  final String? qrCodeData;
  final String? ewbError;
  final int timestamp;

  const InvoiceRecord({
    required this.id,
    required this.invoiceNo,
    required this.date,
    this.dateTime,
    required this.shipTo,
    this.buyerGstin = '',
    this.buyerAddress = '',
    this.buyerPincode = '',
    this.buyerPlace = '',
    this.buyerStateCode = 33,
    this.customerPhone = '',
    this.vehicleNo = '',
    this.distanceKm = 20,
    required this.items,
    required this.totals,
    this.ewbNo,
    this.ewbDate,
    this.ewbValidUpto,
    this.ewbStatus = 'NOT_GENERATED',
    this.qrCodeData,
    this.ewbError,
    required this.timestamp,
  });

  bool get hasEway => ewbNo != null && ewbNo!.trim().isNotEmpty;

  factory InvoiceRecord.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? [];
    return InvoiceRecord(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      invoiceNo: (json['invoiceNo'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
      dateTime: json['dateTime']?.toString(),
      shipTo: (json['shipTo'] ?? '').toString(),
      buyerGstin: (json['buyerGstin'] ?? '').toString(),
      buyerAddress: (json['buyerAddress'] ?? '').toString(),
      buyerPincode: (json['buyerPincode'] ?? '').toString(),
      buyerPlace: (json['buyerPlace'] ?? '').toString(),
      buyerStateCode: (json['buyerStateCode'] as num?)?.toInt() ?? 33,
      customerPhone: (json['customerPhone'] ?? '').toString(),
      vehicleNo: (json['vehicleNo'] ?? '').toString(),
      distanceKm: (json['distanceKm'] as num?)?.toInt() ?? 20,
      items: rawItems
          .map((e) => InvoiceItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      totals: InvoiceTotals.fromJson(
        json['totals'] is Map
            ? Map<String, dynamic>.from(json['totals'] as Map)
            : null,
      ),
      ewbNo: json['ewbNo']?.toString(),
      ewbDate: json['ewbDate']?.toString(),
      ewbValidUpto: json['ewbValidUpto']?.toString(),
      ewbStatus: (json['ewbStatus'] ?? 'NOT_GENERATED').toString(),
      qrCodeData: json['qrCodeData']?.toString(),
      ewbError: json['ewbError']?.toString(),
      timestamp: (json['timestamp'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toCreatePayload({required bool generateEway}) => {
        'invoiceNo': invoiceNo,
        'date': date,
        'dateTime': dateTime,
        'shipTo': shipTo,
        'buyerGstin': buyerGstin,
        'buyerAddress': buyerAddress,
        'buyerPincode': buyerPincode,
        'buyerPlace': buyerPlace,
        'buyerStateCode': buyerStateCode,
        'customerPhone': customerPhone,
        'vehicleNo': vehicleNo,
        'distanceKm': distanceKm,
        'items': items.map((e) => e.toJson()).toList(),
        'totals': totals.toJson(),
        'generateEway': generateEway,
        'timestamp': timestamp,
      };

  Map<String, dynamic> toCacheJson() => {
        '_id': id,
        'invoiceNo': invoiceNo,
        'date': date,
        'dateTime': dateTime,
        'shipTo': shipTo,
        'buyerGstin': buyerGstin,
        'buyerAddress': buyerAddress,
        'buyerPincode': buyerPincode,
        'buyerPlace': buyerPlace,
        'buyerStateCode': buyerStateCode,
        'customerPhone': customerPhone,
        'vehicleNo': vehicleNo,
        'distanceKm': distanceKm,
        'items': items.map((e) => e.toJson()).toList(),
        'totals': totals.toJson(),
        'ewbNo': ewbNo,
        'ewbDate': ewbDate,
        'ewbValidUpto': ewbValidUpto,
        'ewbStatus': ewbStatus,
        'qrCodeData': qrCodeData,
        'ewbError': ewbError,
        'timestamp': timestamp,
      };
}
