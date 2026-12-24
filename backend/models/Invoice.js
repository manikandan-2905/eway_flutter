const mongoose = require('mongoose');

const invoiceSchema = new mongoose.Schema({
  invoiceNo: { type: String, required: true, unique: true, trim: true },
  date: { type: String, required: true },
  dateTime: { type: String },
  shipTo: { type: String, required: true },
  buyerGstin: { type: String },
  buyerAddress: { type: String },
  buyerPincode: { type: String },
  buyerPlace: { type: String },
  buyerStateCode: { type: Number, default: 33 },
  customerPhone: { type: String },

  // Transport details (Part-B of E-Way Bill)
  vehicleNo: { type: String },
  transporterId: { type: String },
  transporterName: { type: String },
  transMode: { type: String, default: '1' }, // 1 = Road
  distanceKm: { type: Number, default: 0 },

  items: [{
    type: { type: String, required: true }, // 'POWDER' | 'BRICKS'
    name: { type: String, required: true },
    hsn: { type: String, default: '2507' },
    qty: { type: Number, required: true },
    unit: { type: String, default: 'TON' },
    rate: { type: Number, required: true },
    cgstRate: { type: Number, default: 2.5 },
    sgstRate: { type: Number, default: 2.5 },
    igstRate: { type: Number, default: 0 }
  }],

  totals: {
    subtotal: { type: Number, required: true },
    cgst: { type: Number, required: true },
    sgst: { type: Number, required: true },
    igst: { type: Number, default: 0 },
    grandTotal: { type: Number, required: true }
  },

  // Government E-Way Bill Official Fields
  ewbNo: { type: String },
  ewbDate: { type: String },
  ewbValidUpto: { type: String },
  ewbStatus: {
    type: String,
    enum: ['NOT_GENERATED', 'GENERATED', 'FAILED', 'CANCELLED'],
    default: 'NOT_GENERATED'
  },
  qrCodeData: { type: String },
  ewbError: { type: String },
  rawEwbResponse: { type: mongoose.Schema.Types.Mixed },

  timestamp: { type: Number, required: true }
});

module.exports = mongoose.model('Invoice', invoiceSchema);