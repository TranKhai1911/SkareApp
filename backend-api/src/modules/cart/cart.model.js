const pool = require('../../config/db');

async function acquireCartLock(userId, db = pool) {
  await db.query('SELECT pg_advisory_xact_lock(91001, $1::int)', [Number(userId)]);
}

async function findCartItemsByUser(userId, db = pool) {
  const result = await db.query(
    `SELECT
       c.cart_id,
       c.user_id,
       c.product_id,
       c.quantity,
       p.name AS product_name,
       p.price,
       p.stock,
       to_jsonb(p) AS product_data
     FROM sales_management.cart_items c
     JOIN product_catalog.products p ON p.product_id = c.product_id
     WHERE c.user_id = $1
     ORDER BY c.cart_id ASC`,
    [userId]
  );
  return result.rows;
}

async function findProductById(productId, db = pool) {
  const result = await db.query(
    `SELECT product_id, name, price, stock
     FROM product_catalog.products
     WHERE product_id = $1`,
    [productId]
  );
  return result.rows[0] || null;
}

async function findUserProductRowsForUpdate(userId, productId, db = pool) {
  const result = await db.query(
    `SELECT cart_id, quantity
     FROM sales_management.cart_items
     WHERE user_id = $1
       AND product_id = $2
     ORDER BY cart_id ASC
     FOR UPDATE`,
    [userId, productId]
  );
  return result.rows;
}

async function insertCartItem(userId, productId, quantity, db = pool) {
  const result = await db.query(
    `INSERT INTO sales_management.cart_items (user_id, product_id, quantity)
     VALUES ($1, $2, $3)
     RETURNING *`,
    [userId, productId, quantity]
  );
  return result.rows[0];
}

async function updateCartItemQuantity(cartId, quantity, db = pool) {
  const result = await db.query(
    `UPDATE sales_management.cart_items
     SET quantity = $2
     WHERE cart_id = $1
     RETURNING *`,
    [cartId, quantity]
  );
  return result.rows[0] || null;
}

async function deleteCartItemsByIds(cartIds, db = pool) {
  if (!Array.isArray(cartIds) || cartIds.length === 0) return;
  await db.query(
    `DELETE FROM sales_management.cart_items
     WHERE cart_id = ANY($1::int[])`,
    [cartIds]
  );
}

async function deleteCartItemByProduct(userId, productId, db = pool) {
  const result = await db.query(
    `DELETE FROM sales_management.cart_items
     WHERE user_id = $1
       AND product_id = $2
     RETURNING cart_id`,
    [userId, productId]
  );
  return result.rows;
}

async function clearCartByUser(userId, db = pool) {
  await db.query(
    `DELETE FROM sales_management.cart_items
     WHERE user_id = $1`,
    [userId]
  );
}

module.exports = {
  acquireCartLock,
  findCartItemsByUser,
  findProductById,
  findUserProductRowsForUpdate,
  insertCartItem,
  updateCartItemQuantity,
  deleteCartItemsByIds,
  deleteCartItemByProduct,
  clearCartByUser,
};