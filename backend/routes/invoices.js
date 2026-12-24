const express = require('express');
const router = express.Router();
const Invoice = require('../models/Invoice');
const ewayService = require('../services/ewayService');

const DEFAULT_PRODUCT_CATALOG = {
  productTypes: {
    POWDER: { label: 'Dolomite Powder', cgst: 2.5, sgst: 2.5, defaultHsn: '2507', tariffCode: 'EB-MN-2507' },
    BRICKS: { label: 'Bricks', cgst: 9.0, sgst: 9.0, defaultHsn: '6815', tariffCode: 'EB-BR-6815' }
  },
  productVarieties: {
    POWDER: [
      { name: 'Dolomite 80 Mesh', hsn: '2507', defaultRate: '1850', unit: 'TON' },
      { name: 'Dolomite 100 Mesh', hsn: '2507', defaultRate: '2100', unit: 'TON' },
      { name: 'Dolomite 120 Mesh', hsn: '2507', defaultRate: '2400', unit: 'TON' }
    ],
    BRICKS: [
      { name: '1 Feet Brick', hsn: '6815', defaultRate: '10', unit: 'NOS' },
      { name: '4/5 Feet Brick', hsn: '6815', defaultRate: '15', unit: 'NOS' }
    ]
  }
};

async function resolveUniqueInvoiceNo(requestedNo, isEway) {
  const prefix = isEway ? 'EWB-' : 'NB-';
  const existing = await Invoice.findOne({ invoiceNo: requestedNo }).lean();
  if (!existing) return requestedNo;

  const all = await Invoice.find({ invoiceNo: new RegExp(`^${prefix}`, 'i') })
    .select('invoiceNo')
    .lean();

  let maxSeq = 0;
  for (const doc of all) {
    const num = parseInt(String(doc.invoiceNo).replace(/\D/g, ''), 10);
    if (!isNaN(num) && num > maxSeq) maxSeq = num;
  }
  return `${prefix}${String(maxSeq + 1).padStart(3, '0')}`;
}

// Product catalog endpoint for mobile clients
router.get('/products', (req, res) => {
  res.json(DEFAULT_PRODUCT_CATALOG);
});

// Test Sandbox and Government EWB Connection
router.get('/test-auth', async (req, res) => {
  try {
    const sandboxToken = await ewayService.getSandboxToken();
    const ewbSessionToken = await ewayService.getEwbSessionToken();
    res.json({
      success: true,
      message: 'Government E-Way Bill Portal & Sandbox Authentication Successful!',
      sandboxAuthenticated: !!sandboxToken,
      ewbSessionActive: !!ewbSessionToken
    });
  } catch (err) {
    res.status(500).json({
      success: false,
      message: err.message
    });
  }
});

// Get all invoices
router.get('/', async (req, res) => {
  try {
    const invoices = await Invoice.find().sort({ timestamp: -1 });
    res.json(invoices);
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

// Create a new invoice (with optional automatic E-Way Bill generation & collision-safe numbering)
router.post('/', async (req, res) => {
  const { generateEway, ...invoiceData } = req.body;

  try {
    const isEway = !!generateEway || String(invoiceData.invoiceNo || '').toUpperCase().startsWith('EWB-');
    invoiceData.invoiceNo = await resolveUniqueInvoiceNo(invoiceData.invoiceNo, isEway);

    const invoice = new Invoice(invoiceData);

    if (generateEway) {
      const ewbResult = await ewayService.generateEwayBill(invoiceData);
      if (ewbResult.success) {
        invoice.ewbNo = ewbResult.ewbNo;
        invoice.ewbDate = ewbResult.ewbDate;
        invoice.ewbValidUpto = ewbResult.ewbValidUpto;
        invoice.qrCodeData = ewbResult.qrCodeData;
        invoice.ewbStatus = 'GENERATED';
        invoice.rawEwbResponse = ewbResult.rawResponse;
      } else {
        invoice.ewbStatus = 'FAILED';
        invoice.ewbError = ewbResult.error;
        invoice.rawEwbResponse = ewbResult.rawResponse;
      }
    }

    const savedInvoice = await invoice.save();
    res.status(201).json(savedInvoice);
  } catch (err) {
    console.error('Error creating invoice:', err);
    res.status(400).json({ message: err.message });
  }
});

// Generate or Retry E-Way Bill for an existing invoice
router.post('/:id/generate-eway', async (req, res) => {
  try {
    const invoice = await Invoice.findById(req.params.id);
    if (!invoice) {
      return res.status(404).json({ message: 'Invoice not found' });
    }

    const ewbResult = await ewayService.generateEwayBill(invoice);
    if (ewbResult.success) {
      invoice.ewbNo = ewbResult.ewbNo;
      invoice.ewbDate = ewbResult.ewbDate;
      invoice.ewbValidUpto = ewbResult.ewbValidUpto;
      invoice.qrCodeData = ewbResult.qrCodeData;
      invoice.ewbStatus = 'GENERATED';
      invoice.ewbError = undefined;
      invoice.rawEwbResponse = ewbResult.rawResponse;
    } else {
      invoice.ewbStatus = 'FAILED';
      invoice.ewbError = ewbResult.error;
      invoice.rawEwbResponse = ewbResult.rawResponse;
    }

    const updated = await invoice.save();
    res.json(updated);
  } catch (err) {
    console.error('Error generating E-Way Bill for invoice:', err);
    res.status(500).json({ message: err.message });
  }
});

// Delete an invoice
router.delete('/:id', async (req, res) => {
  try {
    await Invoice.findByIdAndDelete(req.params.id);
    res.json({ message: 'Invoice deleted' });
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

module.exports = router;
