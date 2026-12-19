const express = require('express');
const { verifyToken, isAdmin } = require('../../middlewares/auth.middleware');
const statsController = require('./stats.controller');

const router = express.Router();

router.get('/dashboard', verifyToken, isAdmin, statsController.getDashboard);
router.get('/revenue', verifyToken, isAdmin, statsController.getRevenueStats);

module.exports = router;