const multer = require('multer');
const AppError = require('../utils/appError');

/**
 * Middleware xử lý lỗi tập trung cho toàn bộ ứng dụng.
 */
function errorHandler(err, req, res, next) {
  if (err instanceof AppError) {
    return res.status(err.statusCode).json({
      ...(err.extra || {}),
      message: err.message,
    });
  }

  if (err instanceof multer.MulterError) {
    return res.status(400).json({
      message: `Lỗi tải lên tập tin: ${err.message}`,
    });
  }

  console.error('Lỗi hệ thống:', err);
  return res.status(500).json({
    message: 'Máy chủ gặp lỗi trong quá trình xử lý !!!',
  });
}

module.exports = errorHandler;
