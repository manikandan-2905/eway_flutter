import 'dart:ui';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../services/invoice_api_service.dart';
import '../services/secure_storage_service.dart';
import 'glass_widgets.dart';

class AdminPanelSheet extends StatefulWidget {
  final String serverUrl;
  final String adminPin;
  final ValueChanged<String> onServerUrlUpdated;

  const AdminPanelSheet({
    super.key,
    required this.serverUrl,
    required this.adminPin,
    required this.onServerUrlUpdated,
  });

  @override
  State<AdminPanelSheet> createState() => _AdminPanelSheetState();
}

class _AdminPanelSheetState extends State<AdminPanelSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late String _serverUrl;

  late Map<String, ProductTypeConfig> _types;
  late Map<String, List<ProductVariety>> _varieties;
  late CompanyInfo _company;

  List<Map<String, dynamic>> _history = [];
  bool _loadingHistory = false;
  bool _saving = false;

  // Company Controllers
  late final TextEditingController _compNameCtrl;
  late final TextEditingController _compPhoneCtrl;
  late final TextEditingController _compAddrCtrl;
  late final TextEditingController _compGstinCtrl;
  late final TextEditingController _compPlaceCtrl;
  late final TextEditingController _compPinCtrl;
  late final TextEditingController _compStateCtrl;
  late final TextEditingController _serverUrlCtrl;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _serverUrl = widget.serverUrl;

    _types = Map<String, ProductTypeConfig>.from(AppConfig.productTypes);
    _varieties = {
      for (final e in AppConfig.productVarieties.entries)
        e.key: List<ProductVariety>.from(e.value),
    };
    _company = AppConfig.companyInfo;

    _compNameCtrl = TextEditingController(text: _company.name);
    _compPhoneCtrl = TextEditingController(text: _company.phone);
    _compAddrCtrl = TextEditingController(text: _company.address);
    _compGstinCtrl = TextEditingController(text: _company.gstin);
    _compPlaceCtrl = TextEditingController(text: _company.dispatchPlace);
    _compPinCtrl = TextEditingController(text: _company.pincode);
    _compStateCtrl = TextEditingController(text: _company.stateCode.toString());
    _serverUrlCtrl = TextEditingController(text: _serverUrl);

    _loadHistory();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _compNameCtrl.dispose();
    _compPhoneCtrl.dispose();
    _compAddrCtrl.dispose();
    _compGstinCtrl.dispose();
    _compPlaceCtrl.dispose();
    _compPinCtrl.dispose();
    _compStateCtrl.dispose();
    _serverUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() => _loadingHistory = true);
    try {
      final list = await InvoiceApiService.fetchAdminHistory(_serverUrl);
      if (mounted) setState(() => _history = list);
    } catch (_) {
      // ignore if offline
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  void _showMsg(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
          backgroundColor:
              isError ? const Color(0xFFDC2626) : const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
  }

  Future<bool> _confirmChange(String title, String message) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF4F46E5)),
            child: const Text('Confirm & Save'),
          ),
        ],
      ),
    );
    return res == true;
  }

  Future<void> _commitUpdate({
    required String confirmTitle,
    required String confirmMessage,
    required Map<String, ProductTypeConfig> nextTypes,
    required Map<String, List<ProductVariety>> nextVarieties,
    required CompanyInfo nextCompany,
    required String action,
    required String summary,
    Map<String, dynamic>? details,
  }) async {
    final ok = await _confirmChange(confirmTitle, confirmMessage);
    if (!ok) return;

    setState(() => _saving = true);
    try {
      await InvoiceApiService.saveAdminConfig(
        _serverUrl,
        pin: widget.adminPin,
        productTypes: nextTypes,
        productVarieties: nextVarieties,
        companyInfo: nextCompany,
        action: action,
        summary: summary,
        details: details,
      );
      if (!mounted) return;
      setState(() {
        _types = nextTypes;
        _varieties = nextVarieties;
        _company = nextCompany;
      });
      await _loadHistory();
      _showMsg('Updated & recorded in history.');
    } catch (e) {
      _showMsg('Update failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openCategoryEditor({ProductTypeConfig? existing}) async {
    final isEdit = existing != null;
    final keyCtrl = TextEditingController(text: existing?.key ?? '');
    final labelCtrl = TextEditingController(text: existing?.label ?? '');
    final cgstCtrl =
        TextEditingController(text: existing != null ? '${existing.cgst}' : '2.5');
    final sgstCtrl =
        TextEditingController(text: existing != null ? '${existing.sgst}' : '2.5');
    final hsnCtrl = TextEditingController(text: existing?.defaultHsn ?? '');

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isEdit ? 'Edit Category (${existing.key})' : 'Add New Category',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isEdit) ...[
                TextField(
                  controller: keyCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Category Code (e.g. LIME)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Category Name',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: cgstCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'CGST %',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: sgstCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'SGST %',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: hsnCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Default HSN Code',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Next'),
          ),
        ],
      ),
    );

    final key = (existing?.key ?? keyCtrl.text.trim().toUpperCase())
        .replaceAll(RegExp(r'[^A-Z0-9_]'), '');
    final label = labelCtrl.text.trim();
    final cgst = double.tryParse(cgstCtrl.text.trim());
    final sgst = double.tryParse(sgstCtrl.text.trim());
    final hsn = hsnCtrl.text.trim();

    keyCtrl.dispose();
    labelCtrl.dispose();
    cgstCtrl.dispose();
    sgstCtrl.dispose();
    hsnCtrl.dispose();

    if (submitted != true) return;
    if (key.isEmpty || label.isEmpty || cgst == null || sgst == null || hsn.isEmpty) {
      _showMsg('Please fill all category fields with valid values.', isError: true);
      return;
    }

    final nextTypes = Map<String, ProductTypeConfig>.from(_types);
    nextTypes[key] = ProductTypeConfig(
      key: key,
      label: label,
      cgst: cgst,
      sgst: sgst,
      defaultHsn: hsn,
      tariffCode: existing?.tariffCode ?? 'EB-$key-$hsn',
    );

    final nextVarieties = {
      for (final e in _varieties.entries)
        e.key: List<ProductVariety>.from(e.value),
    };
    nextVarieties.putIfAbsent(key, () => []);

    final totalGst = (cgst + sgst).toStringAsFixed(1);
    await _commitUpdate(
      confirmTitle: isEdit ? 'Confirm Category Update' : 'Confirm New Category',
      confirmMessage: isEdit
          ? 'Update "$label" ($key) to $totalGst% GST (CGST $cgst% + SGST $sgst%), HSN $hsn?'
          : 'Add new category "$label" ($key) with $totalGst% GST and HSN $hsn?',
      nextTypes: nextTypes,
      nextVarieties: nextVarieties,
      nextCompany: _company,
      action: isEdit ? 'UPDATE_CATEGORY' : 'ADD_CATEGORY',
      summary: isEdit
          ? 'Updated $label ($key): GST $totalGst%, HSN $hsn'
          : 'Added category $label ($key): GST $totalGst%, HSN $hsn',
      details: {
        'category': key,
        'before': existing?.toJson(),
        'after': nextTypes[key]?.toJson(),
      },
    );
  }

  Future<void> _deleteCategory(ProductTypeConfig cat) async {
    if (_types.length <= 1) {
      _showMsg('At least one category must remain.', isError: true);
      return;
    }
    final nextTypes = Map<String, ProductTypeConfig>.from(_types)..remove(cat.key);
    final nextVarieties = {
      for (final e in _varieties.entries)
        if (e.key != cat.key) e.key: List<ProductVariety>.from(e.value),
    };

    await _commitUpdate(
      confirmTitle: 'Delete Category?',
      confirmMessage:
          'Delete category "${cat.label}" (${cat.key}) and its products from new bills?',
      nextTypes: nextTypes,
      nextVarieties: nextVarieties,
      nextCompany: _company,
      action: 'DELETE_CATEGORY',
      summary: 'Deleted category ${cat.label} (${cat.key})',
      details: {'deleted': cat.toJson()},
    );
  }

  Future<void> _openProductEditor(
    String categoryKey, {
    ProductVariety? existing,
    int? index,
  }) async {
    final isEdit = existing != null && index != null;
    final cat = _types[categoryKey];
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final hsnCtrl =
        TextEditingController(text: existing?.hsn ?? cat?.defaultHsn ?? '');
    final unitCtrl = TextEditingController(text: existing?.unit ?? 'TON');
    final rateCtrl = TextEditingController(text: existing?.defaultRate ?? '');

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isEdit ? 'Edit Product' : 'Add Product to ${cat?.label ?? categoryKey}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Product Name',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: hsnCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'HSN',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: unitCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Unit (TON/NOS)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: rateCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Default Rate (₹)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Next'),
          ),
        ],
      ),
    );

    final name = nameCtrl.text.trim();
    final hsn = hsnCtrl.text.trim();
    final unit = unitCtrl.text.trim().toUpperCase();
    final rate = rateCtrl.text.trim();

    nameCtrl.dispose();
    hsnCtrl.dispose();
    unitCtrl.dispose();
    rateCtrl.dispose();

    if (submitted != true) return;
    if (name.isEmpty || hsn.isEmpty || unit.isEmpty) {
      _showMsg('Product name, HSN, and unit are required.', isError: true);
      return;
    }

    final nextVarieties = {
      for (final e in _varieties.entries)
        e.key: List<ProductVariety>.from(e.value),
    };
    final list = nextVarieties.putIfAbsent(categoryKey, () => []);
    final newItem = ProductVariety(
      name: name,
      hsn: hsn,
      defaultRate: rate,
      unit: unit,
    );

    if (isEdit) {
      list[index] = newItem;
    } else {
      list.add(newItem);
    }

    await _commitUpdate(
      confirmTitle: isEdit ? 'Confirm Product Update' : 'Confirm New Product',
      confirmMessage: isEdit
          ? 'Update "$name" (HSN $hsn, Unit $unit, Rate ₹$rate)?'
          : 'Add "$name" (HSN $hsn, Unit $unit) to ${cat?.label ?? categoryKey}?',
      nextTypes: _types,
      nextVarieties: nextVarieties,
      nextCompany: _company,
      action: isEdit ? 'UPDATE_PRODUCT' : 'ADD_PRODUCT',
      summary: isEdit
          ? 'Updated $name in $categoryKey (HSN $hsn, $unit)'
          : 'Added $name to $categoryKey (HSN $hsn, $unit)',
      details: {
        'category': categoryKey,
        'before': existing?.toJson(),
        'after': newItem.toJson(),
      },
    );
  }

  Future<void> _deleteProduct(String categoryKey, int index) async {
    final list = _varieties[categoryKey] ?? [];
    if (index < 0 || index >= list.length) return;
    final item = list[index];

    final nextVarieties = {
      for (final e in _varieties.entries)
        e.key: List<ProductVariety>.from(e.value),
    };
    nextVarieties[categoryKey]?.removeAt(index);

    await _commitUpdate(
      confirmTitle: 'Delete Product?',
      confirmMessage: 'Remove "${item.name}" from $categoryKey?',
      nextTypes: _types,
      nextVarieties: nextVarieties,
      nextCompany: _company,
      action: 'DELETE_PRODUCT',
      summary: 'Deleted ${item.name} from $categoryKey',
      details: {'category': categoryKey, 'deleted': item.toJson()},
    );
  }

  Future<void> _saveCompanyInfo() async {
    final nextCompany = CompanyInfo(
      name: _compNameCtrl.text.trim(),
      subTitle: _company.subTitle,
      gstin: _compGstinCtrl.text.trim().toUpperCase(),
      phone: _compPhoneCtrl.text.trim(),
      address: _compAddrCtrl.text.trim(),
      dispatchPlace: _compPlaceCtrl.text.trim(),
      pincode: _compPinCtrl.text.trim(),
      stateCode: int.tryParse(_compStateCtrl.text.trim()) ?? _company.stateCode,
    );

    await _commitUpdate(
      confirmTitle: 'Confirm Company Update',
      confirmMessage:
          'Save updated company details (${nextCompany.name}, Ph: ${nextCompany.phone})?',
      nextTypes: _types,
      nextVarieties: _varieties,
      nextCompany: nextCompany,
      action: 'UPDATE_COMPANY',
      summary: 'Updated company details (${nextCompany.phone})',
      details: {'before': _company.toJson(), 'after': nextCompany.toJson()},
    );
  }

  Future<void> _saveServerUrl() async {
    final candidate = _serverUrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    if (!SecureStorageService.isAllowedServerUrl(candidate)) {
      _showMsg('Use HTTPS for remote URLs (HTTP only for LAN/local).',
          isError: true);
      return;
    }
    final ok = await _confirmChange(
      'Update Server URL?',
      'Switch backend connection to $candidate?',
    );
    if (!ok) return;
    await SecureStorageService.saveServerUrl(candidate);
    setState(() => _serverUrl = candidate);
    widget.onServerUrlUpdated(candidate);
    _showMsg('Server URL updated.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: IosGlassBackdrop(
        child: Column(
          children: [
            ClipRRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    MediaQuery.of(context).padding.top + 10,
                    12,
                    0,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.85),
                    border: Border(
                      bottom: BorderSide(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.admin_panel_settings,
                              color: Color(0xFF38BDF8)),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Admin Panel',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (_saving)
                            const Padding(
                              padding: EdgeInsets.only(right: 10),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            icon: const CircleAvatar(
                              radius: 16,
                              backgroundColor: Color(0xFFFF3B30),
                              child: Icon(Icons.close,
                                  color: Colors.white, size: 17),
                            ),
                          ),
                        ],
                      ),
                      TabBar(
                        controller: _tabController,
                        labelColor: const Color(0xFF38BDF8),
                        unselectedLabelColor: Colors.white70,
                        indicatorColor: const Color(0xFF38BDF8),
                        tabs: const [
                          Tab(text: 'Catalog & GST'),
                          Tab(text: 'Company'),
                          Tab(text: 'History'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildCatalogTab(),
                  _buildCompanyTab(),
                  _buildHistoryTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCatalogTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SizedBox(
          height: 46,
          child: FilledButton.icon(
            onPressed: _saving ? null : () => _openCategoryEditor(),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.add),
            label: const Text(
              'Add New Category',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ..._types.values.map((cat) {
          final products = _varieties[cat.key] ?? [];
          final totalGst = (cat.cgst + cat.sgst).toStringAsFixed(1);

          return GlassContainer(
            margin: const EdgeInsets.only(bottom: 12),
            borderRadius: 20,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${cat.label} (${cat.key})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            'GST: $totalGst% (CGST ${cat.cgst}% + SGST ${cat.sgst}%) • HSN ${cat.defaultHsn}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF4F46E5),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed:
                          _saving ? null : () => _openCategoryEditor(existing: cat),
                      icon: const Icon(Icons.edit_outlined,
                          color: Color(0xFF0284C7)),
                    ),
                    IconButton(
                      onPressed: _saving ? null : () => _deleteCategory(cat),
                      icon: const Icon(Icons.delete_outline,
                          color: Color(0xFFEF4444)),
                    ),
                  ],
                ),
                const Divider(),
                ...List.generate(products.length, (i) {
                  final p = products[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13)),
                              Text(
                                'HSN ${p.hsn} • ${p.unit} • Rate ₹${p.defaultRate.isEmpty ? "0" : p.defaultRate}',
                                style: const TextStyle(
                                    fontSize: 11, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: _saving
                              ? null
                              : () => _openProductEditor(cat.key,
                                  existing: p, index: i),
                          icon: const Icon(Icons.edit, size: 18),
                        ),
                        IconButton(
                          onPressed:
                              _saving ? null : () => _deleteProduct(cat.key, i),
                          icon: const Icon(Icons.close,
                              size: 18, color: Color(0xFFEF4444)),
                        ),
                      ],
                    ),
                  );
                }),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed:
                        _saving ? null : () => _openProductEditor(cat.key),
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('Add Product'),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCompanyTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        GlassContainer(
          borderRadius: 20,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Company & Invoice Header Details',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 12),
              _field(_compNameCtrl, 'Company Name'),
              const SizedBox(height: 10),
              _field(_compPhoneCtrl, 'Contact Phone(s)'),
              const SizedBox(height: 10),
              _field(_compAddrCtrl, 'Address'),
              const SizedBox(height: 10),
              _field(_compGstinCtrl, 'GSTIN'),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _field(_compPlaceCtrl, 'Dispatch Place')),
                  const SizedBox(width: 8),
                  Expanded(child: _field(_compPinCtrl, 'Pincode')),
                  const SizedBox(width: 8),
                  Expanded(child: _field(_compStateCtrl, 'State Code')),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _saving ? null : _saveCompanyInfo,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.save),
                label: const Text('Save Company Details'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassContainer(
          borderRadius: 20,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Backend Server URL',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 10),
              _field(_serverUrlCtrl, 'Server URL (HTTPS)'),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _saveServerUrl,
                icon: const Icon(Icons.dns_outlined),
                label: const Text('Update Server URL'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    if (_loadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_history.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadHistory,
        child: ListView(
          children: const [
            SizedBox(height: 120),
            Center(
              child: Text(
                'No admin changes recorded yet.',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadHistory,
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: _history.length,
        itemBuilder: (_, i) {
          final item = _history[i];
          final action = (item['action'] ?? 'UPDATE').toString();
          final summary = (item['summary'] ?? '').toString();
          final dateTime = (item['dateTime'] ?? '').toString();

          return GlassContainer(
            margin: const EdgeInsets.only(bottom: 10),
            borderRadius: 16,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0E7FF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        action,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF3730A3),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      dateTime,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  summary,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _field(TextEditingController ctrl, String label) {
    return TextField(
      controller: ctrl,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.78),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
