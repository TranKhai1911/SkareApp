const jwt = require('jsonwebtoken');
const env = require('../config/env');

// Kiểm tra token đăng nhập bắt buộc
const verifyToken = (req, res, next) => {
  const authHeader = req.headers['authorization'];
  const token = authHeader && authHeader.split(' ')[1]; // Định dạng là: "Bearer <token>"

  if (!token) {
    return res.status(401).json({ message: 'Không tìm thấy token để xác thực !!!' });
  }

  try {
    const decoded = jwt.verify(token, env.JWT_SECRET);
    req.user = decoded; // Lưu { user_id, email, role } vào request
    next();
  } catch (error) {
    return res.status(403).json({ message: 'Token không hợp lệ hoặc đã hết hạn !!!' });
  }
};

// Kiểm tra quyền ADMIN (dùng cho Web Admin quản lý sản phẩm/đơn hàng)
const isAdmin = (req, res, next) => {
  if (!req.user) {
    return res.status(401).json({ message: 'Người dùng chưa xác thực !!!' });
  }
  if (req.user.role?.toUpperCase() !== 'ADMIN') {
    return res.status(403).json({ message: 'Yêu cầu truy cập bị từ chối: Vui lòng chứng minh quyền Admin !!!' });
  }
  next();
};

// Trích xuất user_id tùy chọn từ Bearer token (không chặn nếu chưa đăng nhập)
const optionalAuth = (req, res, next) => {
  req.optionalUserId = null;
  try {
    const authHeader = req.headers.authorization || '';
    if (!authHeader.startsWith('Bearer ')) {
      return next();
    }
    const token = authHeader.slice(7).trim();
    const decoded = env.JWT_SECRET
      ? jwt.verify(token, env.JWT_SECRET)
      : jwt.decode(token);
    req.optionalUserId = decoded?.user_id || decoded?.id || decoded?.userId || null;
  } catch {
    req.optionalUserId = null;
  }
  return next();
};

module.exports = { verifyToken, isAdmin, optionalAuth };
