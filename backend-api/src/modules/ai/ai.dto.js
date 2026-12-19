const fs = require('fs');
const AppError = require('../../utils/appError');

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

function removeUploadedFiles(files) {
  for (const f of files) {
    if (f && f.path && fs.existsSync(f.path)) {
      try {
        fs.unlinkSync(f.path);
      } catch (_) {}
    }
  }
}

function parseAnalyzeRequestDto(req) {
  if (!req.file) {
    throw new AppError(
      'Vui lòng chụp hoặc chọn một ảnh khuôn mặt để bắt đầu phân tích !!!',
      400,
      { success: false }
    );
  }

  const meta = toUploadedFileMeta(req.file);
  const rawAngle = String(req.body?.angle || 'front').trim().toLowerCase();
  const angle = ['front', 'left', 'right'].includes(rawAngle) ? rawAngle : 'front';

  return {
    ...meta,
    angle,
    userId: req.optionalUserId || null,
  };
}

function parseAnalyzeMultiviewRequestDto(req) {
  const frontFile = req.files?.front?.[0] || null;
  const leftFile = req.files?.left?.[0] || null;
  const rightFile = req.files?.right?.[0] || null;

  const presentFiles = [frontFile, leftFile, rightFile].filter(Boolean);
  if (!frontFile && presentFiles.length < 2) {
    removeUploadedFiles(presentFiles);
    throw new AppError(
      'Chế độ quét đa góc yêu cầu ít nhất ảnh Chính diện (front) hoặc tối thiểu 2 góc ảnh trở lên !!!',
      400,
      { success: false }
    );
  }

  return {
    files: {
      front: toUploadedFileMeta(frontFile),
      left: toUploadedFileMeta(leftFile),
      right: toUploadedFileMeta(rightFile),
    },
    userId: req.optionalUserId || null,
  };
}

function toAnalyzeResponseDto({
  savedRecord,
  scanMode = 'single',
  publicImageUrl,
  leftImageUrl = null,
  rightImageUrl = null,
  skinRaw,
  skinConf,
  skinDetails,
  acneRaw,
  acneConf,
  acneDetails,
  avgConfidence,
  advice,
  angleBreakdown = null,
  worstAcneRegion = null,
  isCombinationTzoneOilyCheeksDry = false,
}) {
  return {
    success: true,
    message:
      scanMode === 'multiview'
        ? 'AI đã hoàn tất phân tích đa góc (3 góc độ) cho gương mặt của quý khách !!!'
        : 'AI đã hoàn tất phân tích gương mặt của quý khách !!!',
    data: {
      analysis_id: savedRecord?.analysis_id || null,
      scan_mode: scanMode,
      image_url: publicImageUrl,
      front_image_url: publicImageUrl,
      left_image_url: leftImageUrl,
      right_image_url: rightImageUrl,
      raw: {
        skin_type: skinRaw,
        skin_confidence: skinConf,
        skin_details: skinDetails,
        acne_level: acneRaw,
        acne_confidence: acneConf,
        acne_details: acneDetails,
      },
      display: {
        skin_type: advice.skinTypeVi,
        acne_level: advice.acneLevelVi,
        sensitive_area: advice.sensitiveArea,
        confidence: `${avgConfidence}%`,
        protocols: advice.protocols,
        product_keyword: advice.productKeyword,
        worst_acne_region: worstAcneRegion,
        is_combination_tzone_oily_cheeks_dry: isCombinationTzoneOilyCheeksDry,
      },
      angle_breakdown: angleBreakdown,
    },
  };
}

module.exports = {
  parseAnalyzeRequestDto,
  parseAnalyzeMultiviewRequestDto,
  toAnalyzeResponseDto,
};
