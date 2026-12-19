const express = require('express');
const { verifyToken } = require('../../middlewares/auth.middleware');
const voucherController = require('./voucher.controller');

const router = express.Router();

router.get('/available', verifyToken, voucherController.getAvailableVouchers);
router.post('/validate', verifyToken, voucherController.validateVoucher);

module.exports = router;