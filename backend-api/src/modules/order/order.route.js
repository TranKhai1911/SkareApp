const express = require('express');
const { verifyToken, isAdmin } = require('../../middlewares/auth.middleware');
const orderController = require('./order.controller');

const router = express.Router();

router.post('/', verifyToken, orderController.createOrder);
router.get('/', verifyToken, orderController.getOrders);
router.get('/sepay-config', verifyToken, orderController.getSepayConfig);
router.post('/vietqr-webhook', orderController.vietqrWebhook);
router.put('/:id/cancel', verifyToken, orderController.cancelOrder);
router.put('/:id/confirm-received', verifyToken, orderController.confirmOrderReceived);
router.get('/:id/payment-status', verifyToken, orderController.getPaymentStatus);
router.put('/:id/status', verifyToken, isAdmin, orderController.updateOrderStatus);

module.exports = router;
