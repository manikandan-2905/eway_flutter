import 'package:flutter/material.dart';
import '../services/invoice_api_service.dart';
import '../services/secure_storage_service.dart';
import 'glass_widgets.dart';

class ServerSettingsDialog extends StatefulWidget {
  final String currentUrl;
  final bool isOnline;
  final int? latencyMs;

  const ServerSettingsDialog({
    super.key,
    required this.currentUrl,
    required this.isOnline,
    this.latencyMs,
  });

  @override
  State<ServerSettingsDialog> createState() => _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends State<ServerSettingsDialog> {
  late final TextEditingController _urlController;
  bool _testing = false;
  late bool _online;
  int? _latency;
  String? _error;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.currentUrl);
    _online = widget.isOnline;
    _latency = widget.latencyMs;
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _testPing() async {
    final candidate = _urlController.text.trim();
    if (!SecureStorageService.isAllowedServerUrl(candidate)) {
      setState(() {
        _error = 'Use HTTPS for remote URLs (HTTP allowed only for local/LAN IP).';
      });
      return;
    }
    setState(() {
      _testing = true;
      _error = null;
    });
    final result = await InvoiceApiService.pingAndFetchInvoices(candidate);
    if (mounted) {
      setState(() {
        _testing = false;
        _online = result.online;
        _latency = result.latencyMs;
      });
    }
  }

  Future<void> _save() async {
    final candidate = _urlController.text.trim();
    try {
      await SecureStorageService.saveServerUrl(candidate);
      if (mounted) Navigator.of(context).pop(candidate.replaceAll(RegExp(r'/+$'), ''));
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: GlassContainer(
        borderRadius: 24,
        tintColor: Colors.white.withValues(alpha: 0.84),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.dns, color: Color(0xFF0284C7)),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Secure Server Settings',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Stored encrypted on device. Remote servers require HTTPS; local LAN testing allows HTTP.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Backend Server URL',
                hintText: 'https://your-server.example.com',
                errorText: _error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Connection Status',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                  ),
                  Text(
                    _testing
                        ? 'Pinging...'
                        : _online
                            ? 'Connected (${_latency ?? 0}ms)'
                            : 'Offline',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _testing
                          ? Colors.amber.shade800
                          : _online
                              ? const Color(0xFF15803D)
                              : const Color(0xFFB91C1C),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _testing ? null : _testPing,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Test Ping'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
