const crypto = require('crypto');
const express = require('express');
const router = express.Router();
const AdminHistory = require('../models/AdminHistory');
const { getOrCreateSettings } = require('../services/catalogService');

function verifyAdminPinValue(providedPin) {
  const configuredPin = (process.env.ADMIN_PANEL_PIN || '').trim();
  if (!configuredPin) {
    return { ok: false, status: 500, message: 'ADMIN_PANEL_PIN is not configured on server.' };
  }
  const provided = String(providedPin || '').trim();
  if (!provided) {
    return { ok: false, status: 401, message: 'Admin PIN is required.' };
  }
  const a = Buffer.from(provided, 'utf8');
  const b = Buffer.from(configuredPin, 'utf8');
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
    return { ok: false, status: 403, message: 'Invalid Admin PIN.' };
  }
  return { ok: true };
}

router.post('/verify-pin', (req, res) => {
  const check = verifyAdminPinValue(req.body?.pin);
  if (!check.ok) {
    return res.status(check.status).json({ success: false, message: check.message });
  }
  return res.json({ success: true });
});

router.get('/config', async (req, res) => {
  try {
    const settings = await getOrCreateSettings();
    res.json({
      productTypes: settings.productTypes,
      productVarieties: settings.productVarieties,
      companyInfo: settings.companyInfo,
      updatedAt: settings.updatedAt
    });
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

router.put('/config', async (req, res) => {
  const check = verifyAdminPinValue(req.body?.pin);
  if (!check.ok) {
    return res.status(check.status).json({ message: check.message });
  }

  try {
    const settings = await getOrCreateSettings();
    const {
      productTypes,
      productVarieties,
      companyInfo,
      action = 'UPDATE_CONFIG',
      summary = 'Updated application configuration',
      details = {}
    } = req.body;

    if (productTypes && typeof productTypes === 'object') {
      settings.productTypes = productTypes;
      settings.markModified('productTypes');
    }
    if (productVarieties && typeof productVarieties === 'object') {
      settings.productVarieties = productVarieties;
      settings.markModified('productVarieties');
    }
    if (companyInfo && typeof companyInfo === 'object') {
      settings.companyInfo = companyInfo;
      settings.markModified('companyInfo');
    }

    const now = Date.now();
    settings.updatedAt = now;
    await settings.save();

    await AdminHistory.create({
      action: String(action),
      summary: String(summary),
      details,
      dateTime: new Date(now).toLocaleString('en-IN', {
        timeZone: 'Asia/Kolkata',
        day: '2-digit',
        month: '2-digit',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
        hour12: true
      }),
      timestamp: now
    });

    res.json({
      productTypes: settings.productTypes,
      productVarieties: settings.productVarieties,
      companyInfo: settings.companyInfo,
      updatedAt: settings.updatedAt
    });
  } catch (err) {
    res.status(400).json({ message: err.message });
  }
});

router.get('/history', async (req, res) => {
  try {
    const history = await AdminHistory.find().sort({ timestamp: -1 }).limit(100);
    res.json(history);
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

module.exports = router;
