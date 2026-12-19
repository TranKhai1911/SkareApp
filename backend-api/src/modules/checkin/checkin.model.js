const pool = require('../../config/db');

async function archiveActiveChallengesByUser(userId, db = pool) {
  await db.query(
    `UPDATE ai_analysis.skincare_challenges
     SET status = 'archived', updated_at = CURRENT_TIMESTAMP
     WHERE user_id = $1 AND status = 'active'`,
    [userId]
  );
}

async function createChallenge(
  {
    userId,
    title,
    startDate,
    endDate,
    initialSkinType,
    initialAcneLevel,
    initialFrontImage,
    initialLeftImage,
    initialRightImage,
    status = 'active',
  },
  db = pool
) {
  const result = await db.query(
    `INSERT INTO ai_analysis.skincare_challenges
      (user_id, title, start_date, end_date, initial_skin_type, initial_acne_level,
       initial_front_image, initial_left_image, initial_right_image, status)
     VALUES ($1, $2, $3::date, $4::date, $5, $6, $7, $8, $9, $10)
     RETURNING challenge_id, user_id, title,
               TO_CHAR(start_date, 'YYYY-MM-DD') AS start_date,
               TO_CHAR(end_date, 'YYYY-MM-DD') AS end_date,
               initial_skin_type, initial_acne_level,
               initial_front_image, initial_left_image, initial_right_image,
               status, final_summary, created_at, updated_at`,
    [
      userId,
      title,
      startDate,
      endDate,
      initialSkinType,
      initialAcneLevel,
      initialFrontImage || null,
      initialLeftImage || null,
      initialRightImage || null,
      status,
    ]
  );
  return result.rows[0];
}

async function findActiveOrLatestChallenge(userId, db = pool) {
  const activeRes = await db.query(
    `SELECT challenge_id, user_id, title,
            TO_CHAR(start_date, 'YYYY-MM-DD') AS start_date,
            TO_CHAR(end_date, 'YYYY-MM-DD') AS end_date,
            initial_skin_type, initial_acne_level,
            initial_front_image, initial_left_image, initial_right_image,
            status, final_summary, created_at, updated_at
     FROM ai_analysis.skincare_challenges
     WHERE user_id = $1 AND status = 'active'
     ORDER BY created_at DESC
     LIMIT 1`,
    [userId]
  );
  if (activeRes.rows.length > 0) return activeRes.rows[0];

  const latestRes = await db.query(
    `SELECT challenge_id, user_id, title,
            TO_CHAR(start_date, 'YYYY-MM-DD') AS start_date,
            TO_CHAR(end_date, 'YYYY-MM-DD') AS end_date,
            initial_skin_type, initial_acne_level,
            initial_front_image, initial_left_image, initial_right_image,
            status, final_summary, created_at, updated_at
     FROM ai_analysis.skincare_challenges
     WHERE user_id = $1 AND status IN ('completed', 'active')
     ORDER BY created_at DESC
     LIMIT 1`,
    [userId]
  );
  return latestRes.rows[0] || null;
}

async function findChallengeByIdAndUser(challengeId, userId, db = pool) {
  const result = await db.query(
    `SELECT challenge_id, user_id, title,
            TO_CHAR(start_date, 'YYYY-MM-DD') AS start_date,
            TO_CHAR(end_date, 'YYYY-MM-DD') AS end_date,
            initial_skin_type, initial_acne_level,
            initial_front_image, initial_left_image, initial_right_image,
            status, final_summary, created_at, updated_at
     FROM ai_analysis.skincare_challenges
     WHERE challenge_id = $1 AND user_id = $2`,
    [challengeId, userId]
  );
  return result.rows[0] || null;
}

async function findCheckinsByChallenge(challengeId, db = pool) {
  const result = await db.query(
    `SELECT checkin_id, challenge_id, user_id, day_number,
            TO_CHAR(checkin_date, 'YYYY-MM-DD') AS checkin_date,
            scan_mode, front_image_url, left_image_url, right_image_url,
            skin_type, acne_level, skin_confidence, acne_confidence,
            angle_breakdown, ai_daily_evaluation, tasks_json,
            completed_tasks_count, total_tasks_count, is_locked,
            checked_in_at, locked_at
     FROM ai_analysis.daily_checkins
     WHERE challenge_id = $1
     ORDER BY day_number ASC`,
    [challengeId]
  );
  return result.rows;
}

async function autoLockExpiredCheckins(challengeId, todayVn, includeToday, db = pool) {
  if (includeToday) {
    await db.query(
      `UPDATE ai_analysis.daily_checkins
       SET is_locked = true, locked_at = COALESCE(locked_at, CURRENT_TIMESTAMP)
       WHERE challenge_id = $1 AND checkin_date <= $2::date AND is_locked = false`,
      [challengeId, todayVn]
    );
  } else {
    await db.query(
      `UPDATE ai_analysis.daily_checkins
       SET is_locked = true, locked_at = COALESCE(locked_at, CURRENT_TIMESTAMP)
       WHERE challenge_id = $1 AND checkin_date < $2::date AND is_locked = false`,
      [challengeId, todayVn]
    );
  }
}

