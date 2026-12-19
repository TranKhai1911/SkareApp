const authDto = require('./auth.dto');
const authService = require('./auth.service');

async function register(req, res, next) {
  try {
    const dto = authDto.parseRegisterDto(req.body);
    const result = await authService.register(dto);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

async function login(req, res, next) {
  try {
    const dto = authDto.parseLoginDto(req.body);
    const result = await authService.login(dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function getMe(req, res, next) {
  try {
    const user = await authService.getMe(req.user.user_id);
    res.json(user);
  } catch (error) {
    next(error);
  }
}

async function forgotPassword(req, res, next) {
  try {
    const dto = authDto.parseForgotPasswordDto(req.body);
    const result = await authService.forgotPassword(dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function resetPassword(req, res, next) {
  try {
    const dto = authDto.parseResetPasswordDto(req.body);
    const result = await authService.resetPassword(dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function changePassword(req, res, next) {
  try {
    const dto = authDto.parseChangePasswordDto(req.body);
    const result = await authService.changePassword(req.user.user_id, dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function updateProfile(req, res, next) {
  try {
    const dto = authDto.parseUpdateProfileDto(req.body);
    const result = await authService.updateProfile(req.user.user_id, dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

// Google login method
async function googleLogin(req, res, next) {
  try {
    const dto = authDto.parseGoogleLoginDto(req.body);
    const result = await authService.loginWithGoogle(dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  register,
  login,
  getMe,
  forgotPassword,
  resetPassword,
  changePassword,
  updateProfile,
  googleLogin,
};
