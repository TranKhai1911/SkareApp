const fs = require('fs');
const AppError = require('../../utils/appError');

function removeUploadedFiles(files) {
  for (const f of files) {
    if (f && f.path && fs.existsSync(f.path)) {
      try {
        fs.unlinkSync(f.path);
      } catch (_) {}
    }
  }
}

function toUploadedFileMeta(file) {
  if (!file) return null;
  const mimeType =
    file.mimetype && file.mimetype.startsWith('image/')
      ? file.mimetype
      : 'image/jpeg';
  return {
    localFilePath: file.path,
    filename: file.filename,
    mimeType,
    publicImageUrl: `/uploads/scans/${file.filename}`,
  };
}

function parseStartChallengeDto(req) {
  const body = req.body || {};
  return {
    userId: req.user.user_id,
    title:
      typeof body.title === 'string' && body.title.trim()
        ? body.title.trim()
        : 'Lộ trình cải thiện làn da 30 ngày',
    initialSkinType: String(body.initial_skin_type || 'Normal').trim(),
    initialAcneLevel: String(body.initial_acne_level || 'Level_0').trim(),
    initialFrontImage: body.initial_front_image || null,
    initialLeftImage: body.initial_left_image || null,
    initialRightImage: body.initial_right_image || null,
    scanMode: body.scan_mode === 'multiview' ? 'multiview' : 'single',
    skinConfidence: Number(body.skin_confidence || 0),
    acneConfidence: Number(body.acne_confidence || 0),
    angleBreakdown: body.angle_breakdown || null,
    sensitiveArea: body.sensitive_area || null,
    createDay1: body.create_day1 !== false,
  };
}

function parseDailyCheckinDto(req) {
  const frontFile = req.files?.front?.[0] || req.files?.image?.[0] || null;
  const leftFile = req.files?.left?.[0] || null;
  const rightFile = req.files?.right?.[0] || null;

  const hasAny = Boolean(frontFile || leftFile || rightFile);
  if (!hasAny) {
    throw new AppError(
      'Vui lòng chụp hoặc chọn ảnh khuôn mặt để điểm danh hôm nay !!!',
      400
    );
  }

  const isMultiview =
    req.body?.scan_mode === 'multiview' ||
    Boolean(leftFile || rightFile);

  if (isMultiview && !frontFile && [leftFile, rightFile].filter(Boolean).length < 2) {
    removeUploadedFiles([frontFile, leftFile, rightFile].filter(Boolean));
    throw new AppError(
      'Điểm danh đa góc yêu cầu ít nhất ảnh Chính diện hoặc tối thiểu 2 góc ảnh !!!',
      400
    );
  }

  return {
    userId: req.user.user_id,
    scanMode: isMultiview ? 'multiview' : 'single',
    files: {
      front: toUploadedFileMeta(frontFile),
      left: toUploadedFileMeta(leftFile),
      right: toUploadedFileMeta(rightFile),
    },
  };
}

function parseUpdateTaskDto(req) {
  const checkinId = Number(req.params.checkinId);
  if (!Number.isInteger(checkinId) || checkinId <= 0) {
    throw new AppError('Mã nhật ký điểm danh không hợp lệ !!!', 400);
  }

  const { task_id: taskId, done, tasks } = req.body || {};
  if (Array.isArray(tasks)) {
    return {
      userId: req.user.user_id,
      checkinId,
      tasks,
    };
  }

  if (!taskId || typeof done !== 'boolean') {
    throw new AppError(
      'Vui lòng cung cấp task_id và trạng thái done (true/false) !!!',
      400
    );
  }

  return {
    userId: req.user.user_id,
    checkinId,
    taskId: String(taskId),
    done,
  };
}

module.exports = {
  parseStartChallengeDto,
  parseDailyCheckinDto,
  parseUpdateTaskDto,
};
