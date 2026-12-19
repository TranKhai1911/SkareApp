const express = require('express');
const { verifyToken } = require('../../middlewares/auth.middleware');
const { uploadScanImage } = require('../../middlewares/upload.middleware');
const checkinController = require('./checkin.controller');

const router = express.Router();

router.get('/current', verifyToken, checkinController.getCurrent);
router.post('/start', verifyToken, checkinController.startChallenge);
router.post(
  '/daily',
  verifyToken,
  uploadScanImage.fields([
    { name: 'front', maxCount: 1 },
    { name: 'left', maxCount: 1 },
    { name: 'right', maxCount: 1 },
    { name: 'image', maxCount: 1 },
  ]),
  checkinController.submitDailyCheckin
);
router.patch('/tasks/:checkinId', verifyToken, checkinController.updateTasks);
router.post('/summary', verifyToken, checkinController.getSummary);

// Endpoints hỗ trợ demo bảo vệ đồ án
router.post('/demo-lock-19h', verifyToken, checkinController.demoLock19h);
router.post('/demo-seed-30days', verifyToken, checkinController.demoSeed30Days);

module.exports = router;
