const pool = require('../../config/db');

// Chỉ tính đơn đặt trực tuyến đã nhận hàng thành công (loại trừ đơn mua tại quầy / POS)
const ELIGIBLE_ONLINE_ORDER_SQL = `
  UPPER(COALESCE(o.status, '')) = 'DELIVERED'
  AND UPPER(COALESCE(o.payment_method, 'COD')) <> 'CASH'
  AND COALESCE(o.address, '') !~* '\\mpos\\M'
  AND LOWER(COALESCE(o.address, '')) NOT LIKE '%tại quầy%'
`;

async function existsProductById(productId, db = pool) {
  const result = await db.query(
    'SELECT product_id FROM product_catalog.products WHERE product_id = $1',
    [productId]
  );
  return result.rows.length > 0;
}

async function findReviewSummaryByProductId(productId, db = pool) {
  const result = await db.query(
    `SELECT
       COUNT(*)::int AS review_count,
       COALESCE(ROUND(AVG(rating)::numeric, 1), 0)::float AS avg_rating,
       COUNT(*) FILTER (WHERE rating = 5)::int AS star_5,
       COUNT(*) FILTER (WHERE rating = 4)::int AS star_4,
       COUNT(*) FILTER (WHERE rating = 3)::int AS star_3,
       COUNT(*) FILTER (WHERE rating = 2)::int AS star_2,
       COUNT(*) FILTER (WHERE rating = 1)::int AS star_1
     FROM product_catalog.product_reviews
     WHERE product_id = $1`,
    [productId]
  );
  return result.rows[0];
}

async function findReviewsByProductId(productId, db = pool) {
  const result = await db.query(
    `SELECT
       r.review_id,
       r.product_id,
       r.user_id,
       r.order_id,
       r.rating,
       r.comment,
       r.skin_type_snapshot,
       r.created_at,
       r.updated_at,
       u.full_name AS customer_name,
       u.avatar AS customer_avatar
     FROM product_catalog.product_reviews r
     LEFT JOIN users_management.users u ON r.user_id = u.user_id
     WHERE r.product_id = $1
     ORDER BY r.created_at DESC, r.review_id DESC`,
    [productId]
  );
  return result.rows;
}

async function findEligibleDeliveredOrders({ userId, productId }, db = pool) {
  const result = await db.query(
    `SELECT DISTINCT
       o.order_id,
       o.created_at,
       r.review_id,
       r.rating AS review_rating,
       r.comment AS review_comment,
       r.created_at AS reviewed_at,
       r.updated_at AS review_updated_at
     FROM sales_management.orders o
     JOIN sales_management.order_items oi ON o.order_id = oi.order_id
     LEFT JOIN product_catalog.product_reviews r
       ON r.order_id = o.order_id
      AND r.product_id = $2
      AND r.user_id = $1
     WHERE o.user_id = $1
       AND oi.product_id = $2
       AND ${ELIGIBLE_ONLINE_ORDER_SQL}
     ORDER BY o.created_at DESC, o.order_id DESC`,
    [userId, productId]
  );
  return result.rows;
}

async function findEligibleOrderById({ orderId, userId, productId }, db = pool) {
  const result = await db.query(
    `SELECT
       o.order_id,
       r.review_id
     FROM sales_management.orders o
     JOIN sales_management.order_items oi ON o.order_id = oi.order_id
     LEFT JOIN product_catalog.product_reviews r
       ON r.order_id = o.order_id
      AND r.product_id = $3
      AND r.user_id = $2
     WHERE o.order_id = $1
       AND o.user_id = $2
       AND oi.product_id = $3
       AND ${ELIGIBLE_ONLINE_ORDER_SQL}
     LIMIT 1`,
    [orderId, userId, productId]
  );
  return result.rows[0] || null;
}

async function findLatestSkinTypeByUserId(userId, db = pool) {
  const result = await db.query(
    `SELECT skin_type
     FROM ai_analysis.skin_analysis_history
     WHERE user_id = $1
     ORDER BY analyzed_at DESC
     LIMIT 1`,
    [userId]
  );
  return result.rows[0]?.skin_type || null;
}

async function findReviewById(reviewId, db = pool) {
  const result = await db.query(
    `SELECT *
     FROM product_catalog.product_reviews
     WHERE review_id = $1`,
    [reviewId]
  );
  return result.rows[0] || null;
}

async function createReview(
  { productId, userId, orderId, rating, comment, skinTypeSnapshot },
  db = pool
) {
  const result = await db.query(
    `INSERT INTO product_catalog.product_reviews
       (product_id, user_id, order_id, rating, comment, skin_type_snapshot, created_at, updated_at)
     VALUES ($1, $2, $3, $4, $5, $6, NOW(), NOW())
     RETURNING *`,
    [productId, userId, orderId, rating, comment, skinTypeSnapshot]
  );
  return result.rows[0];
}

async function updateReviewById(reviewId, { rating, comment }, db = pool) {
  const result = await db.query(
    `UPDATE product_catalog.product_reviews
     SET rating = $1,
         comment = $2,
         updated_at = NOW()
     WHERE review_id = $3
     RETURNING *`,
    [rating, comment, reviewId]
  );
  return result.rows[0] || null;
}

async function deleteReviewById(reviewId, db = pool) {
  const result = await db.query(
    `DELETE FROM product_catalog.product_reviews
     WHERE review_id = $1
     RETURNING review_id`,
    [reviewId]
  );
  return result.rows[0] || null;
}

module.exports = {
  existsProductById,
  findReviewSummaryByProductId,
  findReviewsByProductId,
  findEligibleDeliveredOrders,
  findEligibleOrderById,
  findLatestSkinTypeByUserId,
  findReviewById,
  createReview,
  updateReviewById,
  deleteReviewById,
};