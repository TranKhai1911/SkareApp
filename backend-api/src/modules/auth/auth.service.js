const jwt = require('jsonwebtoken');
const crypto = require('crypto');
const { OAuth2Client } = require('google-auth-library');
const pool = require('../../config/db');
const env = require('../../config/env');
const AppError = require('../../utils/appError');
const { hashPassword, comparePassword } = require('../../utils/password');
const { sendOtpEmail } = require('../../utils/mail');
const authModel = require('./auth.model');
const { toUserResponse } = require('./auth.dto');

const OTP_TTL_MINUTES = 5;
const OTP_MAX_ATTEMPTS = 5;

function signToken(user) {
  return jwt.sign(
    { user_id: user.user_id, email: user.email, role: user.role },
    env.JWT_SECRET,
    { expiresIn: '30d' }
  );
}

function hashOtp(normalizedEmail, otp) {
  return crypto
    .createHmac('sha256', env.JWT_SECRET)
    .update(`${normalizedEmail}:${otp}`)
    .digest('hex');
}

function isOtpMatch(storedHash, normalizedEmail, candidateOtp) {
  const expectedBuf = Buffer.from(String(storedHash || ''), 'hex');
  const candidateBuf = Buffer.from(hashOtp(normalizedEmail, candidateOtp), 'hex');
  if (expectedBuf.length !== candidateBuf.length || expectedBuf.length === 0) {
    return false;
  }
  return crypto.timingSafeEqual(expectedBuf, candidateBuf);
}

async function register({ fullName, email, password, phone, role }) {
  const existing = await authModel.findIdByEmail(email);
  if (existing) {
    throw new AppError('Email này đã được sử dụng !!!', 409);
  }

  const passwordHash = await hashPassword(password);
  const user = await authModel.createUser({
    fullName,
    email,
    passwordHash,
    phone,
    role,
  });

  const token = signToken(user);
  return {
    message: 'Đăng ký tài khoản thành công !!!',
    token,
    user: toUserResponse(user),
  };
}

async function login({ email, password }) {
  const user = await authModel.findByEmail(email);
  if (!user) {
    throw new AppError('Email hoặc mật khẩu không chính xác !!!', 401);
  }

  const isMatch = await comparePassword(password, user.password);
  if (!isMatch) {
    throw new AppError('Email hoặc mật khẩu không chính xác !!!', 401);
  }

  if (user.is_active === false) {
    throw new AppError('Tài khoản của bạn đã bị khóa. Vui lòng liên hệ quản trị viên !!!', 403);
  }

  const token = signToken(user);
  return {
    message: 'Đăng nhập thành công !!!',
    token,
    user: toUserResponse(user),
  };
}

async function getMe(userId) {
  const user = await authModel.findById(userId);
  if (!user) {
    throw new AppError('Không tìm thấy người dùng này trên hệ thống !!!', 404);
  }
  return user;
}

async function forgotPassword({ email }) {
  const normalizedEmail = String(email || '').trim().toLowerCase();
  const user = await authModel.findByEmailIgnoreCase(normalizedEmail);
  if (!user) {
    throw new AppError('Email này chưa được đăng ký trên hệ thống !!!', 404);
  }

  const otp = crypto.randomInt(100000, 1000000).toString();
  const otpHash = hashOtp(normalizedEmail, otp);
  await authModel.upsertPasswordResetOtp({
    email: normalizedEmail,
    otpHash,
    expiresInMinutes: OTP_TTL_MINUTES,
  });

  try {
    const sentBySmtp = await sendOtpEmail({
      to: normalizedEmail,
      fullName: user.full_name,
      otp,
    });

    return {
      message: sentBySmtp
        ? 'Đã gửi mã xác thực gồm 6 số tới email của quý khách !!!'
        : 'Đã tạo mã OTP (xem mã trong Terminal server) !!!!',
    };
  } catch (error) {
    try {
      await authModel.deletePasswordResetOtp(normalizedEmail);
    } catch (_) {}
    console.error('Lỗi gửi OTP quên mật khẩu:', error);
    throw new AppError('Không thể gửi mã OTP qua email lúc này. Vui lòng thử lại sau !!!', 500);
  }
}

