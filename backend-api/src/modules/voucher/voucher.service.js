const AppError = require('../../utils/appError');
const voucherDto = require('./voucher.dto');
const voucherModel = require('./voucher.model');

function normalizeVoucherCode(rawCode) {
  if (rawCode === undefined || rawCode === null) return null;
  const normalized = String(rawCode).trim().toUpperCase();
  return normalized.length > 0 ? normalized : null;
}

function formatVnd(amount) {
  return `${Math.round(Number(amount) || 0).toLocaleString('vi-VN')} đ`;
}

function calculateDiscount(voucher, subtotal) {
  const safeSubtotal = Math.max(0, Math.round(Number(subtotal) || 0));
  if (safeSubtotal <= 0) return 0;

  let discount = 0;
  if (voucher.discount_type === 'PERCENT') {
    discount = Math.round(safeSubtotal * (Number(voucher.discount_value) / 100));
    if (voucher.max_discount_amount !== null && voucher.max_discount_amount !== undefined) {
      discount = Math.min(discount, Math.round(Number(voucher.max_discount_amount)));
    }
  } else {
    discount = Math.round(Number(voucher.discount_value));
  }

  return Math.max(0, Math.min(discount, safeSubtotal));
}

function evaluateVoucher(voucher, userUsedCount, subtotal, now = new Date()) {
  const safeSubtotal = Math.max(0, Math.round(Number(subtotal) || 0));
  const minOrder = Math.round(Number(voucher.min_order_amount) || 0);
  const usageLimit = voucher.usage_limit !== null ? Number(voucher.usage_limit) : null;
  const usedCount = Number(voucher.used_count) || 0;
  const perUserLimit = voucher.per_user_limit !== null ? Number(voucher.per_user_limit) : null;
  const safeUserUsed = Number(userUsedCount) || 0;

  let reason = null;
  let missingAmount = 0;

  if (!voucher.is_active) {
    reason = 'Mã giảm giá hiện đang tạm ngưng hoạt động !!!';
  } else if (now < new Date(voucher.starts_at)) {
    reason = 'Mã giảm giá chưa đến thời gian áp dụng !!!';
  } else if (voucher.ends_at && now > new Date(voucher.ends_at)) {
    reason = 'Mã giảm giá đã hết hạn sử dụng !!!';
  } else if (usageLimit !== null && usedCount >= usageLimit) {
    reason = 'Mã giảm giá đã hết lượt sử dụng !!!';
  } else if (perUserLimit !== null && safeUserUsed >= perUserLimit) {
    reason = 'Quý khách đã sử dụng hết lượt áp dụng cho mã này !!!';
  } else if (safeSubtotal < minOrder) {
    missingAmount = minOrder - safeSubtotal;
    reason = `Mua thêm ${formatVnd(missingAmount)} để áp dụng mã này !!!`;
  }

  const eligible = reason === null;
  return {
    eligible,
    reason,
    missing_amount: missingAmount,
    estimated_discount: eligible ? calculateDiscount(voucher, safeSubtotal) : 0,
    remaining_total: usageLimit !== null ? Math.max(0, usageLimit - usedCount) : null,
    remaining_user: perUserLimit !== null ? Math.max(0, perUserLimit - safeUserUsed) : null,
  };
}

function serializeVoucher(voucher) {
  return {
    voucher_id: voucher.voucher_id,
    code: voucher.code,
    title: voucher.title,
    description: voucher.description || '',
    discount_type: voucher.discount_type,
    discount_value: Number(voucher.discount_value),
    max_discount_amount:
      voucher.max_discount_amount !== null && voucher.max_discount_amount !== undefined
        ? Math.round(Number(voucher.max_discount_amount))
        : null,
    min_order_amount: Math.round(Number(voucher.min_order_amount) || 0),
    usage_limit: voucher.usage_limit !== null ? Number(voucher.usage_limit) : null,
    used_count: Number(voucher.used_count) || 0,
    per_user_limit: voucher.per_user_limit !== null ? Number(voucher.per_user_limit) : null,
    starts_at: voucher.starts_at,
    ends_at: voucher.ends_at,
  };
}

