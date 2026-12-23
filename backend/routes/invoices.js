const express = require('express');
const router = express.Router();
const Invoice = require('../models/Invoice');
const ewayService = require('../services/ewayService');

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

// Create a new invoice (with optional automatic E-Way Bill generation)
router.post('/', async (req, res) => {
  const { generateEway, ...invoiceData } = req.body;
  const invoice = new Invoice(invoiceData);

  try {
    if (generateEway) {
      // Call Government API via Sandbox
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