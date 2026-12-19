const express = require('express');
const { verifyToken } = require('../../middlewares/auth.middleware');
const authController = require('./auth.controller');

const router = express.Router();

router.post('/register', authController.register);
router.post('/login', authController.login);
router.get('/me', verifyToken, authController.getMe);
router.post('/forgot-password', authController.forgotPassword);
router.post('/reset-password', authController.resetPassword);
router.put('/change-password', verifyToken, authController.changePassword);
router.put('/profile', verifyToken, authController.updateProfile);
router.post('/google', authController.googleLogin);

module.exports = router;
