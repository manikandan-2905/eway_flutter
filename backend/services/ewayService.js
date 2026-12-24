const axios = require('axios');

// In-memory token caching
let sandboxAuthToken = null;
let sandboxAuthTokenExpiry = 0;

let ewbSessionToken = null;
let ewbSessionExpiry = 0;

const BASE_URL = process.env.SANDBOX_BASE_URL || 'https://api.sandbox.co.in';

/**
 * Step 1: Authenticate with Sandbox platform to get Sandbox JWT access token
 */
async function getSandboxToken() {
  const now = Date.now();
  if (sandboxAuthToken && now < sandboxAuthTokenExpiry) {
    return sandboxAuthToken;
  }

  const apiKey = process.env.SANDBOX_API_KEY;
  const apiSecret = process.env.SANDBOX_API_SECRET;
  const apiVersion = process.env.SANDBOX_API_VERSION || '1.0.0';

  if (!apiKey || !apiSecret) {
    throw new Error('Sandbox API Key or Secret is missing in environment variables');
  }

  try {
    const res = await axios.post(
      `${BASE_URL}/authenticate`,
      {},
      {
        headers: {
          accept: 'application/json',
          'x-api-key': apiKey,
          'x-api-secret': apiSecret,
          'x-api-version': apiVersion
        }
      }
    );

    const token = res.data?.data?.access_token || res.data?.access_token;
    if (!token) {
      throw new Error(`Failed to extract access_token from Sandbox response: ${JSON.stringify(res.data)}`);
    }

    sandboxAuthToken = token;
    // Cache for 23 hours (token lasts 24h)
    sandboxAuthTokenExpiry = now + 23 * 60 * 60 * 1000;
    return sandboxAuthToken;
  } catch (err) {
    const errorMsg = err.response?.data?.message || err.response?.data?.error || err.message;
    console.error('Error in getSandboxToken:', errorMsg);
    throw new Error(`Sandbox Platform Auth Error: ${errorMsg}`);
  }
}

/**
 * Step 2: Authenticate with E-Way Bill portal using GSP sub-user credentials
 */
async function getEwbSessionToken() {
  const now = Date.now();
  if (ewbSessionToken && now < ewbSessionExpiry) {
    return ewbSessionToken;
  }

  const jwtToken = await getSandboxToken();
  const apiKey = process.env.SANDBOX_API_KEY;
  const gstin = process.env.EWB_GSTIN;
  const username = process.env.EWB_USERNAME;
  const password = process.env.EWB_PASSWORD;

  if (!username || !password || !gstin) {
    throw new Error('EWB_USERNAME, EWB_PASSWORD or EWB_GSTIN is missing in environment variables');
  }

  try {
    const res = await axios.post(
      `${BASE_URL}/gst/compliance/e-way-bill/tax-payer/authenticate`,
      {
        username,
        password,
        gstin
      },
      {
        headers: {
          authorization: jwtToken, // No 'Bearer' prefix required by Sandbox
          'x-api-key': apiKey,
          'x-source': 'primary',
          'Content-Type': 'application/json'
        }
      }
    );

    const sessionToken =
      res.data?.data?.auth_token ||
      res.data?.data?.access_token ||
      res.data?.data?.token ||
      res.data?.access_token;

    if (!sessionToken) {
      throw new Error(`Failed to obtain EWB session token: ${JSON.stringify(res.data)}`);
    }

    ewbSessionToken = sessionToken;
    // Cache for 5 hours (session lasts ~6 hours)
    ewbSessionExpiry = now + 5 * 60 * 60 * 1000;
    return ewbSessionToken;
  } catch (err) {
    const errorMsg = err.response?.data?.message || err.response?.data?.error || err.message;
    console.error('Error in getEwbSessionToken:', errorMsg);
    throw new Error(`E-Way Bill Session Auth Error: ${errorMsg}`);
  }
}

/**
 * Formats a Date object or date string into DD/MM/YYYY for the NIC schema
 */
