const pool = require('../../config/db');

async function findProductForUpdate(productId, db = pool) {
  const result = await db.query(
    'SELECT product_id, name, price, stock FROM product_catalog.products WHERE product_id = $1 FOR UPDATE',
    [productId]
  );
  return result.rows[0] || null;
}

async function decrementProductStock(productId, quantity, db = pool) {
  await db.query(
    'UPDATE product_catalog.products SET stock = stock - $1 WHERE product_id = $2',
    [quantity, productId]
  );
}

async function incrementProductStock(productId, quantity, db = pool) {
  await db.query(
    'UPDATE product_catalog.products SET stock = stock + $1 WHERE product_id = $2',
    [quantity, productId]
  );
}

async function createOrder(data, db = pool) {
  const result = await db.query(
    `INSERT INTO sales_management.orders
     (user_id, total_amount, address, status, payment_method, payment_status, note, voucher_id, voucher_code, discount_amount)
     VALUES ($1, $2, $3, 'PENDING', $4, $5, $6, $7, $8, $9)
     RETURNING *`,
    [
      data.userId,
      data.totalAmount,
      data.address,
      data.paymentMethod,
      data.paymentStatus,
      data.note,
      data.voucherId || null,
      data.voucherCode || null,
      data.discountAmount || 0,
    ]
  );
  return result.rows[0];
}

async function createOrderItem({ orderId, productId, quantity, unitPrice }, db = pool) {
  await db.query(
    `INSERT INTO sales_management.order_items (order_id, product_id, quantity, unit_price)
     VALUES ($1, $2, $3, $4)`,
    [orderId, productId, quantity, unitPrice]
  );
}

async function findOrders(filters, { isUserAdmin, userId }, db = pool) {
  const values = [];
  const conditions = [];
  let idx = 1;

  if (!isUserAdmin) {
    conditions.push(`o.user_id = $${idx++}`);
    values.push(userId);
  }

  if (filters.status) {
    conditions.push(`o.status = $${idx++}`);
    values.push(filters.status);
  }

  if (filters.search) {
    conditions.push(
      `(CAST(o.order_id AS TEXT) ILIKE $${idx} OR u.full_name ILIKE $${idx} OR COALESCE(u.phone, '') ILIKE $${idx})`
    );
    values.push(`%${filters.search}%`);
    idx++;
  }

  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

  const query = `
    SELECT
      o.order_id,
      o.user_id,
      o.total_amount,
      o.voucher_id,
      o.voucher_code,
      COALESCE(o.discount_amount, 0) AS discount_amount,
      o.address,
      o.status,
      COALESCE(o.payment_method, 'COD') AS payment_method,
      COALESCE(o.payment_status, 'UNPAID') AS payment_status,
      o.note,
      o.cancel_reason,
      o.created_at,
      u.full_name AS customer_name,
      u.email AS customer_email,
      u.phone AS customer_phone,
      COALESCE(
        json_agg(
          json_build_object(
            'order_item_id', oi.order_item_id,
            'product_id', oi.product_id,
            'product_name', COALESCE(p.name, 'Sản phẩm đã ngừng kinh doanh'),
            'image_url', COALESCE(p.image_url, ''),
            'brand_name', COALESCE(b.name, 'Skare Medical'),
            'target_skin_type', COALESCE(p.target_skin_type, 'All'),
            'quantity', oi.quantity,
            'unit_price', oi.unit_price
          )
        ) FILTER (WHERE oi.order_item_id IS NOT NULL),
        '[]'
      ) AS items
    FROM sales_management.orders o
    LEFT JOIN users_management.users u ON o.user_id = u.user_id
    LEFT JOIN sales_management.order_items oi ON o.order_id = oi.order_id
    LEFT JOIN product_catalog.products p ON oi.product_id = p.product_id
    LEFT JOIN product_catalog.brands b ON p.brand_id = b.brand_id
    ${whereClause}
    GROUP BY o.order_id, u.full_name, u.email, u.phone
    ORDER BY o.created_at DESC, o.order_id DESC
  `;

  const result = await db.query(query, values);
  return result.rows;
}

async function findOrderForUpdate(orderId, db = pool) {
  const result = await db.query(
    'SELECT * FROM sales_management.orders WHERE order_id = $1 FOR UPDATE',
    [orderId]
  );
  return result.rows[0] || null;
}

async function findOrderItems(orderId, db = pool) {
  const result = await db.query(
    'SELECT product_id, quantity FROM sales_management.order_items WHERE order_id = $1',
    [orderId]
  );
  return result.rows;
}

async function cancelOrderById(orderId, reason, db = pool) {
  const result = await db.query(
    `UPDATE sales_management.orders
     SET status = 'CANCELLED', cancel_reason = $1
     WHERE order_id = $2
     RETURNING *`,
    [reason, orderId]
  );
  return result.rows[0] || null;
}

async function cancelOrderByAdmin(orderId, nextPaymentStatus, reason, db = pool) {
  const result = await db.query(
    `UPDATE sales_management.orders
     SET status = 'CANCELLED',
         payment_status = COALESCE($1, payment_status),
         cancel_reason = COALESCE(NULLIF($2::text, ''), cancel_reason, 'Hủy bởi quản trị viên')
     WHERE order_id = $3
     RETURNING *`,
    [nextPaymentStatus ?? null, reason ?? null, orderId]
  );
  return result.rows[0] || null;
}

async function findPaymentStatusById(orderId, db = pool) {
  const result = await db.query(
    'SELECT order_id, status, payment_method, payment_status, total_amount FROM sales_management.orders WHERE order_id = $1',
    [orderId]
  );
  return result.rows[0] || null;
}

async function findOrderForWebhook(orderId, db = pool) {
  const result = await db.query(
    'SELECT order_id, total_amount, status, payment_status FROM sales_management.orders WHERE order_id = $1 FOR UPDATE',
    [orderId]
  );
  return result.rows[0] || null;
}

async function markOrderAsPaid(orderId, db = pool) {
  const result = await db.query(
    `UPDATE sales_management.orders
     SET payment_status = 'PAID',
         status = CASE WHEN status = 'PENDING' THEN 'PROCESSING' ELSE status END
     WHERE order_id = $1
     RETURNING order_id, status, payment_status`,
    [orderId]
  );
  return result.rows[0] || null;
}

async function updateOrderStatus(orderId, nextStatus, nextPaymentStatus, db = pool) {
  const result = await db.query(
    `UPDATE sales_management.orders
     SET status = $1,
         payment_status = COALESCE($2, payment_status)
     WHERE order_id = $3
     RETURNING *`,
    [nextStatus, nextPaymentStatus ?? null, orderId]
  );
  return result.rows[0] || null;
}

async function confirmOrderReceivedById(orderId, db = pool) {
  const result = await db.query(
    `UPDATE sales_management.orders
     SET status = 'DELIVERED',
         payment_status = CASE
           WHEN COALESCE(UPPER(payment_method), 'COD') = 'COD' THEN 'PAID'
           ELSE payment_status
         END
     WHERE order_id = $1
     RETURNING *`,
    [orderId]
  );
  return result.rows[0] || null;
}

module.exports = {
  findProductForUpdate,
  decrementProductStock,
  incrementProductStock,
  createOrder,
  createOrderItem,
  findOrders,
  findOrderForUpdate,
  findOrderItems,
  cancelOrderById,
  cancelOrderByAdmin,
  findPaymentStatusById,
  findOrderForWebhook,
  markOrderAsPaid,
  updateOrderStatus,
  confirmOrderReceivedById,
};