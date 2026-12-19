const pool = require('../../config/db');
const env = require('../../config/env');
const AppError = require('../../utils/appError');
const orderModel = require('./order.model');
const voucherService = require('../voucher/voucher.service');

async function refundOrderStock(orderId, client) {
  const items = await orderModel.findOrderItems(orderId, client);
  items.sort((a, b) => Number(a.product_id || 0) - Number(b.product_id || 0));

  for (const item of items) {
    const qty = Number(item.quantity);
    if (item.product_id != null && Number.isInteger(qty) && qty > 0) {
      await orderModel.incrementProductStock(item.product_id, qty, client);
    }
  }
}

async function createOrder(dto) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    let subtotal = 0;
    const resolvedItems = [];

    for (const item of dto.items) {
      const product = await orderModel.findProductForUpdate(item.productId, client);
      if (!product) {
        throw new AppError(`Không tìm thấy sản phẩm ID ${item.productId} !!!`, 404);
      }

      if (product.stock < item.quantity) {
        throw new AppError(
          `Sản phẩm "${product.name}" chỉ còn ${product.stock} trong kho !!!`,
          400
        );
      }

      const unitPrice = Number(product.price);
      subtotal += unitPrice * item.quantity;

      await orderModel.decrementProductStock(item.productId, item.quantity, client);

      resolvedItems.push({
        product_id: item.productId,
        product_name: product.name,
        quantity: item.quantity,
        unit_price: unitPrice,
      });
    }

    const roundedSubtotal = Math.round(subtotal);
    const appliedVoucher = await voucherService.applyVoucherInTransaction({
      code: dto.voucherCode,
      userId: dto.targetUserId,
      subtotal: roundedSubtotal,
      client,
    });

    const discountAmount = appliedVoucher ? appliedVoucher.discount_amount : 0;
    const finalTotal = Math.max(0, roundedSubtotal - discountAmount);

    const order = await orderModel.createOrder(
      {
        userId: dto.targetUserId,
        totalAmount: finalTotal,
        address: dto.address,
        paymentMethod: dto.paymentMethod,
        paymentStatus: dto.paymentStatus,
        note: dto.note,
        voucherId: appliedVoucher ? appliedVoucher.voucher_id : null,
        voucherCode: appliedVoucher ? appliedVoucher.code : null,
        discountAmount,
      },
      client
    );

    for (const item of resolvedItems) {
      await orderModel.createOrderItem(
        {
          orderId: order.order_id,
          productId: item.product_id,
          quantity: item.quantity,
          unitPrice: item.unit_price,
        },
        client
      );
    }

    if (appliedVoucher) {
      await voucherService.recordVoucherUsageInTransaction({
        voucherId: appliedVoucher.voucher_id,
        userId: dto.targetUserId,
        orderId: order.order_id,
        discountAmount,
        client,
      });
    }

    await client.query('COMMIT');
    return {
      message: 'Đặt hàng thành công !!!',
      order,
      items: resolvedItems,
      subtotal: roundedSubtotal,
      discount_amount: discountAmount,
      total_amount: finalTotal,
      voucher: appliedVoucher,
    };
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

async function getOrders(filters, currentUser) {
  const isUserAdmin = currentUser.role?.toUpperCase() === 'ADMIN';
  return orderModel.findOrders(filters, {
    isUserAdmin,
    userId: currentUser.user_id,
  });
}

