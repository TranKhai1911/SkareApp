const pool = require('../../config/db');

async function findByEmail(email, db = pool) {
  const result = await db.query(
    'SELECT * FROM users_management.users WHERE LOWER(email) = LOWER($1)',
    [email]
  );
  return result.rows[0] || null;
}

async function findIdByEmail(email, db = pool) {
  const result = await db.query(
    'SELECT user_id FROM users_management.users WHERE LOWER(email) = LOWER($1)',
    [email]
  );
  return result.rows[0] || null;
}

async function findByEmailIgnoreCase(normalizedEmail, db = pool) {
  const result = await db.query(
    'SELECT user_id, full_name, password FROM users_management.users WHERE LOWER(email) = LOWER($1)',
    [normalizedEmail]
  );
  return result.rows[0] || null;
}

async function findById(userId, db = pool) {
  const result = await db.query(
    `SELECT
       u.user_id,
       u.full_name,
       u.email,
       u.phone,
       u.role,
       u.avatar,
       COALESCE((to_jsonb(u)->>'is_active')::boolean, TRUE) AS is_active,
       u.created_at,
       COALESCE(ai_cnt.ai_scan_count, 0)::int AS ai_scan_count,
       ai_last.skin_type AS latest_skin_type,
       ai_last.acne_level AS latest_acne_level,
       ai_last.analyzed_at AS latest_analyzed_at
     FROM users_management.users u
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
     WHERE u.user_id = $1`,
    [userId]
  );
  return result.rows[0] || null;
}

async function findWithPasswordById(userId, db = pool) {
  const result = await db.query(
    'SELECT user_id, password FROM users_management.users WHERE user_id = $1',
    [userId]
  );
  return result.rows[0] || null;
}

async function createUser({ fullName, email, passwordHash, phone, role, avatar = null }, db = pool) {
  const result = await db.query(
    `INSERT INTO users_management.users (full_name, email, password, phone, role, avatar)
     VALUES ($1, $2, $3, $4, $5, $6)
     RETURNING user_id, full_name, email, phone, role, avatar, created_at`,
    [fullName, email, passwordHash, phone, role, avatar]
  );
  return result.rows[0];
}

async function updatePasswordById(userId, passwordHash, db = pool) {
  await db.query(
    'UPDATE users_management.users SET password = $1 WHERE user_id = $2',
    [passwordHash, userId]
  );
}

async function updateProfileById(userId, { fullName, phone, avatar, updateAvatar }, db = pool) {
  const result = await db.query(
    `UPDATE users_management.users
     SET full_name = $1,
         phone = $2,
         avatar = CASE WHEN $4::boolean THEN $3 ELSE avatar END
     WHERE user_id = $5
     RETURNING user_id, full_name, email, phone, role, avatar, created_at`,
    [fullName, phone, avatar ?? null, Boolean(updateAvatar), userId]
  );
  return result.rows[0] || null;
}

// Google Login Method
async function findFullUserByEmailIgnoreCase(normalizedEmail, db = pool) {
  const result = await db.query(
    `SELECT
       u.user_id,
       u.full_name,
       u.email,
       u.phone,
       u.role,
       u.avatar,
       COALESCE((to_jsonb(u)->>'is_active')::boolean, TRUE) AS is_active,
       u.created_at
     FROM users_management.users u
     WHERE LOWER(u.email) = LOWER($1)`,
    [normalizedEmail]
  );
  return result.rows[0] || null;
}

// OTP đặt lại mật khẩu lưu trong PostgreSQL
async function upsertPasswordResetOtp({ email, otpHash, expiresInMinutes = 5 }, db = pool) {
  await db.query(
    'DELETE FROM users_management.password_reset_otps WHERE expires_at < NOW()'
  );
  const result = await db.query(
    `INSERT INTO users_management.password_reset_otps (email, otp_hash, attempts, expires_at, created_at)
     VALUES ($1, $2, 0, NOW() + ($3 * INTERVAL '1 minute'), NOW())
     ON CONFLICT (email) DO UPDATE
       SET otp_hash = EXCLUDED.otp_hash,
           attempts = 0,
           expires_at = EXCLUDED.expires_at,
           created_at = NOW()
     RETURNING email, expires_at`,
    [email, otpHash, expiresInMinutes]
  );
  return result.rows[0];
}

async function findPasswordResetOtp(email, db = pool) {
  const result = await db.query(
    `SELECT email, otp_hash, attempts, expires_at, (expires_at < NOW()) AS is_expired
     FROM users_management.password_reset_otps
     WHERE email = $1`,
    [email]
  );
  return result.rows[0] || null;
}

async function incrementPasswordResetOtpAttempts(email, db = pool) {
  const result = await db.query(
    `UPDATE users_management.password_reset_otps
     SET attempts = attempts + 1
     WHERE email = $1
     RETURNING attempts`,
    [email]
  );
  return result.rows[0] ? Number(result.rows[0].attempts) : 0;
}

async function deletePasswordResetOtp(email, db = pool) {
  await db.query(
    'DELETE FROM users_management.password_reset_otps WHERE email = $1',
    [email]
  );
}

module.exports = {
  findByEmail,
  findIdByEmail,
  findByEmailIgnoreCase,
  findById,
  findWithPasswordById,
  createUser,
  updatePasswordById,
  updateProfileById,
  findFullUserByEmailIgnoreCase,
  upsertPasswordResetOtp,
  findPasswordResetOtp,
  incrementPasswordResetOtpAttempts,
  deletePasswordResetOtp,
};