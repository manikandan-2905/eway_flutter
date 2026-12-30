import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../config/app_config.dart';
import '../models/invoice_models.dart';
import '../services/invoice_api_service.dart';
import '../services/pdf_share_service.dart';
import '../services/secure_storage_service.dart';
import '../widgets/admin_panel_sheet.dart';
import '../widgets/bill_preview_sheet.dart';
import '../widgets/glass_widgets.dart';

class EwayHomeScreen extends StatefulWidget {
  final BillType appBillType;

  const EwayHomeScreen({super.key, this.appBillType = BillType.eway});

  @override
  State<EwayHomeScreen> createState() => _EwayHomeScreenState();
}

class _EwayHomeScreenState extends State<EwayHomeScreen> {
  int _tabIndex = 0; // 0 = New Bill, 1 = Bill Ledger
  late final BillType _billType;

  List<InvoiceRecord> _invoices = [];
  String _serverUrl = '';
  bool _serverOnline = false;
  bool _checkingServer = true;
  Timer? _pingTimer;

  bool _saving = false;
  String? _actionLoadingId;

  // Form Controllers
  final _invoiceNoCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _shipToCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();
  final _distanceCtrl = TextEditingController(text: '20');
  final _vehicleCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();

  // FocusNodes & GlobalKeys for automatic cursor movement on missing/invalid fields
  final _invoiceNoFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _shipToFocus = FocusNode();
  final _gstinFocus = FocusNode();
  final _pincodeFocus = FocusNode();
  final _distanceFocus = FocusNode();
  final _vehicleFocus = FocusNode();
  final _qtyFocus = FocusNode();
  final _rateFocus = FocusNode();

  final _invoiceNoKey = GlobalKey();
  final _phoneKey = GlobalKey();
  final _shipToKey = GlobalKey();
  final _gstinKey = GlobalKey();
  final _pincodeKey = GlobalKey();
  final _distanceKey = GlobalKey();
  final _vehicleKey = GlobalKey();
  final _qtyKey = GlobalKey();
  final _rateKey = GlobalKey();

  final Map<String, String?> _fieldErrors = {};

  // Line items state
  final List<InvoiceItem> _items = [];
  String _selectedType = 'POWDER';
  late String _selectedVarietyName;
  String _selectedHsn = '2507';
  String _selectedUnit = 'TON';

  // Ledger filters
  String _searchQuery = '';
  String _filterType = '';
  String _filterDate = '';
  final _filterDateCtrl = TextEditingController();

  final NumberFormat _currency = NumberFormat('#,##0.00', 'en_IN');

  @override
  void initState() {
    super.initState();
    _billType = widget.appBillType;
    _dateCtrl.text = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final firstVariety = AppConfig.productVarieties['POWDER']!.first;
    _selectedVarietyName = firstVariety.name;
    _selectedHsn = firstVariety.hsn;
    _selectedUnit = firstVariety.unit;
    _invoiceNoCtrl.text = BillNumberHelper.nextBillNumber(_invoices, _billType);

    _bootstrap();
    _pingTimer = Timer.periodic(
      const Duration(seconds: 35),
      (_) => _syncWithServer(),
    );
  }

  @override
  void dispose() {
    _pingTimer?.cancel();
    _invoiceNoCtrl.dispose();
    _dateCtrl.dispose();
    _phoneCtrl.dispose();
    _shipToCtrl.dispose();
    _gstinCtrl.dispose();
    _pincodeCtrl.dispose();
    _distanceCtrl.dispose();
    _vehicleCtrl.dispose();
    _qtyCtrl.dispose();
    _rateCtrl.dispose();
    _filterDateCtrl.dispose();

    _invoiceNoFocus.dispose();
    _phoneFocus.dispose();
    _shipToFocus.dispose();
    _gstinFocus.dispose();
    _pincodeFocus.dispose();
    _distanceFocus.dispose();
    _vehicleFocus.dispose();
    _qtyFocus.dispose();
    _rateFocus.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final savedUrl = await SecureStorageService.getServerUrl();
    final cached = await SecureStorageService.getCachedInvoices();
    final cachedCatalog = await SecureStorageService.getCachedCatalog();
    if (cachedCatalog != null) {
      AppConfig.updateCatalogFromBackend(cachedCatalog);
    }
    if (!mounted) return;
    setState(() {
      _serverUrl = savedUrl;
      _ensureValidCatalogSelection();
      if (cached.isNotEmpty) {
        _invoices = cached;
        _invoiceNoCtrl.text = BillNumberHelper.nextBillNumber(_invoices, _billType);
      }
    });
    await _syncWithServer();
  }

