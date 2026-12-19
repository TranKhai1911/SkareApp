const AppError = require('../../utils/appError');

const VALID_DISCOUNT_TYPES = ['PERCENT', 'FIXED'];
const VALID_FILTER_STATUSES = ['all', 'active', 'inactive', 'expired', 'upcoming', 'exhausted'];
const CODE_REGEX = /^[A-Z0-9_-]{3,40}$/;

function parseVoucherIdParam(rawId) {
  const id = Number(rawId);
  if (!Number.isInteger(id) || id <= 0) {
    throw new AppError('ID mã giảm giá không hợp lệ !!!', 400);
  }
  return id;
}

function parseOptionalPositiveInt(value, fieldLabel) {
  if (value === undefined || value === null || String(value).trim() === '') {
    return null;
  }
  const num = Number(value);
  if (!Number.isInteger(num) || num <= 0) {
    throw new AppError(`${fieldLabel} phải là số nguyên dương (hoặc để trống) !!!`, 400);
  }
  return num;
}

function parseOptionalPositiveMoney(value, fieldLabel) {
  if (value === undefined || value === null || String(value).trim() === '') {
    return null;
  }
  const num = Number(value);
  if (!Number.isFinite(num) || num <= 0) {
    throw new AppError(`${fieldLabel} phải lớn hơn 0 (hoặc để trống) !!!`, 400);
  }
  return Math.round(num);
}

function parseDateValue(raw, fieldLabel, required = false) {
  if (raw === undefined || raw === null || String(raw).trim() === '') {
    if (required) {
      throw new AppError(`Vui lòng chọn ${fieldLabel}.`, 400);
    }
    return null;
  }
  const parsed = new Date(raw);
  if (Number.isNaN(parsed.getTime())) {
    throw new AppError(`${fieldLabel} không hợp lệ.`, 400);
  }
  return parsed.toISOString();
}

function parseBooleanValue(raw, fallback = true) {
  if (raw === undefined || raw === null) return fallback;
  if (typeof raw === 'boolean') return raw;
  const normalized = String(raw).trim().toLowerCase();
  if (['true', '1', 'yes'].includes(normalized)) return true;
  if (['false', '0', 'no'].includes(normalized)) return false;
  return fallback;
}

function parseAdminVoucherFilterDto(query = {}) {
  const search = query.search && String(query.search).trim() ? String(query.search).trim() : null;
  const rawStatus = query.status ? String(query.status).trim().toLowerCase() : 'all';
  const status = VALID_FILTER_STATUSES.includes(rawStatus) ? rawStatus : 'all';
  return { search, status };
}

function parseCreateVoucherDto(body = {}) {
  const code = String(body.code || '').trim().toUpperCase();
  if (!CODE_REGEX.test(code)) {
    throw new AppError(
      'Mã voucher chỉ gồm chữ in hoa, số, gạch ngang/dưới (3–40 ký tự) !!!',
      400
    );
  }

  const title = String(body.title || '').trim();
  if (title.length < 2 || title.length > 150) {
    throw new AppError('Tiêu đề mã giảm giá phải từ 2 đến 150 ký tự !!!', 400);
  }

  const description =
    body.description && String(body.description).trim()
      ? String(body.description).trim()
      : null;

  const discountType = String(body.discount_type || '').trim().toUpperCase();
  if (!VALID_DISCOUNT_TYPES.includes(discountType)) {
    throw new AppError('Loại giảm giá chỉ chấp nhận PERCENT hoặc FIXED !!!', 400);
  }

  const discountValue = Number(body.discount_value);
  if (!Number.isFinite(discountValue) || discountValue <= 0) {
    throw new AppError('Giá trị giảm phải lớn hơn 0 !!!', 400);
  }
  if (discountType === 'PERCENT' && discountValue > 100) {
    throw new AppError('Mức giảm theo phần trăm không được vượt quá 100% !!!', 400);
  }

  const maxDiscountAmount =
    discountType === 'PERCENT'
      ? parseOptionalPositiveMoney(body.max_discount_amount, 'Mức giảm tối đa')
      : null;

  const minOrderRaw = body.min_order_amount;
  const minOrderAmount =
    minOrderRaw === undefined || minOrderRaw === null || String(minOrderRaw).trim() === ''
      ? 0
      : Number(minOrderRaw);
  if (!Number.isFinite(minOrderAmount) || minOrderAmount < 0) {
    throw new AppError('Đơn hàng tối thiểu phải lớn hơn hoặc bằng 0 !!!', 400);
  }

  const usageLimit = parseOptionalPositiveInt(body.usage_limit, 'Tổng lượt sử dụng');
  const perUserLimit = parseOptionalPositiveInt(body.per_user_limit, 'Giới hạn mỗi khách');
  const startsAt = parseDateValue(body.starts_at, 'thời gian bắt đầu', true);
  const endsAt = parseDateValue(body.ends_at, 'thời gian kết thúc', false);

  if (endsAt && new Date(endsAt) <= new Date(startsAt)) {
    throw new AppError('Thời gian kết thúc phải sau thời gian bắt đầu !!!', 400);
  }

  return {
    code,
    title,
    description,
    discountType,
    discountValue: discountType === 'PERCENT' ? Number(discountValue) : Math.round(discountValue),
    maxDiscountAmount,
    minOrderAmount: Math.round(minOrderAmount),
    usageLimit,
    perUserLimit,
    startsAt,
    endsAt,
    isActive: parseBooleanValue(body.is_active, true),
  };
}

function parseUpdateVoucherDto(body = {}, existing) {
  const merged = {
    code: body.code !== undefined ? body.code : existing.code,
    title: body.title !== undefined ? body.title : existing.title,
    description: body.description !== undefined ? body.description : existing.description,
    discount_type: body.discount_type !== undefined ? body.discount_type : existing.discount_type,
    discount_value: body.discount_value !== undefined ? body.discount_value : existing.discount_value,
    max_discount_amount:
      body.max_discount_amount !== undefined
        ? body.max_discount_amount
        : existing.max_discount_amount,
    min_order_amount:
      body.min_order_amount !== undefined ? body.min_order_amount : existing.min_order_amount,
    usage_limit: body.usage_limit !== undefined ? body.usage_limit : existing.usage_limit,
    per_user_limit:
      body.per_user_limit !== undefined ? body.per_user_limit : existing.per_user_limit,
    starts_at: body.starts_at !== undefined ? body.starts_at : existing.starts_at,
    ends_at: body.ends_at !== undefined ? body.ends_at : existing.ends_at,
    is_active: body.is_active !== undefined ? body.is_active : existing.is_active,
  };

  const dto = parseCreateVoucherDto(merged);
  const usedCount = Number(existing.used_count) || 0;

  if (usedCount > 0 && dto.code !== String(existing.code).toUpperCase()) {
    throw new AppError('Không thể đổi mã code của voucher đã có lượt sử dụng !!!', 400);
  }
  if (dto.usageLimit !== null && dto.usageLimit < usedCount) {
    throw new AppError(
      `Tổng lượt sử dụng không được nhỏ hơn số lượt đã dùng (${usedCount}) !!!`,
      400
    );
  }

  return dto;
}

module.exports = {
  parseVoucherIdParam,
  parseAdminVoucherFilterDto,
  parseCreateVoucherDto,
  parseUpdateVoucherDto,
  parseBooleanValue,
};