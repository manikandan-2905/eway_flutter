const mongoose = require('mongoose');

const adminHistorySchema = new mongoose.Schema({
  action: { type: String, required: true },
  summary: { type: String, required: true },
  details: { type: mongoose.Schema.Types.Mixed },
  dateTime: { type: String, required: true },
  timestamp: { type: Number, required: true }
});

module.exports = mongoose.model('AdminHistory', adminHistorySchema);
