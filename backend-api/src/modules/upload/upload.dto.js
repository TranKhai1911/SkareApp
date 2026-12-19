const AppError = require('../../utils/appError');

function parseUploadedFileDto(req, missingFileMessage) {
  if (!req.file) {
    throw new AppError(missingFileMessage, 400);
  }
  return {
    filename: req.file.filename,
    originalName: req.file.originalname,
    size: req.file.size,
  };
}

function parseUploadProductImageDto(req) {
  return parseUploadedFileDto(req, 'Vui lòng chọn file ảnh sản phẩm !!!');
}

function parseUploadAvatarImageDto(req) {
  return parseUploadedFileDto(req, 'Vui lòng chọn file ảnh đại diện !!!');
}

function toUploadResponse(message, imageUrl) {
  return {
    message,
    image_url: imageUrl,
  };
}

function toUploadProductImageResponse(imageUrl) {
  return toUploadResponse('Tải ảnh sản phẩm lên thành công !!!', imageUrl);
}

function toUploadAvatarImageResponse(imageUrl) {
  return toUploadResponse('Tải ảnh đại diện lên thành công !!!', imageUrl);
}

module.exports = {
  parseUploadProductImageDto,
  parseUploadAvatarImageDto,
  toUploadProductImageResponse,
  toUploadAvatarImageResponse,
};
