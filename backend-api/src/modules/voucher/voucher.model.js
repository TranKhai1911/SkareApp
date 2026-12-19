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

// --- Admin CRUD ---
async function findAllVouchersForAdmin({ search = null, status = 'all' } = {}, db = pool) {
  const values = [];
  const conditions = [];
  let idx = 1;

  if (search) {
    conditions.push(`(v.code ILIKE $${idx} OR v.title ILIKE $${idx})`);
    values.push(`%${search}%`);
    idx++;
  }

  if (status === 'active') {
    conditions.push(
      `v.is_active = TRUE AND v.starts_at <= NOW() AND (v.ends_at IS NULL OR v.ends_at > NOW()) AND (v.usage_limit IS NULL OR v.used_count < v.usage_limit)`
    );
  } else if (status === 'inactive') {
    conditions.push(`v.is_active = FALSE`);
  } else if (status === 'upcoming') {
    conditions.push(`v.is_active = TRUE AND v.starts_at > NOW()`);
  } else if (status === 'expired') {
    conditions.push(`v.ends_at IS NOT NULL AND v.ends_at <= NOW()`);
  } else if (status === 'exhausted') {
    conditions.push(`v.usage_limit IS NOT NULL AND v.used_count >= v.usage_limit`);
  }

  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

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
       v.is_active,
       v.updated_at,
       CASE
         WHEN v.is_active = FALSE THEN 'INACTIVE'
         WHEN v.ends_at IS NOT NULL AND v.ends_at <= NOW() THEN 'EXPIRED'
         WHEN v.starts_at > NOW() THEN 'UPCOMING'
         WHEN v.usage_limit IS NOT NULL AND v.used_count >= v.usage_limit THEN 'EXHAUSTED'
         ELSE 'ACTIVE'
       END AS computed_status,
       (
         (SELECT COUNT(*)::int FROM sales_management.voucher_usages vu WHERE vu.voucher_id = v.voucher_id)
         + (SELECT COUNT(*)::int FROM sales_management.orders o WHERE o.voucher_id = v.voucher_id)
       ) AS reference_count
     FROM sales_management.vouchers v
     ${whereClause}
     ORDER BY v.voucher_id DESC`,
    values
  );

  return result.rows;
}

async function findVoucherById(voucherId, db = pool) {
  const result = await db.query(
    `SELECT *
     FROM sales_management.vouchers
     WHERE voucher_id = $1`,
    [voucherId]
  );
  return result.rows[0] || null;
}

async function createVoucher(data, db = pool) {
  const result = await db.query(
    `INSERT INTO sales_management.vouchers
       (code, title, description, discount_type, discount_value, max_discount_amount,
        min_order_amount, usage_limit, used_count, per_user_limit, starts_at, ends_at, is_active, updated_at)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 0, $9, $10, $11, $12, NOW())
     RETURNING *`,
    [
      data.code,
      data.title,
      data.description,
      data.discountType,
      data.discountValue,
      data.maxDiscountAmount,
      data.minOrderAmount,
      data.usageLimit,
      data.perUserLimit,
      data.startsAt,
      data.endsAt,
      data.isActive,
    ]
  );
  return result.rows[0];
}

async function updateVoucherById(voucherId, data, db = pool) {
  const result = await db.query(
    `UPDATE sales_management.vouchers
     SET code = $1,
         title = $2,
         description = $3,
         discount_type = $4,
         discount_value = $5,
         max_discount_amount = $6,
         min_order_amount = $7,
         usage_limit = $8,
         per_user_limit = $9,
         starts_at = $10,
         ends_at = $11,
         is_active = $12,
         updated_at = NOW()
     WHERE voucher_id = $13
     RETURNING *`,
    [
      data.code,
      data.title,
      data.description,
      data.discountType,
      data.discountValue,
      data.maxDiscountAmount,
      data.minOrderAmount,
      data.usageLimit,
      data.perUserLimit,
      data.startsAt,
      data.endsAt,
      data.isActive,
      voucherId,
    ]
  );
  return result.rows[0] || null;
}

async function toggleVoucherActive(voucherId, isActive, db = pool) {
  const result = await db.query(
    `UPDATE sales_management.vouchers
     SET is_active = $1,
         updated_at = NOW()
     WHERE voucher_id = $2
     RETURNING *`,
    [isActive, voucherId]
  );
  return result.rows[0] || null;
}

async function countVoucherReferences(voucherId, db = pool) {
  const result = await db.query(
    `SELECT (
       (SELECT COUNT(*)::int FROM sales_management.voucher_usages WHERE voucher_id = $1)
       + (SELECT COUNT(*)::int FROM sales_management.orders WHERE voucher_id = $1)
     ) AS total`,
    [voucherId]
  );
  return result.rows[0]?.total || 0;
}

async function deleteVoucherById(voucherId, db = pool) {
  const result = await db.query(
    `DELETE FROM sales_management.vouchers
     WHERE voucher_id = $1
     RETURNING voucher_id`,
    [voucherId]
  );
  return result.rows[0] || null;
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
  findAllVouchersForAdmin,
  findVoucherById,
  createVoucher,
  updateVoucherById,
  toggleVoucherActive,
  countVoucherReferences,
  deleteVoucherById,
};