async function resetPassword({ email, otp, newPassword }) {
  const normalizedEmail = String(email || '').trim().toLowerCase();
  const normalizedOtp = String(otp || '').trim();

  const record = await authModel.findPasswordResetOtp(normalizedEmail);
  if (!record) {
    throw new AppError('Bạn chưa yêu cầu mã OTP hoặc mã đã hết hạn !!!', 400);
  }

  if (record.is_expired) {
    await authModel.deletePasswordResetOtp(normalizedEmail);
    throw new AppError('Mã OTP đã hết hạn (quá 5 phút). Vui lòng gửi lại mã mới !!!', 400);
  }

  if (Number(record.attempts) >= OTP_MAX_ATTEMPTS) {
    await authModel.deletePasswordResetOtp(normalizedEmail);
    throw new AppError('Bạn đã nhập sai mã OTP quá 5 lần. Vui lòng yêu cầu mã mới !!!', 400);
  }

  if (!isOtpMatch(record.otp_hash, normalizedEmail, normalizedOtp)) {
    const attempts = await authModel.incrementPasswordResetOtpAttempts(normalizedEmail);
    if (attempts >= OTP_MAX_ATTEMPTS) {
      await authModel.deletePasswordResetOtp(normalizedEmail);
      throw new AppError('Bạn đã nhập sai mã OTP quá 5 lần. Vui lòng yêu cầu mã mới !!!', 400);
    }
    throw new AppError(
      `Mã xác nhận (OTP) không chính xác (còn ${OTP_MAX_ATTEMPTS - attempts} lần thử) !!!`,
      400
    );
  }

  const user = await authModel.findByEmailIgnoreCase(normalizedEmail);
  if (!user) {
    await authModel.deletePasswordResetOtp(normalizedEmail);
    throw new AppError('Không tìm thấy tài khoản để cập nhật mật khẩu !!!', 404);
  }

  const isSameAsOld = await comparePassword(newPassword, user.password);
  if (isSameAsOld) {
    throw new AppError('Mật khẩu mới không được trùng với mật khẩu cũ đang sử dụng !!!', 400);
  }

  const passwordHash = await hashPassword(newPassword);
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    await authModel.updatePasswordById(user.user_id, passwordHash, client);
    await authModel.deletePasswordResetOtp(normalizedEmail, client);
    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }

  return { message: 'Đặt lại mật khẩu thành công, quý khách vui lòng đăng nhập lại !!!' };
}

async function changePassword(userId, { currentPassword, newPassword }) {
  const user = await authModel.findWithPasswordById(userId);
  if (!user) {
    throw new AppError('Không tìm thấy tài khoản trên hệ thống !!!', 404);
  }

  const isMatch = await comparePassword(currentPassword, user.password);
  if (!isMatch) {
    throw new AppError('Mật khẩu hiện tại không chính xác !!!', 401);
  }

  const isSameAsOld = await comparePassword(newPassword, user.password);
  if (isSameAsOld) {
    throw new AppError('Mật khẩu mới không được trùng với mật khẩu cũ đang sử dụng !!!', 400);
  }

  const passwordHash = await hashPassword(newPassword);
  await authModel.updatePasswordById(userId, passwordHash);

  return { message: 'Đổi mật khẩu thành công !!!' };
}

async function updateProfile(userId, { fullName, phone, avatar, updateAvatar }) {
  const user = await authModel.updateProfileById(userId, {
    fullName,
    phone,
    avatar,
    updateAvatar,
  });
  if (!user) {
    throw new AppError('Không tìm thấy tài khoản trên hệ thống !!!', 404);
  }

  return {
    message: 'Cập nhật thông tin cá nhân thành công !!!',
    user,
  };
}

// Google Login Method
async function loginWithGoogle({ idToken }) {
  const googleClientId = env.GOOGLE_CLIENT_ID || process.env.GOOGLE_CLIENT_ID;
  if (!googleClientId) {
    throw new AppError('Máy chủ chưa cấu hình GOOGLE_CLIENT_ID !!!', 500);
  }

  let payload;
  try {
    const client = new OAuth2Client(googleClientId);
    const ticket = await client.verifyIdToken({
      idToken,
      audience: googleClientId,
    });
    payload = ticket.getPayload();
  } catch (error) {
    throw new AppError('Phiên xác thực Google không hợp lệ hoặc đã hết hạn !!!', 401);
  }

  if (!payload || !payload.email) {
    throw new AppError('Không lấy được thông tin email từ tài khoản Google !!!', 400);
  }

  if (payload.email_verified === false) {
    throw new AppError('Email Google này chưa được xác minh !!!', 401);
  }

  const normalizedEmail = payload.email.trim().toLowerCase();
  let user = await authModel.findFullUserByEmailIgnoreCase(normalizedEmail);

  if (!user) {
    const randomPassword = crypto.randomBytes(24).toString('hex');
    const passwordHash = await hashPassword(randomPassword);
    const displayName =
      (payload.name && payload.name.trim()) || normalizedEmail.split('@')[0];

    user = await authModel.createUser({
      fullName: displayName,
      email: normalizedEmail,
      passwordHash,
      phone: null,
      role: 'CUSTOMER',
      avatar: payload.picture || null,
    });
  }

  if (user.is_active === false) {
    throw new AppError('Tài khoản của bạn đã bị khóa. Vui lòng liên hệ quản trị viên !!!', 403);
  }

  const token = signToken(user);
  return {
    message: 'Đăng nhập bằng Google thành công !!!',
    token,
    user: toUserResponse(user),
  };
}

module.exports = {
  register,
  login,
  getMe,
  forgotPassword,
  resetPassword,
  changePassword,
  updateProfile,
  loginWithGoogle,
};