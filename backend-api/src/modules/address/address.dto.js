const AppError = require('../../utils/appError');

function parseCreateAddressDto(body = {}) {
  const {
    recipient_name,
    recipient_phone,
    province,
    district,
    ward,
    street_address,
    address_type,
    is_default,
  } = body;

  if (!province || !district || !ward || !street_address) {
    throw new AppError(
      'Vui lòng nhập đầy đủ Tỉnh/Thành phố, Quận/Huyện, Phường/Xã và Số nhà/Tên đường !!!',
      400
    );
  }

  return {
    recipientName: recipient_name || null,
    recipientPhone: recipient_phone || null,
    province: province.trim(),
    district: district.trim(),
    ward: ward.trim(),
    streetAddress: street_address.trim(),
    addressType: address_type === 'Công ty' ? 'Công ty' : 'Nhà riêng',
    isDefault: Boolean(is_default),
  };
}

module.exports = {
  parseCreateAddressDto,
};
