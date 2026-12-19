const pool = require('../../config/db');

async function insertAnalysisHistory(
  {
    userId,
    imageUrl,
    skinType,
    acneLevel,
    adviceText,
    scanMode = 'single',
    leftImageUrl = null,
    rightImageUrl = null,
    angleDetails = null,
  },
  db = pool
) {
  const result = await db.query(
    `INSERT INTO ai_analysis.skin_analysis_history
      (user_id, image_url, skin_type, acne_level, advice_text, scan_mode, left_image_url, right_image_url, angle_details)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9::jsonb)
     RETURNING analysis_id, analyzed_at`,
    [
      userId,
      imageUrl,
      skinType,
      acneLevel,
      adviceText,
      scanMode,
      leftImageUrl,
      rightImageUrl,
      angleDetails ? JSON.stringify(angleDetails) : null,
    ]
  );
  return result.rows[0];
}

async function findHistoryByUserId(userId, db = pool) {
  const result = await db.query(
    `SELECT analysis_id, image_url, skin_type, acne_level, advice_text, analyzed_at,
            scan_mode, left_image_url, right_image_url, angle_details
     FROM ai_analysis.skin_analysis_history
     WHERE user_id = $1
     ORDER BY analyzed_at DESC`,
    [userId]
  );
  return result.rows;
}

async function findAllHistoryForAdmin(
  { search = null, skinType = null, acneLevel = null, scanMode = null, limit = 100 } = {},
  db = pool
) {
  const values = [];
  const conditions = [];
  let idx = 1;

  if (search) {
    conditions.push(
      `(COALESCE(u.full_name, '') ILIKE $${idx} OR COALESCE(u.email, '') ILIKE $${idx} OR COALESCE(u.phone, '') ILIKE $${idx})`
    );
    values.push(`%${search}%`);
    idx++;
  }

  if (skinType) {
    conditions.push(`LOWER(COALESCE(h.skin_type, '')) = LOWER($${idx++})`);
    values.push(skinType);
  }

  if (acneLevel) {
    conditions.push(`LOWER(COALESCE(h.acne_level, '')) = LOWER($${idx++})`);
    values.push(acneLevel);
  }

  if (scanMode) {
    conditions.push(`LOWER(COALESCE(h.scan_mode, 'single')) = LOWER($${idx++})`);
    values.push(scanMode);
  }

  const safeLimit = Math.min(Math.max(Number.parseInt(limit, 10) || 100, 1), 200);
  values.push(safeLimit);

  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

  const result = await db.query(
    `SELECT
       h.analysis_id,
       h.user_id,
       u.full_name AS customer_name,
       u.email AS customer_email,
       u.phone AS customer_phone,
       h.image_url,
       h.skin_type,
       h.acne_level,
       h.advice_text,
       h.analyzed_at,
       COALESCE(h.scan_mode, 'single') AS scan_mode,
       h.left_image_url,
       h.right_image_url,
       h.angle_details
     FROM ai_analysis.skin_analysis_history h
     LEFT JOIN users_management.users u ON h.user_id = u.user_id
     ${whereClause}
     ORDER BY h.analyzed_at DESC, h.analysis_id DESC
     LIMIT $${idx}`,
    values
  );

  return result.rows;
}

module.exports = {
  insertAnalysisHistory,
  findHistoryByUserId,
  findAllHistoryForAdmin,
};