const mongoose = require('mongoose');

const appSettingsSchema = new mongoose.Schema({
  key: { type: String, required: true, unique: true, default: 'main' },
  productTypes: { type: mongoose.Schema.Types.Mixed, required: true },
  productVarieties: { type: mongoose.Schema.Types.Mixed, required: true },
  companyInfo: { type: mongoose.Schema.Types.Mixed, required: true },
  updatedAt: { type: Number, default: Date.now }
});

module.exports = mongoose.model('AppSettings', appSettingsSchema);