function formatDateToDDMMYYYY(dateInput) {
  if (!dateInput) {
    const now = new Date();
    const d = String(now.getDate()).padStart(2, '0');
    const m = String(now.getMonth() + 1).padStart(2, '0');
    const y = now.getFullYear();
    return `${d}/${m}/${y}`;
  }

  // If already DD/MM/YYYY
  if (/^\d{2}\/\d{2}\/\d{4}$/.test(dateInput)) return dateInput;

  // If YYYY-MM-DD
  if (/^\d{4}-\d{2}-\d{2}$/.test(dateInput)) {
    const [y, m, d] = dateInput.split('-');
    return `${d}/${m}/${y}`;
  }

  const dt = new Date(dateInput);
  if (isNaN(dt.getTime())) {
    const now = new Date();
    return `${String(now.getDate()).padStart(2, '0')}/${String(now.getMonth() + 1).padStart(2, '0')}/${now.getFullYear()}`;
  }
  return `${String(dt.getDate()).padStart(2, '0')}/${String(dt.getMonth() + 1).padStart(2, '0')}/${dt.getFullYear()}`;
}

/**
 * Step 3: Generate E-Way Bill on Government Portal via Sandbox
 */
async function generateEwayBill(invoice) {
  const ewbToken = await getEwbSessionToken();
  const apiKey = process.env.SANDBOX_API_KEY;

  const supplierGstin = (process.env.EWB_GSTIN || '').trim();
  const companyName = (process.env.COMPANY_NAME || '').trim();
  const dispatchAddr1 = (process.env.DISPATCH_ADDR1 || '').trim();
  const dispatchAddr2 = (process.env.DISPATCH_ADDR2 || '').trim();
  const dispatchPincode = Number(process.env.DISPATCH_PINCODE);
  const dispatchStateCode = Number(process.env.DISPATCH_STATE_CODE);
  const dispatchPlace = (process.env.DISPATCH_PLACE || '').trim();

  if (!supplierGstin || !companyName || !dispatchAddr1 || !dispatchPlace || !dispatchPincode || !dispatchStateCode) {
    throw new Error('Supplier/Dispatch configuration missing in backend environment variables.');
  }

  // Buyer details
  const buyerGstin = (invoice.buyerGstin && invoice.buyerGstin.trim().length === 15)
    ? invoice.buyerGstin.trim().toUpperCase()
    : 'URP'; // Unregistered Person

  const toPincode = invoice.buyerPincode && !isNaN(invoice.buyerPincode)
    ? Number(invoice.buyerPincode)
    : dispatchPincode;

  // Derive buyer state code from 15-digit GSTIN prefix if available, else fall back to invoice/dispatch state
  const gstinStatePrefix = buyerGstin !== 'URP' ? Number(buyerGstin.slice(0, 2)) : NaN;
  const toStateCode = !isNaN(gstinStatePrefix) && gstinStatePrefix > 0
    ? gstinStatePrefix
    : (invoice.buyerStateCode ? Number(invoice.buyerStateCode) : dispatchStateCode);
  const isInterState = toStateCode !== dispatchStateCode;

  // Prepare Item List for Government Payload
  const itemList = (invoice.items || []).map((item, idx) => {
    const isBricks = (item.type || '').toUpperCase() === 'BRICKS';
    const defaultHsn = isBricks ? 6815 : 2507;
    const defaultTaxRate = isBricks ? 9.0 : 2.5;
    const hsnCode = Number(String(item.hsn || defaultHsn).replace(/\D/g, '').slice(0, 8)) || defaultHsn;
    const taxableAmount = Math.round(Number(item.qty || 1) * Number(item.rate || 0) * 100) / 100;

    let cgstRate = 0;
    let sgstRate = 0;
    let igstRate = 0;

    const resolvedCgst = Number(item.cgstRate !== undefined && item.cgstRate !== null ? item.cgstRate : defaultTaxRate);
    const resolvedSgst = Number(item.sgstRate !== undefined && item.sgstRate !== null ? item.sgstRate : defaultTaxRate);
    const resolvedIgst = Number(item.igstRate !== undefined && item.igstRate !== null ? item.igstRate : (resolvedCgst + resolvedSgst));

    if (isInterState) {
      igstRate = resolvedIgst;
    } else {
      cgstRate = resolvedCgst;
      sgstRate = resolvedSgst;
    }

    return {
      itemNo: idx + 1,
      productName: item.name || 'Mineral Goods',
      productDesc: item.name || 'Mineral Goods',
      hsnCode: hsnCode,
      quantity: Number(item.qty || 1),
      qtyUnit: item.unit || 'TON',
      cgstRate: cgstRate,
      sgstRate: sgstRate,
      igstRate: igstRate,
      cessRate: 0,
      taxableAmount: taxableAmount
    };
  });

  const formattedDate = formatDateToDDMMYYYY(invoice.date);
  const cleanVehicleNo = (invoice.vehicleNo || '').replace(/\s+/g, '').toUpperCase();

  const payload = {
    supplyType: 'O', // Outward
    subSupplyType: '1', // Supply
    docType: 'INV', // Tax Invoice
    docNo: String(invoice.invoiceNo || 'INV-001'),
    docDate: formattedDate,
    transactionType: 1,

    // Consignor (Supplier)
    fromGstin: supplierGstin,
    fromTrdName: companyName,
    fromAddr1: dispatchAddr1,
    fromAddr2: dispatchAddr2 || dispatchPlace,
    fromPlace: dispatchPlace,
    fromPincode: dispatchPincode,
    fromStateCode: dispatchStateCode,
    actFromStateCode: dispatchStateCode,

    // Consignee (Buyer)
    toGstin: buyerGstin,
    toTrdName: invoice.shipTo || 'Customer',
    toAddr1: invoice.buyerAddress || invoice.shipTo || 'Tamil Nadu',
    toAddr2: invoice.buyerPlace || 'Tamil Nadu',
    toPlace: invoice.buyerPlace || 'Tamil Nadu',
    toPincode: toPincode,
    toStateCode: toStateCode,
    actToStateCode: toStateCode,

    // Tax Totals
    totalValue: Number(invoice.totals?.subtotal || 0),
    cgstValue: isInterState ? 0 : Number(invoice.totals?.cgst || 0),
    sgstValue: isInterState ? 0 : Number(invoice.totals?.sgst || 0),
    igstValue: isInterState ? Number(invoice.totals?.igst || (invoice.totals?.cgst || 0) + (invoice.totals?.sgst || 0)) : 0,
    cessValue: 0,
    totInvValue: Number(invoice.totals?.grandTotal || 0),

    // Transport (Part-B)
    transMode: String(invoice.transMode || '1'), // 1 = Road
    transDistance: String(invoice.distanceKm || 20),
    vehicleNo: cleanVehicleNo,
    vehicleType: 'R', // Regular
    itemList: itemList
  };

  if (invoice.transporterId && invoice.transporterId.trim()) {
    payload.transporterId = invoice.transporterId.trim();
  }

  try {
    const res = await axios.post(
      `${BASE_URL}/gst/compliance/e-way-bill/consignor/bill`,
      payload,
      {
        headers: {
          authorization: ewbToken,
          'x-api-key': apiKey,
          'x-api-version': process.env.SANDBOX_API_VERSION || '1.0.0',
          'x-source': 'primary',
          'Content-Type': 'application/json'
        }
      }
    );

function formatNicQrDateTime(dateStr) {
  if (!dateStr) return '';
  const match = dateStr.match(/^(\d{2})\/(\d{2})\/(\d{4})(.*)$/);
  if (match) {
    const [, d, m, y, rest] = match;
    return `${m}/${d}/${y}${rest}`;
  }
  return dateStr;
}

    const data = res.data?.data?.data || res.data?.data || res.data;
    const ewbNumber = String(data.ewayBillNo || data.ewbNo || data.ewayBillNumber || '');
    const ewbDateTime = data.ewayBillDate || data.ewbDate || formattedDate;
    const nicStandardQr = `${ewbNumber}/${supplierGstin}/${formatNicQrDateTime(ewbDateTime)}`;

    return {
      success: true,
      ewbNo: ewbNumber,
      ewbDate: ewbDateTime,
      ewbValidUpto: data.validUpto || data.ewbValidUpto,
      qrCodeData: data.signedQRCode || data.qrCode || data.qrData || nicStandardQr,
      rawResponse: data
    };
  } catch (err) {
    const errorDetails = err.response?.data?.message || err.response?.data?.error || err.message;
    console.error('Error generating E-Way Bill on Sandbox:', errorDetails, err.response?.data);
    return {
      success: false,
      error: typeof errorDetails === 'object' ? JSON.stringify(errorDetails) : errorDetails,
      rawResponse: err.response?.data
    };
  }
}

module.exports = {
  getSandboxToken,
  getEwbSessionToken,
  generateEwayBill
};
