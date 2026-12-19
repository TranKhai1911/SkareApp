const uploadDto = require('./upload.dto');
const uploadService = require('./upload.service');

function uploadProductImage(req, res, next) {
  try {
    const fileDto = uploadDto.parseUploadProductImageDto(req);
    const result = uploadService.saveProductImage(fileDto);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

function uploadAvatarImage(req, res, next) {
  try {
    const fileDto = uploadDto.parseUploadAvatarImageDto(req);
    const result = uploadService.saveAvatarImage(fileDto);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  uploadProductImage,
  uploadAvatarImage,
};
