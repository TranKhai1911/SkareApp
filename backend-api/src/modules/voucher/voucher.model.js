const pool = require('../../config/db');

async function findActiveVouchersForUser(userId, db = pool) {
  const result = await db.query(
    `SELECT
       v.voucher_id,
       v.code,
       v.title,
       v.description,
       v.discount_type,
       v.discount_value,
       v.max_discount_amount,
       v.min_order_amount,
       v.usage_limit,
       v.used_count,
       v.per_user_limit,
       v.starts_at,
       v.ends_at,
       COALESCE(vu.user_used_count, 0)::int AS user_used_count
     FROM sales_management.vouchers v
     LEFT JOIN (
       SELECT voucher_id, COUNT(*)::int AS user_used_count
       FROM sales_management.voucher_usages
       WHERE user_id = $1 AND status = 'USED'
       GROUP BY voucher_id
     ) vu ON vu.voucher_id = v.voucher_id
     WHERE v.is_active = TRUE
       AND v.starts_at <= NOW()
       AND (v.ends_at IS NULL OR v.ends_at > NOW())
     ORDER BY v.min_order_amount ASC, v.voucher_id ASC`,
    [userId]
  );
  return result.rows;
}

async function findVoucherByCode(code, db = pool) {
  const result = await db.query(
    `SELECT *
     FROM sales_management.vouchers
     WHERE code = $1`,
    [code]
  );
  return result.rows[0] || null;
}

async function findVoucherByCodeForUpdate(code, db = pool) {
  const result = await db.query(
    `SELECT *
     FROM sales_management.vouchers
     WHERE code = $1
     FOR UPDATE`,
    [code]
  );
  return result.rows[0] || null;
}

async function countUserVoucherUsage(voucherId, userId, db = pool) {
  const result = await db.query(
    `SELECT COUNT(*)::int AS total
     FROM sales_management.voucher_usages
     WHERE voucher_id = $1
       AND user_id = $2
       AND status = 'USED'`,
    [voucherId, userId]
  );
  return result.rows[0].total;
}

async function incrementVoucherUsedCount(voucherId, db = pool) {
  const result = await db.query(
    `UPDATE sales_management.vouchers
     SET used_count = used_count + 1,
         updated_at = NOW()
     WHERE voucher_id = $1
       AND (usage_limit IS NULL OR used_count < usage_limit)
     RETURNING voucher_id, used_count`,
    [voucherId]
  );
  return result.rows[0] || null;
}

async function createVoucherUsage({ voucherId, userId, orderId, discountAmount }, db = pool) {
  const result = await db.query(
    `INSERT INTO sales_management.voucher_usages
       (voucher_id, user_id, order_id, discount_amount, status)
     VALUES ($1, $2, $3, $4, 'USED')
     RETURNING *`,
    [voucherId, userId, orderId, discountAmount]
  );
  return result.rows[0];
}

async function refundVoucherUsageByOrderId(orderId, db = pool) {
  const refunded = await db.query(
    `UPDATE sales_management.voucher_usages
     SET status = 'REFUNDED'
     WHERE order_id = $1
       AND status = 'USED'
     RETURNING voucher_id`,
    [orderId]
  );

  if (refunded.rows.length > 0) {
    await db.query(
      `UPDATE sales_management.vouchers
       SET used_count = GREATEST(used_count - 1, 0),
           updated_at = NOW()
       WHERE voucher_id = $1`,
      [refunded.rows[0].voucher_id]
    );
    return true;
  }

  return false;
}

async function findProductsByIds(productIds, db = pool) {
  const result = await db.query(
    `SELECT product_id, name, price, stock
     FROM product_catalog.products
     WHERE product_id = ANY($1::int[])`,
    [productIds]
  );
  return result.rows;
}

module.exports = {
  findActiveVouchersForUser,
  findVoucherByCode,
  findVoucherByCodeForUpdate,
  countUserVoucherUsage,
  incrementVoucherUsedCount,
  createVoucherUsage,
  refundVoucherUsageByOrderId,
  findProductsByIds,
};