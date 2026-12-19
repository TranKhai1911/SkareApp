const addressDto = require('./address.dto');
const addressService = require('./address.service');

async function getAddresses(req, res, next) {
  try {
    const addresses = await addressService.getAddresses(req.user.user_id);
    res.json(addresses);
  } catch (error) {
    next(error);
  }
}

async function createAddress(req, res, next) {
  try {
    const dto = addressDto.parseCreateAddressDto(req.body);
    const result = await addressService.createAddress(req.user.user_id, dto);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

async function setDefaultAddress(req, res, next) {
  try {
    const result = await addressService.setDefaultAddress(req.user.user_id, req.params.id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function deleteAddress(req, res, next) {
  try {
    const result = await addressService.deleteAddress(req.user.user_id, req.params.id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  getAddresses,
  createAddress,
  setDefaultAddress,
  deleteAddress,
};