async function getAvailableVouchers(userId, rawSubtotal = 0) {
  const subtotal = Math.max(0, Math.round(Number(rawSubtotal) || 0));
  const rows = await voucherModel.findActiveVouchersForUser(userId);
  const now = new Date();

  const vouchers = rows
    .map((row) => {
      const status = evaluateVoucher(
        { ...row, is_active: true },
        row.user_used_count,
        subtotal,
        now
      );
      return {
        ...serializeVoucher(row),
        user_used_count: Number(row.user_used_count) || 0,
        ...status,
      };
    })
    .sort((a, b) => {
      if (a.eligible !== b.eligible) return a.eligible ? -1 : 1;
      if (a.estimated_discount !== b.estimated_discount) {
        return b.estimated_discount - a.estimated_discount;
      }
      return a.min_order_amount - b.min_order_amount;
    });

  return {
    success: true,
    subtotal,
    vouchers,
  };
}

function aggregateItems(rawItems) {
  if (!Array.isArray(rawItems) || rawItems.length === 0) {
    throw new AppError('Danh sách sản phẩm không được để trống !!!', 400);
  }

  const map = new Map();
  for (const item of rawItems) {
    const productId = Number(item.product_id);
    const quantity = Number(item.quantity);
    if (!Number.isInteger(productId) || productId <= 0 || !Number.isInteger(quantity) || quantity <= 0) {
      throw new AppError('Thông tin sản phẩm hoặc số lượng không hợp lệ !!!', 400);
    }
    map.set(productId, (map.get(productId) || 0) + quantity);
  }

  return Array.from(map.entries()).map(([productId, quantity]) => ({ productId, quantity }));
}

async function validateVoucherPreview(userId, rawCode, rawItems) {
  const code = normalizeVoucherCode(rawCode);
  if (!code) {
    throw new AppError('Vui lòng nhập mã giảm giá !!!', 400);
  }

  const items = aggregateItems(rawItems);
  const productIds = items.map((e) => e.productId);
  const products = await voucherModel.findProductsByIds(productIds);
  const productMap = new Map(products.map((p) => [Number(p.product_id), p]));

  let subtotal = 0;
  for (const item of items) {
    const product = productMap.get(item.productId);
    if (!product) {
      throw new AppError(`Không tìm thấy sản phẩm ID ${item.productId} !!!`, 404);
    }
    if (product.stock < item.quantity) {
      throw new AppError(`Sản phẩm "${product.name}" chỉ còn ${product.stock} trong kho !!!`, 400);
    }
    subtotal += Number(product.price) * item.quantity;
  }

  subtotal = Math.round(subtotal);

  const voucher = await voucherModel.findVoucherByCode(code);
  if (!voucher) {
    throw new AppError(`Mã giảm giá "${code}" không tồn tại !!!`, 404);
  }

  const userUsedCount = await voucherModel.countUserVoucherUsage(voucher.voucher_id, userId);
  const check = evaluateVoucher(voucher, userUsedCount, subtotal);
  if (!check.eligible) {
    throw new AppError(check.reason, 400);
  }

  const discountAmount = check.estimated_discount;
  const finalTotal = Math.max(0, subtotal - discountAmount);

  return {
    success: true,
    message: `Áp dụng mã ${voucher.code} thành công (-${formatVnd(discountAmount)}) !!!`,
    voucher: serializeVoucher(voucher),
    subtotal,
    discount_amount: discountAmount,
    final_total: finalTotal,
  };
}

async function applyVoucherInTransaction({ code, userId, subtotal, client }) {
  const normalizedCode = normalizeVoucherCode(code);
  if (!normalizedCode) return null;

  const voucher = await voucherModel.findVoucherByCodeForUpdate(normalizedCode, client);
  if (!voucher) {
    throw new AppError(`Mã giảm giá "${normalizedCode}" không tồn tại !!!`, 404);
  }

  const userUsedCount = await voucherModel.countUserVoucherUsage(voucher.voucher_id, userId, client);
  const check = evaluateVoucher(voucher, userUsedCount, subtotal);
  if (!check.eligible) {
    throw new AppError(check.reason, 400);
  }

  const incremented = await voucherModel.incrementVoucherUsedCount(voucher.voucher_id, client);
  if (!incremented) {
    throw new AppError('Mã giảm giá vừa hết lượt sử dụng !!!', 400);
  }

  return {
    ...serializeVoucher(voucher),
    discount_amount: check.estimated_discount,
  };
}

async function recordVoucherUsageInTransaction({ voucherId, userId, orderId, discountAmount, client }) {
  return voucherModel.createVoucherUsage(
    { voucherId, userId, orderId, discountAmount },
    client
  );
}

async function refundVoucherInTransaction(orderId, client) {
  return voucherModel.refundVoucherUsageByOrderId(orderId, client);
}

