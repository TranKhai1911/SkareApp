const express = require('express');
const { optionalAuth } = require('../../middlewares/auth.middleware');
const { uploadScanImage } = require('../../middlewares/upload.middleware');
const aiController = require('./ai.controller');

const router = express.Router();

router.post(
  '/analyze',
  optionalAuth,
  uploadScanImage.single('image'),
  aiController.analyzeSkin
);

router.post(
  '/analyze-multiview',
  optionalAuth,
  uploadScanImage.fields([
    { name: 'front', maxCount: 1 },
    { name: 'left', maxCount: 1 },
    { name: 'right', maxCount: 1 },
  ]),
  aiController.analyzeSkinMultiview
);

router.get('/history', optionalAuth, aiController.getHistory);

module.exports = router;
