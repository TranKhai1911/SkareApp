const express = require('express');
const { verifyToken } = require('../../middlewares/auth.middleware');
const cartController = require('./cart.controller');

const router = express.Router();

router.use(verifyToken);

router.get('/', cartController.getCart);
router.post('/items', cartController.addItem);
router.put('/items/:productId', cartController.updateItem);
router.delete('/items/:productId', cartController.removeItem);
router.delete('/', cartController.clearCart);

module.exports = router;