const bcrypt = require('bcryptjs');

/**
 * Kiểm tra cấu trúc mật khẩu thống nhất toàn hệ thống.
 */
function validatePassword(password) {
  if (!password || password.length < 8) {
    return 'Mật khẩu phải có tối thiểu 8 ký tự !!!';
  }
  if (!/[A-Z]/.test(password) || !/[a-z]/.test(password) || !/[0-9]/.test(password)) {
    return 'Mật khẩu phải bao gồm ít nhất 1 chữ hoa, 1 chữ thường và 1 chữ số !!!';
  }
  return null;
}

async function hashPassword(plainPassword) {
  const salt = await bcrypt.genSalt(10);
  return bcrypt.hash(plainPassword, salt);
}

function comparePassword(plainPassword, hashedPassword) {
  return bcrypt.compare(plainPassword, hashedPassword);
}

module.exports = {
  validatePassword,
  hashPassword,
  comparePassword,
};
