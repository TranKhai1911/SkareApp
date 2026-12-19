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

module.exports = {
  getAvailableVouchers,
  validateVoucher,
};