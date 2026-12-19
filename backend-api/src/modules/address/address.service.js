const pool = require('../../config/db');
const AppError = require('../../utils/appError');
const addressModel = require('./address.model');

async function getAddresses(userId) {
  return addressModel.findByUserId(userId);
}

async function createAddress(userId, dto) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    // Nếu người dùng chưa có địa chỉ nào thì ép lấy địa chỉ đầu tiên làm mặc định
    const total = await addressModel.countByUserId(userId, client);
    const shouldBeDefault = dto.isDefault || total === 0;

    if (shouldBeDefault) {
      await addressModel.clearDefaultByUserId(userId, client);
    }

    const address = await addressModel.createAddress(
      userId,
      { ...dto, isDefault: shouldBeDefault },
      client
    );

    await client.query('COMMIT');
    return {
      message: 'Thêm địa chỉ giao hàng mới thành công !!!',
      address,
    };
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

async function setDefaultAddress(userId, addressId) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    await addressModel.clearDefaultByUserId(userId, client);
    const address = await addressModel.setDefaultByIdAndUserId(addressId, userId, client);

    if (!address) {
      await client.query('ROLLBACK');
      throw new AppError('Không tìm thấy địa chỉ giao hàng này !!!', 404);
    }

    await client.query('COMMIT');
    return {
      message: 'Đã cập nhật địa chỉ mặc định!',
      address,
    };
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

async function deleteAddress(userId, addressId) {
  const deleted = await addressModel.deleteByIdAndUserId(addressId, userId);
  if (!deleted) {
    throw new AppError('Không tìm thấy địa chỉ cần xóa !!!', 404);
  }

  // Nếu vừa xóa địa chỉ mặc định thì tự động đưa địa chỉ mới nhất lên làm mặc định
  if (deleted.is_default) {
    await addressModel.setLatestAsDefault(userId);
  }

  return { message: 'Xóa địa chỉ giao hàng thành công !!!' };
}

module.exports = {
  getAddresses,
  createAddress,
  setDefaultAddress,
  deleteAddress,
};
