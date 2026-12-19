const pool = require('../../config/db');

async function findAllUsers(search = '', db = pool) {
  const values = [];
  let whereClause = '';

  if (search && search.trim()) {
    values.push(`%${search.trim()}%`);
    whereClause = `
      WHERE u.full_name ILIKE $1
         OR u.email ILIKE $1
         OR COALESCE(u.phone, '') ILIKE $1
    `;
  }

  const query = `
    SELECT
      u.user_id,
      u.full_name,
      u.email,
      u.phone,
      COALESCE(u.role, 'CUSTOMER') AS role,
      u.avatar,
      COALESCE(u.is_active, TRUE) AS is_active,
      u.created_at,
      COALESCE(ord.order_count, 0)::int AS order_count,
      COALESCE(ord.total_spent, 0)::numeric AS total_spent,
      COALESCE(ai_cnt.ai_scan_count, 0)::int AS ai_scan_count,
      ai_last.skin_type AS latest_skin_type,
      ai_last.acne_level AS latest_acne_level,
      ai_last.analyzed_at AS latest_analyzed_at,
      addr.default_address
    FROM users_management.users u
    LEFT JOIN LATERAL (
      SELECT
        COUNT(*) FILTER (WHERE o.status <> 'CANCELLED') AS order_count,
        COALESCE(SUM(o.total_amount) FILTER (WHERE o.status <> 'CANCELLED'), 0) AS total_spent
      FROM sales_management.orders o
      WHERE o.user_id = u.user_id
    ) ord ON TRUE
    LEFT JOIN LATERAL (
      SELECT COUNT(*) AS ai_scan_count
      FROM ai_analysis.skin_analysis_history h
      WHERE h.user_id = u.user_id
    ) ai_cnt ON TRUE
    LEFT JOIN LATERAL (
      SELECT skin_type, acne_level, analyzed_at
      FROM ai_analysis.skin_analysis_history h
      WHERE h.user_id = u.user_id
      ORDER BY h.analyzed_at DESC
      LIMIT 1
    ) ai_last ON TRUE
    LEFT JOIN LATERAL (
      SELECT CONCAT_WS(
        ', ',
        NULLIF(a.street_address, ''),
        NULLIF(a.ward, ''),
        NULLIF(a.district, ''),
        NULLIF(a.province, '')
      ) AS default_address
      FROM users_management.user_addresses a
      WHERE a.user_id = u.user_id
      ORDER BY a.is_default DESC, a.created_at DESC
      LIMIT 1
    ) addr ON TRUE
    ${whereClause}
    ORDER BY u.created_at DESC, u.user_id DESC
  `;

  const result = await db.query(query, values);
  return result.rows;
}

async function findUserById(userId, db = pool) {
  const result = await db.query(
    `SELECT user_id, full_name, email, phone, role, avatar,
            COALESCE(is_active, TRUE) AS is_active, created_at
     FROM users_management.users
     WHERE user_id = $1`,
    [userId]
  );
  return result.rows[0] || null;
}

async function findByEmailExcludeId(email, excludeUserId, db = pool) {
  const result = await db.query(
    `SELECT user_id FROM users_management.users
     WHERE LOWER(email) = LOWER($1) AND user_id <> $2`,
    [email, excludeUserId]
  );
  return result.rows[0] || null;
}

async function updateUserById(userId, { fullName, email, phone, role, isActive }, db = pool) {
  const result = await db.query(
    `UPDATE users_management.users
     SET full_name = $1,
         email = $2,
         phone = $3,
         role = $4,
         is_active = $5
     WHERE user_id = $6
     RETURNING user_id, full_name, email, phone, role, avatar, is_active, created_at`,
    [fullName, email, phone, role, isActive, userId]
  );
  return result.rows[0] || null;
}

async function countOrdersByUserId(userId, db = pool) {
  const result = await db.query(
    'SELECT COUNT(*)::int AS total FROM sales_management.orders WHERE user_id = $1',
    [userId]
  );
  return result.rows[0].total;
}

async function deleteUserWithRelations(userId) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    await client.query('DELETE FROM sales_management.cart_items WHERE user_id = $1', [userId]);
    await client.query('DELETE FROM users_management.user_addresses WHERE user_id = $1', [userId]);
    await client.query('DELETE FROM ai_analysis.skin_analysis_history WHERE user_id = $1', [userId]);
    const deleted = await client.query(
      'DELETE FROM users_management.users WHERE user_id = $1 RETURNING user_id',
      [userId]
    );
    await client.query('COMMIT');
    return deleted.rows[0] || null;
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

module.exports = {
  findAllUsers,
  findUserById,
  findByEmailExcludeId,
  updateUserById,
  countOrdersByUserId,
  deleteUserWithRelations,
};