const voucherService = require('./voucher.service');

async function getAvailableVouchers(req, res, next) {
  try {
    const result = await voucherService.getAvailableVouchers(
      req.user.user_id,
      req.query.subtotal
    );
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function validateVoucher(req, res, next) {
  try {
    const result = await voucherService.validateVoucherPreview(
      req.user.user_id,
      req.body?.code,
      req.body?.items
    );
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function getAdminVouchers(req, res, next) {
  try {
    const result = await voucherService.getAdminVouchers(req.query);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function createAdminVoucher(req, res, next) {
  try {
    const result = await voucherService.createAdminVoucher(req.body);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

async function updateAdminVoucher(req, res, next) {
  try {
    const result = await voucherService.updateAdminVoucher(req.params.id, req.body);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function toggleAdminVoucher(req, res, next) {
  try {
    const result = await voucherService.toggleAdminVoucher(req.params.id, req.body);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function deleteAdminVoucher(req, res, next) {
  try {
    const result = await voucherService.deleteAdminVoucher(req.params.id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  getAvailableVouchers,
  validateVoucher,
  getAdminVouchers,
  createAdminVoucher,
  updateAdminVoucher,
  toggleAdminVoucher,
  deleteAdminVoucher,
};