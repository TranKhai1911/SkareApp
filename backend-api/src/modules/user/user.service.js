const AppError = require('../../utils/appError');
const userModel = require('./user.model');

async function getAllUsers(search) {
  return userModel.findAllUsers(search);
}

async function updateUser(targetUserId, currentAdminId, body = {}) {
  const existing = await userModel.findUserById(targetUserId);
  if (!existing) {
    throw new AppError('Không tìm thấy người dùng trên hệ thống !!!', 404);
  }

  const fullName = (body.full_name || '').trim();
  const email = (body.email || '').trim().toLowerCase();
  const phone = body.phone && body.phone.trim() ? body.phone.trim() : null;
  const role = (body.role || existing.role || 'CUSTOMER').toUpperCase() === 'ADMIN' ? 'ADMIN' : 'CUSTOMER';
  const isActive = typeof body.is_active === 'boolean' ? body.is_active : existing.is_active;

  if (!fullName || !email) {
    throw new AppError('Vui lòng nhập đầy đủ họ tên và email !!!', 400);
  }

  if (Number(targetUserId) === Number(currentAdminId)) {
    if (!isActive) {
      throw new AppError('Bạn không thể tự khóa tài khoản Admin đang đăng nhập !!!', 400);
    }
    if (role !== 'ADMIN') {
      throw new AppError('Bạn không thể tự hạ quyền Admin của chính mình !!!', 400);
    }
  }

  const emailTaken = await userModel.findByEmailExcludeId(email, targetUserId);
  if (emailTaken) {
    throw new AppError('Email này đã được sử dụng bởi tài khoản khác !!!', 409);
  }

  const updated = await userModel.updateUserById(targetUserId, {
    fullName,
    email,
    phone,
    role,
    isActive,
  });

  return {
    message: 'Cập nhật thông tin tài khoản thành công !!!',
    user: updated,
  };
}

async function deleteUser(targetUserId, currentAdminId) {
  if (Number(targetUserId) === Number(currentAdminId)) {
    throw new AppError('Bạn không thể tự xóa tài khoản Admin đang đăng nhập !!!', 400);
  }

  const existing = await userModel.findUserById(targetUserId);
  if (!existing) {
    throw new AppError('Không tìm thấy tài khoản cần xóa !!!', 404);
  }

  const orderCount = await userModel.countOrdersByUserId(targetUserId);
  if (orderCount > 0) {
    throw new AppError(
      `Tài khoản này đã có ${orderCount} đơn hàng. Vui lòng chuyển trạng thái sang "Đã khóa" thay vì xóa để bảo toàn lịch sử doanh thu !!!`,
      400
    );
  }

  await userModel.deleteUserWithRelations(targetUserId);
  return { message: 'Đã xóa tài khoản khỏi hệ thống !!!' };
}

module.exports = {
  getAllUsers,
  updateUser,
  deleteUser,
};