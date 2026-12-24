import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../config/app_config.dart';
import '../models/invoice_models.dart';
import '../services/pdf_share_service.dart';
import 'glass_widgets.dart';

class BillPreviewSheet extends StatefulWidget {
  final InvoiceRecord invoice;
  final DocumentViewMode initialMode;
  final bool allowEwayTab;
  final Future<InvoiceRecord?> Function(String invoiceId)? onGenerateEway;

  const BillPreviewSheet({
    super.key,
    required this.invoice,
    required this.initialMode,
    this.allowEwayTab = true,
    this.onGenerateEway,
  });

  @override
  State<BillPreviewSheet> createState() => _BillPreviewSheetState();
}

class _BillPreviewSheetState extends State<BillPreviewSheet> {
  late InvoiceRecord _invoice;
  late DocumentViewMode _mode;
  bool _busy = false;
  bool _generatingEwb = false;

  final NumberFormat _currency = NumberFormat('#,##0.00', 'en_IN');

  @override
  void initState() {
    super.initState();
    _invoice = widget.invoice;
    _mode = widget.initialMode;
  }

  Future<void> _runAction(Future<void> Function() action, String successMsg) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(successMsg), backgroundColor: const Color(0xFF059669)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red.shade700),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleGenerateEway() async {
    if (widget.onGenerateEway == null || _generatingEwb) return;
    setState(() => _generatingEwb = true);
    try {
      final updated = await widget.onGenerateEway!(_invoice.id);
      if (updated != null && mounted) {
        setState(() {
          _invoice = updated;
          if (updated.hasEway) _mode = DocumentViewMode.ewb;
        });
      }
    } finally {
      if (mounted) setState(() => _generatingEwb = false);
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
            ClipRRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    14,
                    MediaQuery.of(context).padding.top + 10,
                    14,
                    10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.72),
                    border: Border(
                      bottom: BorderSide(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (widget.allowEwayTab) ...[
                        _ModePill(
                          label: 'Govt EWB-01',
                          icon: Icons.qr_code_2,
                          selected: _mode == DocumentViewMode.ewb,
                          activeColor: const Color(0xFF059669),
                          onTap: () =>
                              setState(() => _mode = DocumentViewMode.ewb),
                        ),
                        const SizedBox(width: 8),
                      ],
                      _ModePill(
                        label: 'Invoice',
                        icon: Icons.receipt_long,
                        selected: _mode == DocumentViewMode.invoice,
                        activeColor: const Color(0xFF007AFF),
                        onTap: () =>
                            setState(() => _mode = DocumentViewMode.invoice),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(18),
                        child: const CircleAvatar(
                          radius: 17,
                          backgroundColor: Color(0xFFFF3B30),
                          child:
                              Icon(Icons.close, color: Colors.white, size: 18),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 110),
                child: _mode == DocumentViewMode.ewb
                    ? _buildEwbView(company)
                    : _buildTaxInvoiceView(company),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 0, 36, 12),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(36),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.22),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(36),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B).withValues(alpha: 0.74),
                    borderRadius: BorderRadius.circular(36),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _ActionIcon(
                        icon: Icons.chat,
                        label: 'WhatsApp',
                        color: const Color(0xFF34C759),
                        disabled: _busy,
                        onTap: () => _runAction(
                          () => PdfShareService.sharePdfToWhatsApp(
                            _invoice,
                            mode: _mode,
                            targetCustomer: true,
                          ),
                          'Opening customer WhatsApp...',
                        ),
                      ),
                      _ActionIcon(
                        icon: Icons.share,
                        label: 'Share',
                        color: const Color(0xFF007AFF),
                        disabled: _busy,
                        onTap: () => _runAction(
                          () => PdfShareService.sharePdfToWhatsApp(
                            _invoice,
                            mode: _mode,
                            targetCustomer: false,
                          ),
                          'Opening WhatsApp contact picker...',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEwbView(CompanyInfo company) {
    if (!_invoice.hasEway) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF0284C7), width: 1.5),
        ),
        child: Column(
          children: [
            const Icon(Icons.bolt, size: 48, color: Color(0xFF0284C7)),
            const SizedBox(height: 10),
            const Text(
              'Government E-Way Bill Not Generated Yet',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'This bill was saved as a Normal Bill. You can generate an official Government E-Way Bill now if needed.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
            ),
            if (widget.onGenerateEway != null) ...[
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _generatingEwb ? null : _handleGenerateEway,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _generatingEwb
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.qr_code_2),
                  label: Text(
                    _generatingEwb
                        ? 'Connecting to Govt Portal...'
                        : 'Generate Govt E-Way Bill Now',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final qrPayload =
        '${(_invoice.ewbNo ?? '').replaceAll(RegExp(r'\s+'), '')}/${company.gstin}/${AppConfig.formatNicQrDateTime(_invoice.ewbDate ?? _invoice.date)}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Column(
            children: [
              Text(
                'GOVERNMENT OF INDIA',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              Text(
                'GOODS AND SERVICES TAX - E-WAY BILL SYSTEM',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E40AF),
                ),
              ),
              Text(
                'FORM GST EWB-01 (E-Way Bill)',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const Divider(thickness: 1.5, color: Colors.black),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'E-Way Bill No: ${_invoice.ewbNo}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF15803D),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Date: ${_invoice.ewbDate ?? _invoice.date}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    Text(
                      'Valid Until: ${_invoice.ewbValidUpto ?? 'As per Road Norms'}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Generated By: ${company.gstin}',
                      style: const TextStyle(fontSize: 10, color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade400),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    QrImageView(data: qrPayload, size: 96),
                    const Text(
                      'NIC Form EWB-01',
                      style: TextStyle(fontSize: 8.5, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _sectionStrip('PART-A: Details of Goods & Tax'),
          _kvTable([
            ['Supplier GSTIN', '${company.gstin} - ${company.name}'],
            ['Dispatch Place', '${company.address} (${company.pincode})'],
            [
              'Recipient GSTIN',
              _invoice.buyerGstin.isEmpty ? 'URP' : _invoice.buyerGstin
            ],
            [
              'Delivery Place',
              '${_invoice.buyerPlace.isNotEmpty ? _invoice.buyerPlace : _invoice.shipTo} (${_invoice.buyerPincode.isNotEmpty ? _invoice.buyerPincode : company.pincode})'
            ],
            ['Doc No. & Date', 'Bill #${_invoice.invoiceNo} (${_invoice.date})'],
            [
              'Value of Goods',
              '₹${_currency.format(_invoice.totals.subtotal)} | Net: ₹${_currency.format(_invoice.totals.grandTotal)}'
            ],
            ['HSN Codes', _invoice.items.map((e) => e.hsn).toSet().join(', ')],
          ]),
          const SizedBox(height: 12),
          _sectionStrip('PART-B: Vehicle & Transportation Details'),
          _kvTable([
            ['Mode', 'Road'],
            [
              'Vehicle No.',
              _invoice.vehicleNo.isEmpty ? 'N/A' : _invoice.vehicleNo
            ],
            [
              'From',
              company.dispatchPlace.isNotEmpty
                  ? company.dispatchPlace
                  : 'Origin'
            ],
            ['Entered Date', _invoice.date],
          ]),
        ],
      ),
    );
  }

  Widget _buildTaxInvoiceView(CompanyInfo company) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Text(
                company.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                company.address,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)),
              ),
              Text(
                'Ph: ${company.phone} | GSTIN: ${company.gstin}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
              ),
              const Divider(thickness: 1.5, color: Color(0xFF0284C7)),
              const Text(
                'INVOICE',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Bill No: #${_invoice.invoiceNo}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
              Text(
                'Date: ${_invoice.dateTime ?? _invoice.date}',
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
          if (_invoice.hasEway) ...[
            const SizedBox(height: 4),
            Text(
              'Govt EWB: #${_invoice.ewbNo}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Color(0xFF059669),
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CONSUMER / BILLED TO',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0284C7),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _invoice.shipTo,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                Text(
                  'GSTIN/URP: ${_invoice.buyerGstin.isEmpty ? 'URP' : _invoice.buyerGstin}',
                  style: const TextStyle(fontSize: 11),
                ),
                Text(
                  'WhatsApp: ${_invoice.customerPhone.isEmpty ? 'N/A' : _invoice.customerPhone} • Vehicle: ${_invoice.vehicleNo.isEmpty ? 'N/A' : _invoice.vehicleNo}',
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ..._invoice.items.map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.circular(8),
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
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          '${item.qty} ${item.unit} × ₹${_currency.format(item.rate)} • HSN ${item.hsn}',
                          style: const TextStyle(
                            fontSize: 10.5,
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
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Column(
              children: [
                _sumRow('Subtotal', '₹${_currency.format(_invoice.totals.subtotal)}'),
                if (_invoice.totals.igst > 0)
                  _sumRow('IGST', '₹${_currency.format(_invoice.totals.igst)}')
                else ...[
                  _sumRow('CGST', '₹${_currency.format(_invoice.totals.cgst)}'),
                  _sumRow('SGST', '₹${_currency.format(_invoice.totals.sgst)}'),
                ],
                const Divider(),
                _sumRow(
                  'Net Payable',
                  '₹${_currency.format(_invoice.totals.grandTotal)}',
                  bold: true,
                  color: const Color(0xFF059669),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionStrip(String title) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        border: Border.all(color: Colors.black),
      ),
      child: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
      ),
    );
  }

  Widget _kvTable(List<List<String>> rows) {
    return Table(
      border: TableBorder.all(color: Colors.black),
      columnWidths: const {
        0: FlexColumnWidth(1.6),
        1: FlexColumnWidth(2.8),
      },
      children: rows
          .map(
            (r) => TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(
                    r[0],
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 10.5,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(r[1], style: const TextStyle(fontSize: 10.5)),
                ),
              ],
            ),
          )
          .toList(),
    );
  }

  Widget _sumRow(String label, String val, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              fontSize: bold ? 13 : 11.5,
            ),
          ),
          Text(
            val,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              fontSize: bold ? 14 : 11.5,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _ModePill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? activeColor : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : const Color(0xFF475569),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool disabled;
  final VoidCallback onTap;

  const _ActionIcon({
    required this.icon,
    required this.label,
    required this.color,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(26),
          child: CircleAvatar(
            radius: 23,
            backgroundColor: disabled ? Colors.grey.shade400 : color,
            child: Icon(icon, color: Colors.white, size: 21),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}
