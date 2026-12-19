const express = require('express');
const { verifyToken, isAdmin } = require('../../middlewares/auth.middleware');
const voucherController = require('./voucher.controller');

const router = express.Router();

// Client / POS
router.get('/available', verifyToken, voucherController.getAvailableVouchers);
router.post('/validate', verifyToken, voucherController.validateVoucher);

// Admin CRUD
router.get('/admin', verifyToken, isAdmin, voucherController.getAdminVouchers);
router.post('/admin', verifyToken, isAdmin, voucherController.createAdminVoucher);
router.put('/admin/:id', verifyToken, isAdmin, voucherController.updateAdminVoucher);
router.patch('/admin/:id/toggle', verifyToken, isAdmin, voucherController.toggleAdminVoucher);
router.delete('/admin/:id', verifyToken, isAdmin, voucherController.deleteAdminVoucher);

module.exports = router;