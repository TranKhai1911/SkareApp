const reviewService = require('./review.service');

async function getProductReviews(req, res, next) {
  try {
    const result = await reviewService.getProductReviews(req.params.productId);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function getReviewEligibility(req, res, next) {
  try {
    const result = await reviewService.getReviewEligibility(
      req.user.user_id,
      req.params.productId
    );
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function createReview(req, res, next) {
  try {
    const result = await reviewService.createReview(req.user.user_id, req.body);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

async function updateReview(req, res, next) {
  try {
    const result = await reviewService.updateReview(
      req.params.reviewId,
      req.user.user_id,
      req.body
    );
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function deleteReview(req, res, next) {
  try {
    const result = await reviewService.deleteReview(req.params.reviewId, req.user);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  getProductReviews,
  getReviewEligibility,
  createReview,
  updateReview,
  deleteReview,
};