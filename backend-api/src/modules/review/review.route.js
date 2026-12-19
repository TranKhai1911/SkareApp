const express = require('express');
const { verifyToken } = require('../../middlewares/auth.middleware');
const reviewController = require('./review.controller');

const router = express.Router();

router.get('/product/:productId', reviewController.getProductReviews);
router.get('/product/:productId/eligibility', verifyToken, reviewController.getReviewEligibility);
router.post('/', verifyToken, reviewController.createReview);
router.put('/:reviewId', verifyToken, reviewController.updateReview);
router.delete('/:reviewId', verifyToken, reviewController.deleteReview);

module.exports = router;