async function lockCheckinByChallengeAndDate(challengeId, dateStr, db = pool) {
  await db.query(
    `UPDATE ai_analysis.daily_checkins
     SET is_locked = true, locked_at = COALESCE(locked_at, CURRENT_TIMESTAMP)
     WHERE challenge_id = $1 AND checkin_date = $2::date AND is_locked = false`,
    [challengeId, dateStr]
  );
}

async function insertDailyCheckin(
  {
    challengeId,
    userId,
    dayNumber,
    checkinDate,
    scanMode,
    frontImageUrl,
    leftImageUrl,
    rightImageUrl,
    skinType,
    acneLevel,
    skinConfidence,
    acneConfidence,
    angleBreakdown,
    aiDailyEvaluation,
    tasksJson,
    completedTasksCount,
    totalTasksCount,
    isLocked = false,
    lockedAt = null,
  },
  db = pool
) {
  const result = await db.query(
    `INSERT INTO ai_analysis.daily_checkins
      (challenge_id, user_id, day_number, checkin_date, scan_mode,
       front_image_url, left_image_url, right_image_url,
       skin_type, acne_level, skin_confidence, acne_confidence,
       angle_breakdown, ai_daily_evaluation, tasks_json,
       completed_tasks_count, total_tasks_count, is_locked, locked_at)
     VALUES ($1, $2, $3, $4::date, $5, $6, $7, $8, $9, $10, $11, $12,
             $13::jsonb, $14, $15::jsonb, $16, $17, $18, $19)
     RETURNING checkin_id, challenge_id, user_id, day_number,
               TO_CHAR(checkin_date, 'YYYY-MM-DD') AS checkin_date,
               scan_mode, front_image_url, left_image_url, right_image_url,
               skin_type, acne_level, skin_confidence, acne_confidence,
               angle_breakdown, ai_daily_evaluation, tasks_json,
               completed_tasks_count, total_tasks_count, is_locked,
               checked_in_at, locked_at`,
    [
      challengeId,
      userId,
      dayNumber,
      checkinDate,
      scanMode,
      frontImageUrl || null,
      leftImageUrl || null,
      rightImageUrl || null,
      skinType,
      acneLevel,
      skinConfidence || 0,
      acneConfidence || 0,
      angleBreakdown ? JSON.stringify(angleBreakdown) : null,
      aiDailyEvaluation,
      JSON.stringify(tasksJson),
      completedTasksCount,
      totalTasksCount,
      isLocked,
      lockedAt,
    ]
  );
  return result.rows[0];
}

async function findCheckinByIdAndUser(checkinId, userId, db = pool) {
  const result = await db.query(
    `SELECT checkin_id, challenge_id, user_id, day_number,
            TO_CHAR(checkin_date, 'YYYY-MM-DD') AS checkin_date,
            scan_mode, front_image_url, left_image_url, right_image_url,
            skin_type, acne_level, skin_confidence, acne_confidence,
            angle_breakdown, ai_daily_evaluation, tasks_json,
            completed_tasks_count, total_tasks_count, is_locked,
            checked_in_at, locked_at
     FROM ai_analysis.daily_checkins
     WHERE checkin_id = $1 AND user_id = $2`,
    [checkinId, userId]
  );
  return result.rows[0] || null;
}

async function updateCheckinTasks(
  { checkinId, tasksJson, completedCount, totalCount },
  db = pool
) {
  const result = await db.query(
    `UPDATE ai_analysis.daily_checkins
     SET tasks_json = $2::jsonb,
         completed_tasks_count = $3,
         total_tasks_count = $4
     WHERE checkin_id = $1
     RETURNING checkin_id, challenge_id, user_id, day_number,
               TO_CHAR(checkin_date, 'YYYY-MM-DD') AS checkin_date,
               scan_mode, front_image_url, left_image_url, right_image_url,
               skin_type, acne_level, skin_confidence, acne_confidence,
               angle_breakdown, ai_daily_evaluation, tasks_json,
               completed_tasks_count, total_tasks_count, is_locked,
               checked_in_at, locked_at`,
    [checkinId, JSON.stringify(tasksJson), completedCount, totalCount]
  );
  return result.rows[0];
}

async function updateChallengeSummary(
  { challengeId, finalSummary, status = null },
  db = pool
) {
  const result = await db.query(
    `UPDATE ai_analysis.skincare_challenges
     SET final_summary = $2::jsonb,
         status = COALESCE($3, status),
         updated_at = CURRENT_TIMESTAMP
     WHERE challenge_id = $1
     RETURNING challenge_id, user_id, title,
               TO_CHAR(start_date, 'YYYY-MM-DD') AS start_date,
               TO_CHAR(end_date, 'YYYY-MM-DD') AS end_date,
               initial_skin_type, initial_acne_level,
               initial_front_image, initial_left_image, initial_right_image,
               status, final_summary, created_at, updated_at`,
    [challengeId, JSON.stringify(finalSummary), status]
  );
  return result.rows[0];
}

module.exports = {
  archiveActiveChallengesByUser,
  createChallenge,
  findActiveOrLatestChallenge,
  findChallengeByIdAndUser,
  findCheckinsByChallenge,
  autoLockExpiredCheckins,
  lockCheckinByChallengeAndDate,
  insertDailyCheckin,
  findCheckinByIdAndUser,
  updateCheckinTasks,
  updateChallengeSummary,
};
