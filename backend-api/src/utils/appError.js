/**
 * Lỗi nghiệp vụ/HTTP có mã trạng thái rõ ràng để error middleware xử lý tập trung.
 */
class AppError extends Error {
  constructor(message, statusCode = 500, extra = undefined) {
    super(message);
    this.statusCode = statusCode;
    this.extra = extra;
  }
}

module.exports = AppError;
