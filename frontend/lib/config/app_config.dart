import 'package:flutter_dotenv/flutter_dotenv.dart';

class CompanyInfo {
  final String name;
  final String subTitle;
  final String gstin;
  final String phone;
  final String address;
  final String pincode;
  final int stateCode;

  const CompanyInfo({
    required this.name,
    required this.subTitle,
    required this.gstin,
    required this.phone,
    required this.address,
    required this.pincode,
    required this.stateCode,
  });
}

class ProductTypeConfig {
  final String key;
  final String label;
  final double cgst;
  final double sgst;
  final String defaultHsn;
  final String tariffCode;

  const ProductTypeConfig({
    required this.key,
    required this.label,
    required this.cgst,
    required this.sgst,
    required this.defaultHsn,
    required this.tariffCode,
  });
}

class ProductVariety {
  final String name;
  final String hsn;
  final String defaultRate;
  final String unit;

  const ProductVariety({
    required this.name,
    required this.hsn,
    required this.defaultRate,
    required this.unit,
  });
}

class AppConfig {
  AppConfig._();

  static String _env(String key, {String dartDefine = ''}) {
    if (dartDefine.trim().isNotEmpty) return dartDefine.trim();
    return (dotenv.env[key] ?? '').trim();
  }

  static String get defaultServerUrl {
    const defineUrl = String.fromEnvironment('DEFAULT_SERVER_URL');
    return _env('DEFAULT_SERVER_URL', dartDefine: defineUrl)
        .replaceAll(RegExp(r'/+$'), '');
  }

  static String get apiPrefix {
    const definePrefix = String.fromEnvironment('API_PREFIX');
    final raw = _env('API_PREFIX', dartDefine: definePrefix);
    final cleaned = (raw.isEmpty ? '/api' : raw).replaceAll(RegExp(r'/+$'), '');
    return cleaned.startsWith('/') ? cleaned : '/$cleaned';
  }

  static CompanyInfo get companyInfo => CompanyInfo(
        name: _env('COMPANY_NAME',
            dartDefine: const String.fromEnvironment('COMPANY_NAME')),
        subTitle: _env('COMPANY_SUBTITLE',
            dartDefine: const String.fromEnvironment('COMPANY_SUBTITLE')),
        gstin: _env('COMPANY_GSTIN',
            dartDefine: const String.fromEnvironment('COMPANY_GSTIN')),
        phone: _env('COMPANY_PHONE',
            dartDefine: const String.fromEnvironment('COMPANY_PHONE')),
        address: _env('COMPANY_ADDRESS',
            dartDefine: const String.fromEnvironment('COMPANY_ADDRESS')),
        pincode: _env('COMPANY_PINCODE',
            dartDefine: const String.fromEnvironment('COMPANY_PINCODE')),
        stateCode: int.tryParse(_env('COMPANY_STATE_CODE')) ?? 33,
      );

  static const Map<String, ProductTypeConfig> productTypes = {
    'POWDER': ProductTypeConfig(
      key: 'POWDER',
      label: 'Dolomite Powder',
      cgst: 2.5,
      sgst: 2.5,
      defaultHsn: '2507',
      tariffCode: 'EB-MN-2507',
    ),
    'BRICKS': ProductTypeConfig(
      key: 'BRICKS',
      label: 'Bricks',
      cgst: 9.0,
      sgst: 9.0,
      defaultHsn: '6815',
      tariffCode: 'EB-BR-6815',
    ),
  };

  static const Map<String, List<ProductVariety>> productVarieties = {
    'POWDER': [
      ProductVariety(
        name: 'Dolomite 80 Mesh',
        hsn: '2507',
        defaultRate: '1850',
        unit: 'TON',
      ),
      ProductVariety(
        name: 'Dolomite 100 Mesh',
        hsn: '2507',
        defaultRate: '2100',
        unit: 'TON',
      ),
      ProductVariety(
        name: 'Dolomite 120 Mesh',
        hsn: '2507',
        defaultRate: '2400',
        unit: 'TON',
      ),
    ],
    'BRICKS': [
      ProductVariety(
        name: '1 Feet Brick',
        hsn: '6815',
        defaultRate: '10',
        unit: 'NOS',
      ),
      ProductVariety(
        name: '4/5 Feet Brick',
        hsn: '6815',
        defaultRate: '15',
        unit: 'NOS',
      ),
    ],
  };

  /// Converts DD/MM/YYYY to MM/DD/YYYY to match official NIC Government QR specifications.
  static String formatNicQrDateTime(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})(.*)$').firstMatch(dateStr);
    if (match != null) {
      return '${match.group(2)}/${match.group(1)}/${match.group(3)}${match.group(4) ?? ''}';
    }
    return dateStr;
  }
}
