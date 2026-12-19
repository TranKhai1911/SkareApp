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

module.exports = {
  insertAnalysisHistory,
  findHistoryByUserId,
};
