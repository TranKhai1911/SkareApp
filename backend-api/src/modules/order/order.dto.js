const AppError = require('../../utils/appError');

const VALID_STATUSES = ['PENDING', 'PROCESSING', 'SHIPPING', 'DELIVERED', 'CANCELLED'];

function parseCreateOrderDto(body = {}, currentUser = {}) {
  const {
    items,
    address,
    user_id,
    payment_method,
    payment_status,
    voucher_code,
    note,
  } = body;

  if (!Array.isArray(items) || items.length === 0) {
    throw new AppError('Danh sách sản phẩm đặt hàng không được để trống !!!', 400);
  }

  const itemMap = new Map();
  for (const item of items) {
    const productId = Number(item.product_id);
    const quantity = Number(item.quantity);
    if (!Number.isInteger(productId) || productId <= 0 || !Number.isInteger(quantity) || quantity <= 0) {
      throw new AppError('Thông tin sản phẩm hoặc số lượng không hợp lệ !!!', 400);
    }
    itemMap.set(productId, (itemMap.get(productId) || 0) + quantity);
  }

  const parsedItems = Array.from(itemMap.entries())
    .sort((a, b) => a[0] - b[0])
    .map(([productId, quantity]) => ({ productId, quantity }));

  const isUserAdmin = currentUser.role?.toUpperCase() === 'ADMIN';
  const targetUserId = isUserAdmin && user_id ? user_id : currentUser.user_id;

  const safePaymentStatus =
    isUserAdmin && payment_status && String(payment_status).trim()
      ? String(payment_status).trim().toUpperCase()
      : 'UNPAID';

  const normalizedVoucherCode =
    voucher_code && String(voucher_code).trim()
      ? String(voucher_code).trim().toUpperCase()
      : null;

  return {
    targetUserId,
    items: parsedItems,
    address: (address && String(address).trim()) || 'Mua tại quầy (POS)',
    paymentMethod: (payment_method && String(payment_method).trim()) || 'COD',
    paymentStatus: safePaymentStatus,
    voucherCode: normalizedVoucherCode,
    note: note && String(note).trim() ? String(note).trim() : null,
  };
}

function parseOrderFilterDto(query = {}) {
  const { status, search } = query;
  const upperStatus = status ? status.toUpperCase() : null;

  return {
    status: upperStatus && VALID_STATUSES.includes(upperStatus) ? upperStatus : null,
    search: search && search.trim() ? search.trim() : null,
  };
}

function parseCancelOrderDto(body = {}) {
  return {
    reason:
      (body?.cancel_reason && String(body.cancel_reason).trim()) ||
      'Khách hàng hủy đơn',
  };
}

function parseVietQRWebhookDto(body = {}) {
  const rawContent = [body?.code, body?.content, body?.description]
    .filter(Boolean)
    .join(' ')
    .toUpperCase();
  const amount = Number(body?.transferAmount || body?.amount || 0);
  const transferType = body?.transferType
    ? String(body.transferType).trim().toLowerCase()
    : null;
  const match = rawContent.match(/SKR\s*(\d+)/);

  return {
    orderId: match ? Number(match[1]) : null,
    amount,
    transferType,
    transactionId: body?.id || body?.referenceCode || null,
  };
}

function parseUpdateStatusDto(body = {}) {
  const nextStatus =
    body?.status !== undefined && body?.status !== null
      ? String(body.status).trim().toUpperCase()
      : '';
  const nextPaymentStatus =
    body?.payment_status && String(body.payment_status).trim()
      ? String(body.payment_status).trim().toUpperCase()
      : null;
  const cancelReason =
    body?.cancel_reason && String(body.cancel_reason).trim()
      ? String(body.cancel_reason).trim()
      : null;

  if (!nextStatus || !VALID_STATUSES.includes(nextStatus)) {
    throw new AppError(
      `Trạng thái không hợp lệ. Chỉ chấp nhận: ${VALID_STATUSES.join(', ')} !!!`,
      400
    );
  }

  return {
    nextStatus,
    nextPaymentStatus,
    cancelReason,
  };
}

module.exports = {
  VALID_STATUSES,
  parseCreateOrderDto,
  parseOrderFilterDto,
  parseCancelOrderDto,
  parseVietQRWebhookDto,
  parseUpdateStatusDto,
};