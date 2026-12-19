const express = require('express');
const { verifyToken } = require('../../middlewares/auth.middleware');
const addressController = require('./address.controller');

const router = express.Router();

router.get('/', verifyToken, addressController.getAddresses);
router.post('/', verifyToken, addressController.createAddress);
router.put('/:id/default', verifyToken, addressController.setDefaultAddress);
router.delete('/:id', verifyToken, addressController.deleteAddress);

module.exports = router;