  void _ensureValidCatalogSelection() {
    if (AppConfig.productTypes.isEmpty) return;
    if (!AppConfig.productTypes.containsKey(_selectedType)) {
      _selectedType = AppConfig.productTypes.keys.first;
    }
    final list = AppConfig.productVarieties[_selectedType] ?? const <ProductVariety>[];
    if (list.isNotEmpty) {
      final match = list.where((v) => v.name == _selectedVarietyName);
      final chosen = match.isNotEmpty ? match.first : list.first;
      _selectedVarietyName = chosen.name;
      _selectedHsn = chosen.hsn;
      _selectedUnit = chosen.unit;
    } else {
      final cat = AppConfig.productTypes[_selectedType];
      _selectedVarietyName = '';
      _selectedHsn = cat?.defaultHsn ?? '2507';
      _selectedUnit = 'TON';
    }
  }

  Future<void> _syncWithServer() async {
    if (_serverUrl.isEmpty) return;
    if (mounted) setState(() => _checkingServer = true);

    // 1. Upload any pending offline-created bills first so none are lost
    final offlineBills =
        _invoices.where((e) => e.id.startsWith('offline_')).toList();
    final remainingOffline = <InvoiceRecord>[];

    for (final bill in offlineBills) {
      try {
        await InvoiceApiService.createInvoice(
          _serverUrl,
          bill,
          generateEway: bill.ewbStatus == 'FAILED',
        );
      } catch (_) {
        remainingOffline.add(bill);
      }
    }

    // 2. Fetch product catalog & live invoices
    await InvoiceApiService.fetchProductCatalog(_serverUrl);
    final res = await InvoiceApiService.pingAndFetchInvoices(_serverUrl);
    if (!mounted) return;
    setState(() {
      _checkingServer = false;
      _serverOnline = res.online;
      if (res.online) {
        _invoices = [...remainingOffline, ...res.invoices];
        _invoiceNoCtrl.text =
            BillNumberHelper.nextBillNumber(_invoices, _billType);
      }
      _ensureValidCatalogSelection();
    });
    if (res.online) {
      await SecureStorageService.saveCachedInvoices(_invoices);
    }
  }

  List<InvoiceRecord> get _modeInvoices => _invoices
      .where((inv) => _billType == BillType.eway
          ? BillNumberHelper.isEwayInvoice(inv)
          : !BillNumberHelper.isEwayInvoice(inv))
      .toList();

