const path = require('path');
require('dotenv').config();

module.exports = {
  PORT: process.env.PORT || 1911,
  DATABASE_URL: process.env.DATABASE_URL,
  JWT_SECRET: process.env.JWT_SECRET,
  AI_SERVICE_URL: process.env.AI_SERVICE_URL || 'http://127.0.0.1:8000',
  SMTP_USER: process.env.SMTP_USER,
  SMTP_PASS: process.env.SMTP_PASS,
  UPLOADS_DIR: path.resolve(__dirname, '..', '..', 'uploads'),
  SEPAY_WEBHOOK_API_KEY: (process.env.SEPAY_WEBHOOK_API_KEY || '').trim(),
  SEPAY_BANK_CODE: (process.env.SEPAY_BANK_CODE || 'MBBank').trim(),
  SEPAY_BANK_NAME: (process.env.SEPAY_BANK_NAME || 'MB Bank (Quân Đội)').trim(),
  SEPAY_ACCOUNT_NUMBER: (process.env.SEPAY_ACCOUNT_NUMBER || '888819112026').trim(),
  SEPAY_ACCOUNT_NAME: (process.env.SEPAY_ACCOUNT_NAME || 'SKARE MEDICAL COSMETICS').trim(),
  GOOGLE_CLIENT_ID: (process.env.GOOGLE_CLIENT_ID || '1052432332889-tscif3m6s5ra4ga10mf8mqt6o89dj5c2.apps.googleusercontent.com').trim(),
};
