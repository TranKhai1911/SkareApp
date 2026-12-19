const pool = require('../../config/db');

async function findByUserId(userId, db = pool) {
  const result = await db.query(
    `SELECT address_id, user_id, recipient_name, recipient_phone,
            province, district, ward, street_address, address_type, is_default
     FROM users_management.user_addresses
     WHERE user_id = $1
     ORDER BY is_default DESC, created_at DESC`,
    [userId]
  );
  return result.rows;
}

async function countByUserId(userId, db = pool) {
  const result = await db.query(
    'SELECT COUNT(*)::int AS total FROM users_management.user_addresses WHERE user_id = $1',
    [userId]
  );
  return result.rows[0].total;
}

async function clearDefaultByUserId(userId, db = pool) {
  await db.query(
    'UPDATE users_management.user_addresses SET is_default = FALSE WHERE user_id = $1',
    [userId]
  );
}

async function createAddress(userId, data, db = pool) {
  const result = await db.query(
    `INSERT INTO users_management.user_addresses
      (user_id, recipient_name, recipient_phone, province, district, ward, street_address, address_type, is_default)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
     RETURNING *`,
    [
      userId,
      data.recipientName,
      data.recipientPhone,
      data.province,
      data.district,
      data.ward,
      data.streetAddress,
      data.addressType,
      data.isDefault,
    ]
  );
  return result.rows[0];
}

async function setDefaultByIdAndUserId(addressId, userId, db = pool) {
  const result = await db.query(
    `UPDATE users_management.user_addresses
     SET is_default = TRUE
     WHERE address_id = $1 AND user_id = $2
     RETURNING *`,
    [addressId, userId]
  );
  return result.rows[0] || null;
}

async function deleteByIdAndUserId(addressId, userId, db = pool) {
  const result = await db.query(
    'DELETE FROM users_management.user_addresses WHERE address_id = $1 AND user_id = $2 RETURNING is_default',
    [addressId, userId]
  );
  return result.rows[0] || null;
}

async function setLatestAsDefault(userId, db = pool) {
  await db.query(
    `UPDATE users_management.user_addresses
     SET is_default = TRUE
     WHERE address_id = (
       SELECT address_id FROM users_management.user_addresses
       WHERE user_id = $1 ORDER BY created_at DESC LIMIT 1
     )`,
    [userId]
  );
}

module.exports = {
  findByUserId,
  countByUserId,
  clearDefaultByUserId,
  createAddress,
  setDefaultByIdAndUserId,
  deleteByIdAndUserId,
  setLatestAsDefault,
};
