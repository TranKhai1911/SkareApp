const env = require('../../config/env');
const orderDto = require('./order.dto');
const orderService = require('./order.service');

async function createOrder(req, res, next) {
  try {
    const dto = orderDto.parseCreateOrderDto(req.body, req.user);
    const result = await orderService.createOrder(dto);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

async function getOrders(req, res, next) {
  try {
    const filters = orderDto.parseOrderFilterDto(req.query);
    const orders = await orderService.getOrders(filters, req.user);
    res.json(orders);
  } catch (error) {
    next(error);
  }
}

async function cancelOrder(req, res, next) {
  try {
    const { reason } = orderDto.parseCancelOrderDto(req.body);
    const result = await orderService.cancelOrder(req.params.id, reason, req.user);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function getPaymentStatus(req, res, next) {
  try {
    const result = await orderService.getPaymentStatus(req.params.id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

function getSepayConfig(req, res) {
  res.json(orderService.getSepayConfig());
}

async function vietqrWebhook(req, res) {
  try {
    if (env.SEPAY_WEBHOOK_API_KEY) {
      const authHeader = String(req.headers.authorization || '').trim();
      const match = authHeader.match(/^(?:Apikey|Bearer)\s+(.+)$/i);
      const incomingKey = match ? match[1].trim() : '';
      if (!incomingKey || incomingKey !== env.SEPAY_WEBHOOK_API_KEY) {
        return res.status(401).json({ success: false, message: 'Unauthorized SePay webhook !!!' });
      }
    }

    const dto = orderDto.parseVietQRWebhookDto(req.body);
    const result = await orderService.processVietQRWebhook(dto);
    res.status(200).json(result);
  } catch (error) {
    console.error('Lỗi Webhook VietQR:', error);
    res.status(500).json({ success: false });
  }
}

async function updateOrderStatus(req, res, next) {
  try {
    const dto = orderDto.parseUpdateStatusDto(req.body);
    const result = await orderService.updateOrderStatus(req.params.id, dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function confirmOrderReceived(req, res, next) {
  try {
    const result = await orderService.confirmOrderReceived(req.params.id, req.user);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  createOrder,
  getOrders,
  cancelOrder,
  getPaymentStatus,
  getSepayConfig,
  vietqrWebhook,
  updateOrderStatus,
  confirmOrderReceived,
};
