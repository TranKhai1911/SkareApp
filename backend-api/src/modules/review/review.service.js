const AppError = require('../../utils/appError');
const reviewDto = require('./review.dto');
const reviewModel = require('./review.model');

async function getProductReviews(rawProductId) {
  const productId = reviewDto.parsePositiveId(rawProductId, 'Mã sản phẩm');
  const [summary, reviews] = await Promise.all([
    reviewModel.findReviewSummaryByProductId(productId),
    reviewModel.findReviewsByProductId(productId),
  ]);

  return {
    success: true,
    product_id: productId,
    avg_rating: Number(summary.avg_rating || 0),
    review_count: Number(summary.review_count || 0),
    rating_breakdown: {
      5: Number(summary.star_5 || 0),
      4: Number(summary.star_4 || 0),
      3: Number(summary.star_3 || 0),
      2: Number(summary.star_2 || 0),
      1: Number(summary.star_1 || 0),
    },
    reviews: reviews.map((r) => ({
      review_id: r.review_id,
      product_id: r.product_id,
      user_id: r.user_id,
      order_id: r.order_id,
      rating: Number(r.rating),
      comment: r.comment,
      skin_type_snapshot: r.skin_type_snapshot || null,
      customer_name: r.customer_name || 'Khách hàng Skare',
      customer_avatar: r.customer_avatar || null,
      is_verified_purchase: true,
      created_at: r.created_at,
      updated_at: r.updated_at,
    })),
  };
}

async function getReviewEligibility(userId, rawProductId) {
  const productId = reviewDto.parsePositiveId(rawProductId, 'Mã sản phẩm');
  const orders = await reviewModel.findEligibleDeliveredOrders({ userId, productId });

  const eligibleOrders = orders
    .filter((o) => !o.review_id)
    .map((o) => ({ order_id: o.order_id, created_at: o.created_at }));

  const existingReviews = orders
    .filter((o) => Boolean(o.review_id))
    .map((o) => ({
      review_id: o.review_id,
      order_id: o.order_id,
      rating: Number(o.review_rating),
      comment: o.review_comment,
      created_at: o.reviewed_at,
      updated_at: o.review_updated_at,
    }));

  return {
    success: true,
    product_id: productId,
    can_review: eligibleOrders.length > 0,
    has_delivered_online_order: orders.length > 0,
    eligible_orders: eligibleOrders,
    existing_reviews: existingReviews,
  };
}

async function createReview(userId, body = {}) {
  const dto = reviewDto.parseCreateReviewDto(body);
  const exists = await reviewModel.existsProductById(dto.productId);
  if (!exists) {
    throw new AppError('Không tìm thấy sản phẩm !!!', 404);
  }

  let targetOrderId = dto.orderId;
  if (targetOrderId) {
    const order = await reviewModel.findEligibleOrderById({
      orderId: targetOrderId,
      userId,
      productId: dto.productId,
    });
    if (!order) {
      throw new AppError(
        'Chỉ khách hàng đã đặt hàng trực tuyến và nhận hàng thành công mới có thể đánh giá sản phẩm này !!!',
        403
      );
    }
    if (order.review_id) {
      throw new AppError('Quý khách đã đánh giá sản phẩm cho đơn hàng này rồi !!!', 409);
    }
  } else {
    const orders = await reviewModel.findEligibleDeliveredOrders({
      userId,
      productId: dto.productId,
    });
    const unreviewed = orders.find((o) => !o.review_id);
    if (!unreviewed) {
      if (orders.length > 0) {
        throw new AppError('Quý khách đã đánh giá sản phẩm này cho tất cả đơn đã nhận !!!', 409);
      }
      throw new AppError(
        'Chỉ khách hàng đã đặt hàng trực tuyến và nhận hàng thành công mới có thể đánh giá sản phẩm này !!!',
        403
      );
    }
    targetOrderId = unreviewed.order_id;
  }

  const skinTypeSnapshot = await reviewModel.findLatestSkinTypeByUserId(userId);
  try {
    const created = await reviewModel.createReview({
      productId: dto.productId,
      userId,
      orderId: targetOrderId,
      rating: dto.rating,
      comment: dto.comment,
      skinTypeSnapshot,
    });
    return {
      success: true,
      message: 'Cảm ơn quý khách đã gửi đánh giá sản phẩm !!!',
      review: created,
    };
  } catch (error) {
    if (error.code === '23505') {
      throw new AppError('Quý khách đã đánh giá sản phẩm cho đơn hàng này rồi !!!', 409);
    }
    throw error;
  }
}

async function updateReview(rawReviewId, userId, body = {}) {
  const reviewId = reviewDto.parsePositiveId(rawReviewId, 'Mã đánh giá');
  const existing = await reviewModel.findReviewById(reviewId);
  if (!existing) {
    throw new AppError('Không tìm thấy đánh giá !!!', 404);
  }
  if (String(existing.user_id) !== String(userId)) {
    throw new AppError('Bạn không có quyền chỉnh sửa đánh giá của người khác !!!', 403);
  }

  const dto = reviewDto.parseUpdateReviewDto(body);
  const updated = await reviewModel.updateReviewById(reviewId, dto);
  return {
    success: true,
    message: 'Cập nhật đánh giá thành công !!!',
    review: updated,
  };
}

async function deleteReview(rawReviewId, currentUser = {}) {
  const reviewId = reviewDto.parsePositiveId(rawReviewId, 'Mã đánh giá');
  const existing = await reviewModel.findReviewById(reviewId);
  if (!existing) {
    throw new AppError('Không tìm thấy đánh giá !!!', 404);
  }
  const isOwner = String(existing.user_id) === String(currentUser.user_id);
  const isUserAdmin = String(currentUser.role || '').toUpperCase() === 'ADMIN';
  if (!isOwner && !isUserAdmin) {
    throw new AppError('Bạn không có quyền xóa đánh giá này !!!', 403);
  }

  await reviewModel.deleteReviewById(reviewId);
  return {
    success: true,
    message: 'Đã xóa đánh giá thành công !!!',
  };
}

module.exports = {
  getProductReviews,
  getReviewEligibility,
  createReview,
  updateReview,
  deleteReview,
};