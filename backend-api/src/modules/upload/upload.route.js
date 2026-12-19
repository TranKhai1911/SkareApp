const express = require('express');
const { verifyToken, isAdmin } = require('../../middlewares/auth.middleware');
const {
  uploadProductImage,
  uploadAvatarImage,
} = require('../../middlewares/upload.middleware');
const uploadController = require('./upload.controller');

const router = express.Router();

router.post(
  '/product-image',
  verifyToken,
  isAdmin,
  uploadProductImage.single('image'),
  uploadController.uploadProductImage
);

router.post(
  '/avatar',
  verifyToken,
  uploadAvatarImage.single('image'),
  uploadController.uploadAvatarImage
);

module.exports = router;
