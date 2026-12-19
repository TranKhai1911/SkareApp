const AppError = require('../../utils/appError');
const { validatePassword } = require('../../utils/password');

function assertValidPassword(password) {
  const passError = validatePassword(password);
  if (passError) {
    throw new AppError(passError, 400);
  }
}

function parseRegisterDto(body = {}) {
  const { full_name, email, password, phone, role } = body;
  if (!full_name || !email || !password) {
    throw new AppError('Vui lòng nhập đầy đủ họ tên, email và mật khẩu !!!', 400);
  }
  assertValidPassword(password);

  return {
    fullName: full_name,
    email,
    password,
    phone: phone || null,
    role: role === 'ADMIN' ? 'ADMIN' : 'CUSTOMER',
  };
}

function parseLoginDto(body = {}) {
  const { email, password } = body;
  if (!email || !password) {
    throw new AppError('Vui lòng nhập email và mật khẩu !!!', 400);
  }
  return { email, password };
}

function parseForgotPasswordDto(body = {}) {
  const { email } = body;
  if (!email) {
    throw new AppError('Vui lòng nhập địa chỉ email !!!', 400);
  }
  return { email: email.trim().toLowerCase() };
}

function parseResetPasswordDto(body = {}) {
  const { email, otp, new_password } = body;
  if (!email || !otp || !new_password) {
    throw new AppError('Vui lòng nhập đầy đủ Email, mã OTP và mật khẩu mới !!!', 400);
  }
  assertValidPassword(new_password);

  return {
    email: email.trim().toLowerCase(),
    otp: otp.trim(),
    newPassword: new_password,
  };
}

function parseChangePasswordDto(body = {}) {
  const { current_password, new_password } = body;
  if (!current_password || !new_password) {
    throw new AppError('Vui lòng nhập đầy đủ mật khẩu hiện tại và mật khẩu mới !!!', 400);
  }
  assertValidPassword(new_password);

  if (current_password === new_password) {
    throw new AppError('Mật khẩu mới không được trùng với mật khẩu hiện tại !!!', 400);
  }

  return {
    currentPassword: current_password,
    newPassword: new_password,
  };
}

function parseUpdateProfileDto(body = {}) {
  const { full_name, phone, avatar } = body;
  if (!full_name || !full_name.trim()) {
    throw new AppError('Họ và tên không được để trống !!!', 400);
  }

  const hasAvatarField = Object.prototype.hasOwnProperty.call(body, 'avatar');
  const normalizedAvatar = hasAvatarField
    ? (typeof avatar === 'string' && avatar.trim() ? avatar.trim() : null)
    : undefined;

  return {
    fullName: full_name.trim(),
    phone: phone && phone.trim() ? phone.trim() : null,
    avatar: normalizedAvatar,
    updateAvatar: hasAvatarField,
  };
}

function toUserResponse(user) {
  if (!user) return null;
  const { password, ...safeUser } = user;
  return safeUser;
}

function parseGoogleLoginDto(body = {}) {
  const idToken = body.id_token || body.idToken;
  if (!idToken || typeof idToken !== 'string' || !idToken.trim()) {
    throw new AppError('Thiếu mã xác thực từ Google (idToken) !!!', 400);
  }
  return { idToken: idToken.trim() };
}

module.exports = {
  parseRegisterDto,
  parseLoginDto,
  parseForgotPasswordDto,
  parseResetPasswordDto,
  parseChangePasswordDto,
  parseUpdateProfileDto,
  toUserResponse,
  parseGoogleLoginDto,
};