function serializeAdminVoucher(voucher) {
  return {
    ...serializeVoucher(voucher),
    is_active: Boolean(voucher.is_active),
    computed_status: voucher.computed_status || (voucher.is_active ? 'ACTIVE' : 'INACTIVE'),
    reference_count: Number(voucher.reference_count || 0),
    updated_at: voucher.updated_at || null,
  };
}

function mapVoucherDbError(error) {
  if (error instanceof AppError) return error;
  if (error.code === '23505') {
    return new AppError('Mã giảm giá này đã tồn tại trên hệ thống !!!', 409);
  }
  if (error.code === '23514') {
    return new AppError(
      `Dữ liệu vi phạm ràng buộc DB (${error.constraint || 'CHECK'}). Vui lòng kiểm tra discount_type/giá trị !!!`,
      400
    );
  }
  if (error.code === '23503') {
    return new AppError(
      'Mã giảm giá đang được tham chiếu bởi đơn hàng, hãy chuyển sang Tạm ngưng thay vì xóa !!!',
      409
    );
  }
  return error;
}

async function getAdminVouchers(query = {}) {
  const filters = voucherDto.parseAdminVoucherFilterDto(query);
  const rows = await voucherModel.findAllVouchersForAdmin(filters);
  return {
    success: true,
    vouchers: rows.map(serializeAdminVoucher),
  };
}

async function createAdminVoucher(body = {}) {
  const dto = voucherDto.parseCreateVoucherDto(body);
  try {
    const created = await voucherModel.createVoucher(dto);
    return {
      success: true,
      message: `Đã tạo mã giảm giá ${created.code} thành công !!!`,
      voucher: serializeAdminVoucher(created),
    };
  } catch (error) {
    throw mapVoucherDbError(error);
  }
}

async function updateAdminVoucher(rawId, body = {}) {
  const voucherId = voucherDto.parseVoucherIdParam(rawId);
  const existing = await voucherModel.findVoucherById(voucherId);
  if (!existing) {
    throw new AppError('Không tìm thấy mã giảm giá !!!', 404);
  }

  const dto = voucherDto.parseUpdateVoucherDto(body, existing);
  try {
    const updated = await voucherModel.updateVoucherById(voucherId, dto);
    return {
      success: true,
      message: `Đã cập nhật mã giảm giá ${updated.code} !!!`,
      voucher: serializeAdminVoucher(updated),
    };
  } catch (error) {
    throw mapVoucherDbError(error);
  }
}

async function toggleAdminVoucher(rawId, body = {}) {
  const voucherId = voucherDto.parseVoucherIdParam(rawId);
  const existing = await voucherModel.findVoucherById(voucherId);
  if (!existing) {
    throw new AppError('Không tìm thấy mã giảm giá !!!', 404);
  }

  const nextActive =
    body && body.is_active !== undefined
      ? voucherDto.parseBooleanValue(body.is_active, !existing.is_active)
      : !existing.is_active;

  const updated = await voucherModel.toggleVoucherActive(voucherId, nextActive);
  return {
    success: true,
    message: nextActive
      ? `Đã kích hoạt lại mã ${updated.code} !!!`
      : `Đã tạm ngưng mã ${updated.code} !!!`,
    voucher: serializeAdminVoucher(updated),
  };
}

async function deleteAdminVoucher(rawId) {
  const voucherId = voucherDto.parseVoucherIdParam(rawId);
  const existing = await voucherModel.findVoucherById(voucherId);
  if (!existing) {
    throw new AppError('Không tìm thấy mã giảm giá !!!', 404);
  }

  const refCount = await voucherModel.countVoucherReferences(voucherId);
  if (refCount > 0) {
    throw new AppError(
      `Mã ${existing.code} đã được đơn hàng sử dụng nên không thể xóa. Vui lòng dùng nút Tạm ngưng!`,
      409
    );
  }

  try {
    await voucherModel.deleteVoucherById(voucherId);
    return {
      success: true,
      message: `Đã xóa mã giảm giá ${existing.code}.`,
    };
  } catch (error) {
    throw mapVoucherDbError(error);
  }
}

module.exports = {
  normalizeVoucherCode,
  getAvailableVouchers,
  validateVoucherPreview,
  applyVoucherInTransaction,
  recordVoucherUsageInTransaction,
  refundVoucherInTransaction,
  getAdminVouchers,
  createAdminVoucher,
  updateAdminVoucher,
  toggleAdminVoucher,
  deleteAdminVoucher,
};