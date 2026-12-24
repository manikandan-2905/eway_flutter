import 'package:flutter_test/flutter_test.dart';
import 'package:smc_eway_bill/models/invoice_models.dart';
import 'package:smc_eway_bill/services/secure_storage_service.dart';

void main() {
  group('Vehicle number validation', () {
    test('accepts new 2-letter series and old 1-letter series', () {
      expect(ValidationUtils.isValidVehicle('TN78VB3214'), isTrue);
      expect(ValidationUtils.isValidVehicle('tn78v3214'), isTrue);
      expect(ValidationUtils.isValidVehicle('TN 78 V 3214'), isTrue);
    });

    test('rejects invalid or unnecessary vehicle values', () {
      expect(ValidationUtils.isValidVehicle('TN781234'), isFalse);
      expect(ValidationUtils.isValidVehicle('TN78VBC3214'), isFalse);
      expect(ValidationUtils.isValidVehicle('INVALID'), isFalse);
      expect(ValidationUtils.isValidVehicle('123456'), isFalse);
    });
  });

  group('Separate Normal & E-Way bill numbering', () {
    test('increments Normal and E-Way sequences independently', () {
      final sampleInvoices = [
        InvoiceRecord(
          id: '1',
          invoiceNo: 'NB-004',
          date: '23/12/2026',
          shipTo: 'Buyer A',
          items: const [],
          totals: const InvoiceTotals(subtotal: 0, cgst: 0, sgst: 0, grandTotal: 0),
          timestamp: 1,
        ),
        InvoiceRecord(
          id: '2',
          invoiceNo: 'EWB-011',
          date: '23/12/2026',
          shipTo: 'Buyer B',
          ewbNo: '331001234567',
          ewbStatus: 'GENERATED',
          items: const [],
          totals: const InvoiceTotals(subtotal: 0, cgst: 0, sgst: 0, grandTotal: 0),
          timestamp: 2,
        ),
      ];

      expect(BillNumberHelper.nextBillNumber(sampleInvoices, BillType.normal), 'NB-005');
      expect(BillNumberHelper.nextBillNumber(sampleInvoices, BillType.eway), 'EWB-012');
    });
  });

  group('GST totals calculation', () {
    test('computes 5% GST for POWDER and 18% GST for BRICKS', () {
      final items = [
        const InvoiceItem(
          id: 'a',
          type: 'POWDER',
          name: 'Dolomite 80 Mesh',
          hsn: '2507',
          unit: 'TON',
          qty: 10,
          rate: 1000,
          cgstRate: 2.5,
          sgstRate: 2.5,
          igstRate: 5.0,
        ),
        const InvoiceItem(
          id: 'b',
          type: 'BRICKS',
          name: '1 Feet Brick',
          hsn: '6815',
          unit: 'NOS',
          qty: 100,
          rate: 10,
          cgstRate: 9.0,
          sgstRate: 9.0,
          igstRate: 18.0,
        ),
      ];

      final totals = InvoiceTotals.fromItems(items);
      expect(totals.subtotal, 11000);
      expect(totals.cgst, 250 + 90);
      expect(totals.sgst, 250 + 90);
      expect(totals.igst, 0);
      expect(totals.grandTotal, 11680);

      final interStateTotals = InvoiceTotals.fromItems(items, isInterState: true);
      expect(interStateTotals.cgst, 0);
      expect(interStateTotals.sgst, 0);
      expect(interStateTotals.igst, 680);
      expect(interStateTotals.grandTotal, 11680);

      expect(ValidationUtils.resolveStateCode('29ABCDE1234F1Z5'), 29);
      expect(ValidationUtils.resolveStateCode('URP'), 33);
    });
  });

  group('Server URL security check', () {
    test('requires HTTPS for remote hosts and allows HTTP only for LAN/local', () {
      expect(SecureStorageService.isAllowedServerUrl('https://api.example.com'), isTrue);
      expect(SecureStorageService.isAllowedServerUrl('http://192.168.1.10:5000'), isTrue);
      expect(SecureStorageService.isAllowedServerUrl('http://api.example.com'), isFalse);
      expect(SecureStorageService.isAllowedServerUrl('not-a-url'), isFalse);
    });
  });
}
