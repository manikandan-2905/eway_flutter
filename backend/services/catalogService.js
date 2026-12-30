const AppSettings = require('../models/AppSettings');

const DEFAULT_PRODUCT_TYPES = {
  POWDER: {
    label: 'Dolomite Powder',
    cgst: 2.5,
    sgst: 2.5,
    defaultHsn: '2507',
    tariffCode: 'EB-MN-2507'
  },
  BRICKS: {
    label: 'Bricks',
    cgst: 9.0,
    sgst: 9.0,
    defaultHsn: '6815',
    tariffCode: 'EB-BR-6815'
  }
};

const DEFAULT_PRODUCT_VARIETIES = {
  POWDER: [
    { name: 'Dolomite 80 Mesh', hsn: '2507', defaultRate: '1850', unit: 'TON' },
    { name: 'Dolomite 100 Mesh', hsn: '2507', defaultRate: '2100', unit: 'TON' },
    { name: 'Dolomite 120 Mesh', hsn: '2507', defaultRate: '2400', unit: 'TON' }
  ],
  BRICKS: [
    { name: '1 Feet Brick', hsn: '6815', defaultRate: '10', unit: 'NOS' },
    { name: '4/5 Feet Brick', hsn: '6815', defaultRate: '15', unit: 'NOS' }
  ]
};

function getDefaultCompanyInfo() {
  return {
    name: (process.env.COMPANY_NAME || 'SUBBIAH MINERALS AND CHEMICALS').trim(),
    subTitle: (process.env.COMPANY_SUBTITLE || 'COMMERCIAL & INDUSTRIAL MINERALS').trim(),
    gstin: (process.env.EWB_GSTIN || '').trim(),
    phone: (process.env.COMPANY_PHONE || '').trim(),
    address: (process.env.DISPATCH_ADDR1 || '').trim(),
    dispatchPlace: (process.env.DISPATCH_PLACE || '').trim(),
    pincode: (process.env.DISPATCH_PINCODE || '627201').trim(),
    stateCode: Number(process.env.DISPATCH_STATE_CODE || 33)
  };
}

async function getOrCreateSettings() {
  let doc = await AppSettings.findOne({ key: 'main' });
  if (!doc) {
    doc = await AppSettings.create({
      key: 'main',
      productTypes: DEFAULT_PRODUCT_TYPES,
      productVarieties: DEFAULT_PRODUCT_VARIETIES,
      companyInfo: getDefaultCompanyInfo(),
      updatedAt: Date.now()
    });
  }
  return doc;
}

module.exports = {
  DEFAULT_PRODUCT_TYPES,
  DEFAULT_PRODUCT_VARIETIES,
  getDefaultCompanyInfo,
  getOrCreateSettings
};