  void _focusField(String fieldKey, FocusNode focusNode, GlobalKey widgetKey, String message) {
    setState(() {
      _fieldErrors.clear();
      _fieldErrors[fieldKey] = message;
    });
    final ctx = widgetKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        alignment: 0.25,
      );
    }
    focusNode.requestFocus();
    _showBanner(message, isError: true);
  }

  void _showBanner(String msg, {bool isError = false, bool isWarning = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
          backgroundColor: isError
              ? const Color(0xFFDC2626)
              : isWarning
                  ? const Color(0xFFD97706)
                  : const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
  }

  void _addItem() {
    if (_selectedVarietyName.isEmpty) {
      _showBanner('Add a product to this category in Admin Panel first.', isError: true);
      return;
    }
    final qty = double.tryParse(_qtyCtrl.text.trim());
    if (qty == null || qty <= 0) {
      _focusField('qty', _qtyFocus, _qtyKey, 'Enter valid quantity / units');
      return;
    }
    final rate = double.tryParse(_rateCtrl.text.trim());
    if (rate == null || rate <= 0) {
      _focusField('rate', _rateFocus, _rateKey, 'Enter valid tariff rate');
      return;
    }

    final tax = AppConfig.productTypes[_selectedType] ??
        AppConfig.productTypes['POWDER']!;

    setState(() {
      _fieldErrors.remove('qty');
      _fieldErrors.remove('rate');
      _items.add(
        InvoiceItem(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          type: _selectedType,
          name: _selectedVarietyName,
          hsn: _selectedHsn.isNotEmpty ? _selectedHsn : tax.defaultHsn,
          unit: _selectedUnit,
          qty: qty,
          rate: rate,
          cgstRate: tax.cgst,
          sgstRate: tax.sgst,
          igstRate: tax.cgst + tax.sgst,
        ),
      );
      _qtyCtrl.clear();
      _rateCtrl.clear();
    });
  }

  bool _validateBeforeSave() {
    final billNo = _invoiceNoCtrl.text.trim();
    if (billNo.isEmpty) {
      _focusField('invoiceNo', _invoiceNoFocus, _invoiceNoKey, 'Bill number is required');
      return false;
    }
    if (_billType == BillType.eway && billNo.length > 16) {
      _focusField(
        'invoiceNo',
        _invoiceNoFocus,
        _invoiceNoKey,
        'Govt E-Way Bill No. must be 16 characters or fewer',
      );
      return false;
    }

    final phone = _phoneCtrl.text.trim();
    if (phone.isNotEmpty && !ValidationUtils.isValidPhone(phone)) {
      _focusField('phone', _phoneFocus, _phoneKey, 'Enter a valid 10-digit WhatsApp number');
      return false;
    }

    if (_shipToCtrl.text.trim().isEmpty) {
      _focusField('shipTo', _shipToFocus, _shipToKey, 'Consumer / Party name is required');
      return false;
    }

    final gstin = _gstinCtrl.text.trim();
    if (gstin.isNotEmpty && !ValidationUtils.isValidGstinOrUrp(gstin)) {
      _focusField(
        'gstin',
        _gstinFocus,
        _gstinKey,
        'Enter valid 15-digit GSTIN or leave blank / URP',
      );
      return false;
    }

    final pincode = _pincodeCtrl.text.trim();
    if (pincode.isNotEmpty && !ValidationUtils.isValidPincode(pincode)) {
      _focusField('pincode', _pincodeFocus, _pincodeKey, 'Pincode must be 6 digits');
      return false;
    }

    final distance = int.tryParse(_distanceCtrl.text.trim());
    if (_distanceCtrl.text.trim().isNotEmpty && (distance == null || distance <= 0)) {
      _focusField('distance', _distanceFocus, _distanceKey, 'Enter valid distance in KM');
      return false;
    }

    final vehicle = ValidationUtils.normalizeVehicle(_vehicleCtrl.text);
    if (_billType == BillType.eway && vehicle.isEmpty) {
      _focusField(
        'vehicle',
        _vehicleFocus,
        _vehicleKey,
        'Vehicle number is mandatory for E-Way Bill',
      );
      return false;
    }
    if (vehicle.isNotEmpty && !ValidationUtils.isValidVehicle(vehicle)) {
      _focusField(
        'vehicle',
        _vehicleFocus,
        _vehicleKey,
        'Use valid format like TN78VB3214 or TN78V3214',
      );
      return false;
    }

    if (_items.isEmpty) {
      if (_qtyCtrl.text.trim().isEmpty) {
        _focusField('qty', _qtyFocus, _qtyKey, 'Add at least one item to the bill');
      } else {
        _focusField('rate', _rateFocus, _rateKey, 'Tap Add Item after entering rate');
      }
      return false;
    }

    setState(() => _fieldErrors.clear());
    return true;
  }

  int get _buyerStateCode => ValidationUtils.resolveStateCode(
        _gstinCtrl.text,
        fallbackStateCode: AppConfig.companyInfo.stateCode,
      );

  bool get _isInterState =>
      _buyerStateCode != AppConfig.companyInfo.stateCode;

  Future<void> _promptAndSave() async {
    if (!_validateBeforeSave()) return;

    final isEway = _billType == BillType.eway;
    final totals =
        InvoiceTotals.fromItems(_items, isInterState: _isInterState);
    final vehicle = ValidationUtils.normalizeVehicle(_vehicleCtrl.text);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isEway ? 'Generate Official Govt E-Way Bill?' : 'Save Normal Bill?',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        content: Text(
          isEway
              ? 'Generate E-Way Bill #${_invoiceNoCtrl.text.trim()} for ${_shipToCtrl.text.trim()} (Vehicle: $vehicle, Total: ₹${_currency.format(totals.grandTotal)})?'
              : 'Save Normal Bill #${_invoiceNoCtrl.text.trim()} for ${_shipToCtrl.text.trim()} (Total: ₹${_currency.format(totals.grandTotal)})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor:
                  isEway ? const Color(0xFF059669) : const Color(0xFF0284C7),
            ),
            child: Text(isEway ? 'Generate EWB' : 'Save Bill'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _saveInvoice(generateEway: isEway);
    }
  }

  Future<void> _saveInvoice({required bool generateEway}) async {
    setState(() => _saving = true);

    final now = DateTime.now();
    final totals =
        InvoiceTotals.fromItems(_items, isInterState: _isInterState);
    final vehicle = ValidationUtils.normalizeVehicle(_vehicleCtrl.text);

    final draft = InvoiceRecord(
      id: '',
      invoiceNo: _invoiceNoCtrl.text.trim(),
      date: DateFormat('dd/MM/yyyy').format(now),
      dateTime: DateFormat('dd/MM/yyyy, hh:mm:ss a').format(now),
      shipTo: _shipToCtrl.text.trim(),
      buyerGstin: _gstinCtrl.text.trim().toUpperCase(),
      buyerPincode: _pincodeCtrl.text.trim(),
      buyerStateCode: _buyerStateCode,
      distanceKm: int.tryParse(_distanceCtrl.text.trim()) ?? 20,
      vehicleNo: vehicle,
      customerPhone: _phoneCtrl.text.replaceAll(RegExp(r'\D'), ''),
      items: List<InvoiceItem>.from(_items),
      totals: totals,
      timestamp: now.millisecondsSinceEpoch,
    );

    InvoiceRecord resultRecord;
    try {
      resultRecord = await InvoiceApiService.createInvoice(
        _serverUrl,
        draft,
        generateEway: generateEway,
      );

      if (generateEway) {
        if (resultRecord.hasEway) {
          _showBanner('Govt E-Way Bill #${resultRecord.ewbNo} Generated!');
        } else {
          _showBanner(
            'Bill Saved. Govt Portal: ${resultRecord.ewbError ?? "Pending Sync"}',
            isWarning: true,
          );
        }
      } else {
        _showBanner('Normal Bill #${resultRecord.invoiceNo} Saved!');
      }
    } catch (_) {
      resultRecord = InvoiceRecord(
        id: 'offline_${now.millisecondsSinceEpoch}',
        invoiceNo: draft.invoiceNo,
        date: draft.date,
        dateTime: draft.dateTime,
        shipTo: draft.shipTo,
        buyerGstin: draft.buyerGstin,
        buyerPincode: draft.buyerPincode,
        distanceKm: draft.distanceKm,
        vehicleNo: draft.vehicleNo,
        customerPhone: draft.customerPhone,
        items: draft.items,
        totals: draft.totals,
        ewbStatus: generateEway ? 'FAILED' : 'NOT_GENERATED',
        ewbError: 'Saved offline. Server unreachable.',
        timestamp: draft.timestamp,
      );
      _showBanner('Saved locally (Server offline).', isWarning: true);
    }

    if (!mounted) return;
    final updatedList = [resultRecord, ..._invoices];
    setState(() {
      _invoices = updatedList;
      _items.clear();
      _shipToCtrl.clear();
      _gstinCtrl.clear();
      _pincodeCtrl.clear();
      _vehicleCtrl.clear();
      _phoneCtrl.clear();
      _invoiceNoCtrl.text =
          BillNumberHelper.nextBillNumber(updatedList, _billType);
      _saving = false;
    });

    await SecureStorageService.saveCachedInvoices(updatedList);

    if (mounted) {
      await _openPreview(resultRecord);
    }
  }

  Future<InvoiceRecord?> _generateEwayForExisting(String invoiceId) async {
    setState(() => _actionLoadingId = invoiceId);
    try {
      final updated =
          await InvoiceApiService.generateEwayForInvoice(_serverUrl, invoiceId);
      if (!mounted) return null;
      final updatedList =
          _invoices.map((e) => e.id == invoiceId ? updated : e).toList();
      setState(() {
        _invoices = updatedList;
        _invoiceNoCtrl.text =
            BillNumberHelper.nextBillNumber(updatedList, _billType);
      });
      await SecureStorageService.saveCachedInvoices(updatedList);

      if (updated.hasEway) {
        _showBanner('Govt E-Way Bill #${updated.ewbNo} Generated!');
      } else {
        _showBanner(
          'Portal response: ${updated.ewbError ?? "Failed"}',
          isWarning: true,
        );
      }
      return updated;
    } catch (e) {
      _showBanner('Server error: $e', isError: true);
      return null;
    } finally {
      if (mounted) setState(() => _actionLoadingId = null);
    }
  }

  Future<void> _deleteInvoice(InvoiceRecord inv) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Bill Record?',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('Delete Bill #${inv.invoiceNo} (${inv.shipTo})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await InvoiceApiService.deleteInvoice(_serverUrl, inv.id);
    } catch (_) {
      // Remove locally even if offline
    }

    if (!mounted) return;
    final remaining = _invoices.where((e) => e.id != inv.id).toList();
    setState(() {
      _invoices = remaining;
      _invoiceNoCtrl.text = BillNumberHelper.nextBillNumber(remaining, _billType);
    });
    await SecureStorageService.saveCachedInvoices(remaining);
    _showBanner('Bill deleted.');
  }

  Future<void> _openPreview(InvoiceRecord inv) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BillPreviewSheet(
          invoice: inv,
          allowEwayTab: _billType == BillType.eway,
          initialMode: _billType == BillType.eway && inv.hasEway
              ? DocumentViewMode.ewb
              : DocumentViewMode.invoice,
          onGenerateEway:
              _billType == BillType.eway ? _generateEwayForExisting : null,
        ),
      ),
    );
  }

  Future<void> _openAdminPanel() async {
    final pinCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: _serverUrl);
    String? pinError;
    bool verifying = false;
    bool showUrlField = false;

    final verifiedPin = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> verify() async {
            final candidateUrl =
                urlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
            if (!SecureStorageService.isAllowedServerUrl(candidateUrl)) {
              setDialogState(
                () => pinError =
                    'Use HTTPS for live URL (HTTP allowed only for localhost/LAN).',
              );
              return;
            }
            if (candidateUrl != _serverUrl) {
              await SecureStorageService.saveServerUrl(candidateUrl);
              if (mounted) {
                setState(() => _serverUrl = candidateUrl);
                _syncWithServer();
              }
            }

            final pin = pinCtrl.text.trim();
            if (pin.isEmpty) {
              setDialogState(() => pinError = 'Enter Admin PIN');
              return;
            }
            setDialogState(() {
              verifying = true;
              pinError = null;
            });
            try {
              final ok =
                  await InvoiceApiService.verifyAdminPin(candidateUrl, pin);
              if (ok && ctx.mounted) {
                Navigator.of(ctx).pop(pin);
              } else {
                setDialogState(() {
                  verifying = false;
                  pinError = 'Invalid Admin PIN';
                });
              }
            } catch (e) {
              setDialogState(() {
                verifying = false;
                pinError = e.toString().replaceFirst('Exception: ', '');
              });
            }
          }

          return Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: GlassContainer(
              borderRadius: 24,
              tintColor: Colors.white.withValues(alpha: 0.92),
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.admin_panel_settings,
                          color: Color(0xFF4F46E5)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Admin Panel Access',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Switch Local / Live URL',
                        onPressed: () =>
                            setDialogState(() => showUrlField = !showUrlField),
                        icon: Icon(
                          Icons.dns_outlined,
                          size: 20,
                          color: showUrlField
                              ? const Color(0xFF4F46E5)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Enter Admin PIN to manage categories, GST rates, products, and view history.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  if (showUrlField) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: urlCtrl,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                        labelText: 'Server URL (Local or Live)',
                        hintText: 'http://localhost:5000',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => setDialogState(
                            () => urlCtrl.text = AppConfig.devServerUrl,
                          ),
                          child: const Text('Use Dev',
                              style: TextStyle(fontSize: 11.5)),
                        ),
                        TextButton(
                          onPressed: () => setDialogState(
                            () => urlCtrl.text = AppConfig.prodServerUrl,
                          ),
                          child: const Text('Use Prod',
                              style: TextStyle(fontSize: 11.5)),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: pinCtrl,
                    autofocus: true,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    onSubmitted: (_) => verify(),
                    decoration: InputDecoration(
                      labelText: 'Admin PIN',
                      errorText: pinError,
                      prefixIcon: const Icon(Icons.lock_outline),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed:
                              verifying ? null : () => Navigator.of(ctx).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: verifying ? null : verify,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF4F46E5),
                          ),
                          child: verifying
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Open'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    pinCtrl.dispose();
    urlCtrl.dispose();
    if (verifiedPin == null || !mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AdminPanelSheet(
          serverUrl: _serverUrl,
          adminPin: verifiedPin,
          onServerUrlUpdated: (newUrl) {
            if (mounted) {
              setState(() => _serverUrl = newUrl);
              _syncWithServer();
            }
          },
        ),
      ),
    );

    if (mounted) {
      setState(() => _ensureValidCatalogSelection());
    }
  }

  @override
  Widget build(BuildContext context) {
    final company = AppConfig.companyInfo;

    return Scaffold(
      extendBody: true,
      backgroundColor: Colors.transparent,
      body: IosGlassBackdrop(
        child: Column(
          children: [
            _buildHeader(company),
            Expanded(
              child: _tabIndex == 0 ? _buildNewBillTab() : _buildLedgerTab(),
            ),
          ],
        ),
      ),
      bottomNavigationBar: IosFloatingBottomBar(
        selectedIndex: _tabIndex,
        ledgerCount: _modeInvoices.length,
        onSelect: (i) => setState(() => _tabIndex = i),
      ),
    );
  }

  Widget _buildHeader(CompanyInfo company) {
    final isEway = _billType == BillType.eway;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        14,
        MediaQuery.of(context).padding.top + 8,
        14,
        6,
      ),
      child: GlassContainer(
        borderRadius: 26,
        tintColor: (isEway ? const Color(0xFF312E81) : const Color(0xFF0F766E))
            .withValues(alpha: 0.82),
        borderColor: Colors.white.withValues(alpha: 0.28),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            GestureDetector(
              onDoubleTap: _openAdminPanel,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Image.asset(
                  isEway
                      ? 'assets/images/eway_logo.png'
                      : 'assets/images/normal_logo.png',
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    company.name.isEmpty ? 'SMC E-Way Bill' : company.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isEway
                        ? (_tabIndex == 0
                            ? 'Govt E-Way Bill & Dispatch'
                            : 'E-Way Bill Ledger')
                        : (_tabIndex == 0
                            ? 'Invoice & Billing'
                            : 'Invoice Ledger'),
                    style: TextStyle(
                      color: isEway
                          ? const Color(0xFFA5B4FC)
                          : const Color(0xFF99F6E4),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _serverOnline
                    ? const Color(0xFF10B981).withValues(alpha: 0.26)
                    : const Color(0xFFEF4444).withValues(alpha: 0.26),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _serverOnline
                      ? const Color(0xFF34D399)
                      : const Color(0xFFFCA5A5),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _checkingServer
                        ? Icons.sync
                        : _serverOnline
                            ? Icons.cloud_done
                            : Icons.cloud_off,
                    size: 13,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _checkingServer
                        ? 'Sync'
                        : _serverOnline
                            ? 'Online'
                            : 'Offline',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNewBillTab() {
    final totals =
        InvoiceTotals.fromItems(_items, isInterState: _isInterState);
    final varieties =
        AppConfig.productVarieties[_selectedType] ?? const <ProductVariety>[];
    final isEway = _billType == BillType.eway;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 108),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── CONSUMER & DISPATCH DETAILS CARD ──
          _SectionCard(
            title: 'Consumer & Dispatch',
            subtitle: 'Party, GSTIN & vehicle details',
            icon: Icons.local_shipping_outlined,
            accentColor: const Color(0xFF4F46E5),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildTextField(
                        key: _invoiceNoKey,
                        errorKey: 'invoiceNo',
                        label: isEway ? 'E-Way Bill No.' : 'Normal Bill No.',
                        controller: _invoiceNoCtrl,
                        focusNode: _invoiceNoFocus,
                        prefixIcon: Icons.tag,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildTextField(
                        label: 'Billing Date',
                        controller: _dateCtrl,
                        readOnly: true,
                        prefixIcon: Icons.calendar_today,
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: DateTime.now(),
                            firstDate: DateTime(2022),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            _dateCtrl.text =
                                DateFormat('yyyy-MM-dd').format(picked);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  key: _phoneKey,
                  errorKey: 'phone',
                  label: 'Customer WhatsApp (10-digit)',
                  hint: 'e.g. 9876543210',
                  controller: _phoneCtrl,
                  focusNode: _phoneFocus,
                  keyboardType: TextInputType.phone,
                  prefixIcon: Icons.chat_outlined,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  key: _shipToKey,
                  errorKey: 'shipTo',
                  label: 'Consumer / Party Name *',
                  hint: 'e.g. Sri Ram Traders',
                  controller: _shipToCtrl,
                  focusNode: _shipToFocus,
                  textCapitalization: TextCapitalization.words,
                  prefixIcon: Icons.person_outline,
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  key: _gstinKey,
                  errorKey: 'gstin',
                  label: 'Consumer GSTIN (or URP)',
                  hint: '15-digit GSTIN or leave blank',
                  controller: _gstinCtrl,
                  focusNode: _gstinFocus,
                  textCapitalization: TextCapitalization.characters,
                  prefixIcon: Icons.badge_outlined,
                  inputFormatters: [LengthLimitingTextInputFormatter(15)],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildTextField(
                        key: _pincodeKey,
                        errorKey: 'pincode',
                        label: 'Pincode',
                        hint: '627001',
                        controller: _pincodeCtrl,
                        focusNode: _pincodeFocus,
                        keyboardType: TextInputType.number,
                        prefixIcon: Icons.location_on_outlined,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildTextField(
                        key: _distanceKey,
                        errorKey: 'distance',
                        label: 'Distance (KM)',
                        hint: '20',
                        controller: _distanceCtrl,
                        focusNode: _distanceFocus,
                        keyboardType: TextInputType.number,
                        prefixIcon: Icons.route_outlined,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  key: _vehicleKey,
                  errorKey: 'vehicle',
                  label: isEway
                      ? 'Vehicle No. * (TN78VB3214 or TN78V3214)'
                      : 'Vehicle No. (Optional)',
                  hint: 'TN78VB3214 or TN78V3214',
                  controller: _vehicleCtrl,
                  focusNode: _vehicleFocus,
                  textCapitalization: TextCapitalization.characters,
                  prefixIcon: Icons.local_shipping,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                    LengthLimitingTextInputFormatter(10),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── CONSIGNMENT ITEMS & TARIFF CARD ──
          _SectionCard(
            title: 'Consignment & Tariff',
            subtitle: 'Products, HSN & GST calculation',
            icon: Icons.inventory_2_outlined,
            accentColor: const Color(0xFF0EA5E9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF).withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFC7D2FE).withValues(alpha: 0.8),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: AppConfig.productTypes.containsKey(_selectedType)
                                  ? _selectedType
                                  : null,
                              isExpanded: true,
                              decoration: _dropdownDecoration('Category'),
                              items: AppConfig.productTypes.values
                                  .map(
                                    (cat) => DropdownMenuItem(
                                      value: cat.key,
                                      child: Text(
                                        '${cat.label} (${(cat.cgst + cat.sgst).toStringAsFixed(0)}%)',
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val == null) return;
                                final list = AppConfig.productVarieties[val] ??
                                    const <ProductVariety>[];
                                final cat = AppConfig.productTypes[val];
                                setState(() {
                                  _selectedType = val;
                                  if (list.isNotEmpty) {
                                    final first = list.first;
                                    _selectedVarietyName = first.name;
                                    _selectedHsn = first.hsn;
                                    _selectedUnit = first.unit;
                                  } else {
                                    _selectedVarietyName = '';
                                    _selectedHsn = cat?.defaultHsn ?? '2507';
                                    _selectedUnit = 'TON';
                                  }
                                  _qtyCtrl.clear();
                                  _rateCtrl.clear();
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: varieties.any((v) => v.name == _selectedVarietyName)
                                  ? _selectedVarietyName
                                  : null,
                              isExpanded: true,
                              decoration: _dropdownDecoration('Variety'),
                              items: varieties
                                  .map(
                                    (v) => DropdownMenuItem(
                                      value: v.name,
                                      child: Text(v.name),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val == null) return;
                                final v = varieties.firstWhere((e) => e.name == val);
                                setState(() {
                                  _selectedVarietyName = v.name;
                                  _selectedHsn = v.hsn;
                                  _selectedUnit = v.unit;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildTextField(
                              key: _qtyKey,
                              errorKey: 'qty',
                              label: 'Qty ($_selectedUnit)',
                              hint: '0',
                              controller: _qtyCtrl,
                              focusNode: _qtyFocus,
                              keyboardType:
                                  const TextInputType.numberWithOptions(decimal: true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildTextField(
                              key: _rateKey,
                              errorKey: 'rate',
                              label: 'Rate ₹',
                              hint: '0',
                              controller: _rateCtrl,
                              focusNode: _rateFocus,
                              keyboardType:
                                  const TextInputType.numberWithOptions(decimal: true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 50,
                            child: FilledButton.icon(
                              onPressed: _addItem,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF4F46E5),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Add'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No consignment items added yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else
                  ..._items.map(
                    (item) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                                Text(
                                  '${item.qty} ${item.unit} × ₹${item.rate} • HSN ${item.hsn}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '₹${_currency.format(item.amount)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF059669),
                              fontSize: 14,
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(
                              () => _items.removeWhere((e) => e.id == item.id),
                            ),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_items.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Column(
                      children: [
                        _totalLine('Subtotal', '₹${_currency.format(totals.subtotal)}'),
                        if (_isInterState)
                          _totalLine('IGST (Inter-State)', '₹${_currency.format(totals.igst)}')
                        else ...[
                          _totalLine('CGST', '₹${_currency.format(totals.cgst)}'),
                          _totalLine('SGST', '₹${_currency.format(totals.sgst)}'),
                        ],
                        const Divider(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Net Payable Total',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              '₹${_currency.format(totals.grandTotal)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 19,
                                color: Color(0xFF059669),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _promptAndSave,
                    style: FilledButton.styleFrom(
                      backgroundColor: isEway
                          ? const Color(0xFF10B981)
                          : const Color(0xFF4F46E5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(isEway ? Icons.qr_code_2 : Icons.save),
                    label: Text(
                      _saving
                          ? (isEway
                              ? 'Generating Govt E-Way Bill...'
                              : 'Saving Normal Bill...')
                          : (isEway
                              ? 'Save & Generate Govt E-Way Bill'
                              : 'Save Normal Bill'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLedgerTab() {
    final modeList = _modeInvoices;
    final totalRevenue =
        modeList.fold<double>(0, (sum, inv) => sum + inv.totals.grandTotal);
    final todayStr = DateFormat('dd/MM/yyyy').format(DateTime.now());
    final todayCount = modeList.where((i) => i.date == todayStr).length;
    final activeEwbCount = modeList.where((i) => i.hasEway).length;

    final filtered = modeList.where((inv) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!inv.shipTo.toLowerCase().contains(q) &&
            !inv.invoiceNo.toLowerCase().contains(q)) {
          return false;
        }
      }
      if (_filterType.isNotEmpty &&
          !inv.items.any((item) => item.type == _filterType)) {
        return false;
      }
      if (_filterDate.isNotEmpty && inv.date != _filterDate) {
        return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: _syncWithServer,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 108),
        children: [
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Total Billed',
                  value:
                      '₹${NumberFormat('#,##0', 'en_IN').format(totalRevenue)}',
                  icon: Icons.currency_rupee,
                  color: const Color(0xFF059669),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Total Bills',
                  value: '${modeList.length}',
                  icon: Icons.receipt_long,
                  color: const Color(0xFF0284C7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: "Today's Bills",
                  value: '$todayCount',
                  icon: Icons.today,
                  color: const Color(0xFFD97706),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: _billType == BillType.eway ? 'Active EWB' : 'Normal Bills',
                  value: _billType == BillType.eway
                      ? '$activeEwbCount'
                      : '${modeList.length}',
                  icon: Icons.verified,
                  color: const Color(0xFF334155),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GlassContainer(
            borderRadius: 18,
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: 'Search by Bill No. or Consumer Name...',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _filterType,
                        isExpanded: true,
                        decoration: _dropdownDecoration('Tariff'),
                        items: const [
                          DropdownMenuItem(value: '', child: Text('All Tariffs')),
                          DropdownMenuItem(
                            value: 'POWDER',
                            child: Text('Powder (5%)'),
                          ),
                          DropdownMenuItem(
                            value: 'BRICKS',
                            child: Text('Bricks (18%)'),
                          ),
                        ],
                        onChanged: (v) => setState(() => _filterType = v ?? ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _filterDateCtrl,
                        readOnly: true,
                        decoration: InputDecoration(
                          labelText: 'Date',
                          isDense: true,
                          suffixIcon: _filterDate.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _filterDateCtrl.clear();
                                    setState(() => _filterDate = '');
                                  },
                                )
                              : const Icon(Icons.calendar_today, size: 18),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: DateTime.now(),
                            firstDate: DateTime(2022),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            final formatted =
                                DateFormat('dd/MM/yyyy').format(picked);
                            _filterDateCtrl.text = formatted;
                            setState(() => _filterDate = formatted);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Text(
                'No matching bills found.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 15),
              ),
            )
          else
            ...filtered.map(_buildLedgerCard),
        ],
      ),
    );
  }

  Widget _buildLedgerCard(InvoiceRecord inv) {
    final isEwayType = BillNumberHelper.isEwayInvoice(inv);
    return GlassContainer(
      margin: const EdgeInsets.only(bottom: 12),
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '#${inv.invoiceNo}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: inv.hasEway
                      ? const Color(0xFFDCFCE7)
                      : inv.ewbStatus == 'FAILED'
                          ? const Color(0xFFFEE2E2)
                          : const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  inv.hasEway
                      ? 'EWB #${inv.ewbNo}'
                      : inv.ewbStatus == 'FAILED'
                          ? 'EWB Pending'
                          : isEwayType
                              ? 'E-Way Draft'
                              : 'Normal Bill',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: inv.hasEway
                        ? const Color(0xFF15803D)
                        : inv.ewbStatus == 'FAILED'
                            ? const Color(0xFFB91C1C)
                            : const Color(0xFF0369A1),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '₹${NumberFormat('#,##0', 'en_IN').format(inv.totals.grandTotal)}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF059669),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => _openPreview(inv),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inv.shipTo.isEmpty ? 'Unknown Consumer' : inv.shipTo,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${inv.vehicleNo.isEmpty ? "No Vehicle" : inv.vehicleNo} • ${inv.items.length} Items • ${inv.dateTime ?? inv.date}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _CardBtn(
                icon: Icons.visibility,
                bg: const Color(0xFFE0F2FE),
                fg: const Color(0xFF0284C7),
                onTap: () => _openPreview(inv),
              ),
              const SizedBox(width: 8),
              _CardBtn(
                icon: Icons.chat,
                bg: const Color(0xFFDCFCE7),
                fg: const Color(0xFF15803D),
                onTap: () => PdfShareService.sharePdfToWhatsApp(
                  inv,
                  mode: inv.hasEway
                      ? DocumentViewMode.ewb
                      : DocumentViewMode.invoice,
                ),
              ),
              const SizedBox(width: 8),
              _CardBtn(
                icon: Icons.share,
                bg: const Color(0xFFF1F5F9),
                fg: const Color(0xFF334155),
                onTap: () => PdfShareService.sharePdfToWhatsApp(
                  inv,
                  mode: inv.hasEway
                      ? DocumentViewMode.ewb
                      : DocumentViewMode.invoice,
                  targetCustomer: false,
                ),
              ),
              if (_billType == BillType.eway && !inv.hasEway) ...[
                const SizedBox(width: 8),
                _CardBtn(
                  icon: _actionLoadingId == inv.id
                      ? Icons.hourglass_top
                      : Icons.qr_code_2,
                  bg: const Color(0xFFFEF9C3),
                  fg: const Color(0xFFA16207),
                  onTap: _actionLoadingId == inv.id
                      ? null
                      : () => _generateEwayForExisting(inv.id),
                ),
              ],
              const SizedBox(width: 8),
              _CardBtn(
                icon: Icons.delete_outline,
                bg: const Color(0xFFFEE2E2),
                fg: const Color(0xFFEF4444),
                onTap: () => _deleteInvoice(inv),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    Key? key,
    String? errorKey,
    required String label,
    String? hint,
    required TextEditingController controller,
    FocusNode? focusNode,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    IconData? prefixIcon,
    bool readOnly = false,
    VoidCallback? onTap,
    List<TextInputFormatter>? inputFormatters,
  }) {
    final errorText = errorKey != null ? _fieldErrors[errorKey] : null;
    return TextField(
      key: key,
      controller: controller,
      focusNode: focusNode,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      readOnly: readOnly,
      onTap: onTap,
      inputFormatters: inputFormatters,
      onChanged: errorKey == null
          ? null
          : (_) {
              if (_fieldErrors[errorKey] != null) {
                setState(() => _fieldErrors.remove(errorKey));
              }
            },
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: errorText,
        prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 19) : null,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.72),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.9)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF007AFF), width: 1.8),
        ),
      ),
    );
  }

  InputDecoration _dropdownDecoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.75),
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );
  }

  Widget _totalLine(String label, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF475569))),
          Text(val, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      borderRadius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: accentColor, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFF0F172A),
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Divider(
            height: 22,
            color: const Color(0xFFCBD5E1).withValues(alpha: 0.55),
          ),
          child,
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      borderRadius: 18,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardBtn extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback? onTap;

  const _CardBtn({
    required this.icon,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: fg, size: 18),
      ),
    );
  }
}