async function cancelOrder(orderId, reason, currentUser) {
  const isUserAdmin = currentUser.role?.toUpperCase() === 'ADMIN';
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    const order = await orderModel.findOrderForUpdate(orderId, client);
    if (!order) {
      throw new AppError('Không tìm thấy đơn hàng !!!', 404);
    }

    if (!isUserAdmin && Number(order.user_id) !== Number(currentUser.user_id)) {
      throw new AppError('Bạn không có quyền hủy đơn hàng này !!!', 403);
    }

    if (order.status !== 'PENDING') {
      throw new AppError('Chỉ có thể hủy đơn hàng đang chờ xác nhận !!!', 400);
    }

    await refundOrderStock(orderId, client);

    const updatedOrder = await orderModel.cancelOrderById(orderId, reason, client);
    await voucherService.refundVoucherInTransaction(orderId, client);

    await client.query('COMMIT');
    return {
      message: 'Đã hủy đơn hàng và hoàn tồn kho thành công !!!',
      order: updatedOrder,
    };
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

async function getPaymentStatus(orderId) {
  const order = await orderModel.findPaymentStatusById(orderId);
  if (!order) {
    throw new AppError('Không tìm thấy đơn hàng !!!', 404);
  }
  return order;
}

function getSepayConfig() {
  return {
    bank_code: env.SEPAY_BANK_CODE,
    bank_name: env.SEPAY_BANK_NAME,
    account_number: env.SEPAY_ACCOUNT_NUMBER,
    account_name: env.SEPAY_ACCOUNT_NAME,
    transfer_prefix: 'SKR',
  };
}

async function processVietQRWebhook({ orderId, amount, transferType }) {
  if (transferType && transferType !== 'in') {
    return {
      success: true,
      message: 'Bỏ qua giao dịch tiền ra !!!',
    };
  }

  if (!orderId) {
    return {
      success: true,
      message: 'Không tìm thấy mã đơn SKR trong nội dung thanh toán !!!',
    };
  }

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    const order = await orderModel.findOrderForWebhook(orderId, client);
    if (!order) {
      await client.query('COMMIT');
      return { success: true, message: 'Mã đơn hàng không tồn tại !!!' };
    }

    if (order.status === 'CANCELLED') {
      await client.query('COMMIT');
      return { success: true, order_id: orderId, message: 'Đơn hàng đã bị hủy trước đó !!!' };
    }

    if (order.payment_status === 'PAID') {
      await client.query('COMMIT');
      return {
        success: true,
        order_id: orderId,
        payment_status: order.payment_status,
        status: order.status,
        message: 'Đơn hàng đã được thanh toán trước đó !!!',
      };
    }

    if (amount < Number(order.total_amount)) {
      await client.query('COMMIT');
      return {
        success: true,
        order_id: orderId,
        message: 'Số tiền chuyển khoản chưa đủ tổng giá trị đơn hàng !!!',
      };
    }

    const updated = await orderModel.markOrderAsPaid(orderId, client);
    await client.query('COMMIT');

    return {
      success: true,
      order_id: orderId,
      payment_status: updated?.payment_status || 'PAID',
      status: updated?.status || 'PROCESSING',
    };
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

async function updateOrderStatus(rawOrderId, { nextStatus, nextPaymentStatus, cancelReason } = {}) {
  const orderId = Number(rawOrderId);
  if (!Number.isInteger(orderId) || orderId <= 0) {
    throw new AppError('Mã đơn hàng không hợp lệ !!!', 400);
  }

  const normalizedPaymentStatus = nextPaymentStatus
    ? String(nextPaymentStatus).trim().toUpperCase()
    : null;

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    const currentOrder = await orderModel.findOrderForUpdate(orderId, client);
    if (!currentOrder) {
      throw new AppError('Không tìm thấy đơn hàng !!!', 404);
    }

    const currentStatus = String(currentOrder.status || '').toUpperCase();
    const targetStatus = nextStatus
      ? String(nextStatus).trim().toUpperCase()
      : currentStatus;

    if (currentStatus === 'CANCELLED' && targetStatus !== 'CANCELLED') {
      throw new AppError(
        'Đơn hàng đã bị hủy và đã hoàn tồn kho, không thể chuyển lại trạng thái khác !!!',
        400
      );
    }

    if (currentStatus === 'CANCELLED' && targetStatus === 'CANCELLED') {
      const updatedOrder = normalizedPaymentStatus
        ? await orderModel.updateOrderStatus(orderId, 'CANCELLED', normalizedPaymentStatus, client)
        : currentOrder;
      await client.query('COMMIT');
      return {
        message: 'Đơn hàng đã ở trạng thái Đã hủy trước đó (không hoàn kho lặp lại) !!!',
        order: updatedOrder,
      };
    }

    if (currentStatus === 'DELIVERED' && targetStatus === 'CANCELLED') {
      throw new AppError('Không thể hủy đơn hàng đã giao thành công !!!', 400);
    }

    if (targetStatus === 'CANCELLED') {
      await refundOrderStock(orderId, client);
      await voucherService.refundVoucherInTransaction(orderId, client);
      const updatedOrder = await orderModel.cancelOrderByAdmin(
        orderId,
        normalizedPaymentStatus,
        cancelReason,
        client
      );
      await client.query('COMMIT');
      return {
        message: currentOrder.voucher_id
          ? 'Đã hủy đơn hàng, hoàn tồn kho và hoàn lượt mã giảm giá thành công !!!'
          : 'Đã hủy đơn hàng và hoàn tồn kho thành công !!!',
        order: updatedOrder,
      };
    }

    const updatedOrder = await orderModel.updateOrderStatus(
      orderId,
      targetStatus,
      normalizedPaymentStatus,
      client
    );
    await client.query('COMMIT');
    return {
      message: 'Cập nhật trạng thái đơn hàng thành công !!!',
      order: updatedOrder,
    };
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

async function confirmOrderReceived(rawOrderId, currentUser) {
  const orderId = Number(rawOrderId);
  if (!Number.isInteger(orderId) || orderId <= 0) {
    throw new AppError('Mã đơn hàng không hợp lệ !!!', 400);
  }

  const isUserAdmin = currentUser.role?.toUpperCase() === 'ADMIN';
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    const order = await orderModel.findOrderForUpdate(orderId, client);
    if (!order) {
      throw new AppError('Không tìm thấy đơn hàng !!!', 404);
    }

    if (!isUserAdmin && Number(order.user_id) !== Number(currentUser.user_id)) {
      throw new AppError('Bạn không có quyền xác nhận đơn hàng này !!!', 403);
    }

    if (order.status !== 'SHIPPING') {
      throw new AppError(
        'Chỉ có thể xác nhận đã nhận hàng khi đơn đang ở trạng thái Đang vận chuyển !!!',
        400
      );
    }

    const updatedOrder = await orderModel.confirmOrderReceivedById(orderId, client);
    await client.query('COMMIT');

    return {
      message: 'Cảm ơn quý khách đã xác nhận nhận hàng !!!',
      order: updatedOrder,
    };
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

module.exports = {
  createOrder,
  getOrders,
  cancelOrder,
  getPaymentStatus,
  getSepayConfig,
  processVietQRWebhook,
  updateOrderStatus,
  confirmOrderReceived,
};