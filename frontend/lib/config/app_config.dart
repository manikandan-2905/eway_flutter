import 'package:flutter_dotenv/flutter_dotenv.dart';

class CompanyInfo {
  final String name;
  final String subTitle;
  final String gstin;
  final String phone;
  final String address;
  final String dispatchPlace;
  final String pincode;
  final int stateCode;

  const CompanyInfo({
    required this.name,
    required this.subTitle,
    required this.gstin,
    required this.phone,
    required this.address,
    required this.dispatchPlace,
    required this.pincode,
    required this.stateCode,
  });

  factory CompanyInfo.fromJson(Map<String, dynamic> json, {CompanyInfo? fallback}) {
    String pick(String key, String fb) {
      final v = (json[key] ?? '').toString().trim();
      return v.isNotEmpty ? v : fb;
    }

    return CompanyInfo(
      name: pick('name', fallback?.name ?? ''),
      subTitle: pick('subTitle', fallback?.subTitle ?? ''),
      gstin: pick('gstin', fallback?.gstin ?? ''),
      phone: pick('phone', fallback?.phone ?? ''),
      address: pick('address', fallback?.address ?? ''),
      dispatchPlace: pick('dispatchPlace', fallback?.dispatchPlace ?? ''),
      pincode: pick('pincode', fallback?.pincode ?? '627201'),
      stateCode: (json['stateCode'] as num?)?.toInt() ??
          int.tryParse((json['stateCode'] ?? '').toString()) ??
          (fallback?.stateCode ?? 33),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'subTitle': subTitle,
        'gstin': gstin,
        'phone': phone,
        'address': address,
        'dispatchPlace': dispatchPlace,
        'pincode': pincode,
        'stateCode': stateCode,
      };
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

  Map<String, dynamic> toJson() => {
        'label': label,
        'cgst': cgst,
        'sgst': sgst,
        'defaultHsn': defaultHsn,
        'tariffCode': tariffCode,
      };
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

  Map<String, dynamic> toJson() => {
        'name': name,
        'hsn': hsn,
        'defaultRate': defaultRate,
        'unit': unit,
      };
}

class AppConfig {
  AppConfig._();

  static CompanyInfo? _remoteCompanyInfo;

  static String _env(String key, {String dartDefine = ''}) {
    if (dartDefine.trim().isNotEmpty) return dartDefine.trim();
    return (dotenv.env[key] ?? '').trim();
  }

  static bool get isProduction {
    const defineEnv = String.fromEnvironment('APP_ENV');
    return _env('APP_ENV', dartDefine: defineEnv).toLowerCase() != 'development';
  }

  static String get devServerUrl {
    const defineDev = String.fromEnvironment('DEV_SERVER_URL');
    return _env('DEV_SERVER_URL', dartDefine: defineDev)
        .replaceAll(RegExp(r'/+$'), '');
  }

  static String get prodServerUrl {
    const defineProd = String.fromEnvironment('PROD_SERVER_URL');
    return _env('PROD_SERVER_URL', dartDefine: defineProd)
        .replaceAll(RegExp(r'/+$'), '');
  }

  static String get defaultServerUrl {
    const defineUrl = String.fromEnvironment('DEFAULT_SERVER_URL');
    final override = _env('DEFAULT_SERVER_URL', dartDefine: defineUrl)
        .replaceAll(RegExp(r'/+$'), '');
    if (override.isNotEmpty) return override;
    return isProduction ? prodServerUrl : devServerUrl;
  }

  static String get apiPrefix {
    const definePrefix = String.fromEnvironment('API_PREFIX');
    final raw = _env('API_PREFIX', dartDefine: definePrefix);
    final cleaned = (raw.isEmpty ? '/api' : raw).replaceAll(RegExp(r'/+$'), '');
    return cleaned.startsWith('/') ? cleaned : '/$cleaned';
  }

  static String get appApiKey {
    const defineKey = String.fromEnvironment('APP_API_KEY');
    return _env('APP_API_KEY', dartDefine: defineKey);
  }

  static CompanyInfo get _envCompanyInfo => CompanyInfo(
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
        dispatchPlace: _env('COMPANY_PLACE',
            dartDefine: const String.fromEnvironment('COMPANY_PLACE')),
        pincode: _env('COMPANY_PINCODE',
            dartDefine: const String.fromEnvironment('COMPANY_PINCODE')),
        stateCode: int.tryParse(_env('COMPANY_STATE_CODE')) ?? 33,
      );

  static CompanyInfo get companyInfo => _remoteCompanyInfo ?? _envCompanyInfo;

  static Map<String, ProductTypeConfig> productTypes = {
    'POWDER': const ProductTypeConfig(
      key: 'POWDER',
      label: 'Dolomite Powder',
      cgst: 2.5,
      sgst: 2.5,
      defaultHsn: '2507',
      tariffCode: 'EB-MN-2507',
    ),
    'BRICKS': const ProductTypeConfig(
      key: 'BRICKS',
      label: 'Bricks',
      cgst: 9.0,
      sgst: 9.0,
      defaultHsn: '6815',
      tariffCode: 'EB-BR-6815',
    ),
  };

  static Map<String, List<ProductVariety>> productVarieties = {
    'POWDER': const [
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
    'BRICKS': const [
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

  static Map<String, dynamic> exportCatalogPayload() => {
        'productTypes': {
          for (final e in productTypes.entries) e.key: e.value.toJson(),
        },
        'productVarieties': {
          for (final e in productVarieties.entries)
            e.key: e.value.map((v) => v.toJson()).toList(),
        },
        'companyInfo': companyInfo.toJson(),
      };

  static void updateCatalogFromBackend(Map<String, dynamic> data) {
    final rawTypes = data['productTypes'];
    final rawVarieties = data['productVarieties'];
    final rawCompany = data['companyInfo'];

    if (rawTypes is Map) {
      final parsedTypes = <String, ProductTypeConfig>{};
      rawTypes.forEach((key, val) {
        if (val is Map) {
          parsedTypes[key.toString()] = ProductTypeConfig(
            key: key.toString(),
            label: (val['label'] ?? key).toString(),
            cgst: (val['cgst'] as num?)?.toDouble() ?? 2.5,
            sgst: (val['sgst'] as num?)?.toDouble() ?? 2.5,
            defaultHsn: (val['defaultHsn'] ?? '2507').toString(),
            tariffCode: (val['tariffCode'] ?? '').toString(),
          );
        }
      });
      if (parsedTypes.isNotEmpty) productTypes = parsedTypes;
    }

    if (rawVarieties is Map) {
      final parsedVarieties = <String, List<ProductVariety>>{};
      rawVarieties.forEach((key, val) {
        if (val is List) {
          parsedVarieties[key.toString()] = val
              .whereType<Map>()
              .map(
                (v) => ProductVariety(
                  name: (v['name'] ?? '').toString(),
                  hsn: (v['hsn'] ?? '2507').toString(),
                  defaultRate: (v['defaultRate'] ?? '').toString(),
                  unit: (v['unit'] ?? 'TON').toString(),
                ),
              )
              .toList();
        }
      });
      if (parsedVarieties.isNotEmpty) productVarieties = parsedVarieties;
    }

    if (rawCompany is Map) {
      _remoteCompanyInfo = CompanyInfo.fromJson(
        Map<String, dynamic>.from(rawCompany),
        fallback: _envCompanyInfo,
      );
    }
  }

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
