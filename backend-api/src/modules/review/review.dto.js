const AppError = require('../../utils/appError');

function parsePositiveId(raw, label = 'ID') {
  const id = Number(raw);
  if (!Number.isInteger(id) || id <= 0) {
    throw new AppError(`${label} không hợp lệ !!!`, 400);
  }
  return id;
}

function parseRatingAndComment(body = {}) {
  const rating = Number(body.rating);
  if (!Number.isInteger(rating) || rating < 1 || rating > 5) {
    throw new AppError('Số sao đánh giá phải từ 1 đến 5 !!!', 400);
  }

  const comment = String(body.comment || '').trim();
  if (comment.length < 5) {
    throw new AppError('Nội dung đánh giá vui lòng nhập ít nhất 5 ký tự !!!', 400);
  }
  if (comment.length > 1000) {
    throw new AppError('Nội dung đánh giá không được vượt quá 1000 ký tự !!!', 400);
  }

  return { rating, comment };
}

function parseCreateReviewDto(body = {}) {
  const productId = parsePositiveId(body.product_id, 'Mã sản phẩm');
  const orderId =
    body.order_id !== undefined && body.order_id !== null && String(body.order_id).trim() !== ''
      ? parsePositiveId(body.order_id, 'Mã đơn hàng')
      : null;

  return {
    productId,
    orderId,
    ...parseRatingAndComment(body),
  };
}

function parseUpdateReviewDto(body = {}) {
  return parseRatingAndComment(body);
}

module.exports = {
  parsePositiveId,
  parseCreateReviewDto,
  parseUpdateReviewDto,
};