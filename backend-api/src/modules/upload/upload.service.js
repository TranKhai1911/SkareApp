const uploadModel = require('./upload.model');
const {
  toUploadProductImageResponse,
  toUploadAvatarImageResponse,
} = require('./upload.dto');

function saveProductImage(fileDto) {
  const imageUrl = uploadModel.buildImageUrl('products', fileDto.filename);
  return toUploadProductImageResponse(imageUrl);
}

function saveAvatarImage(fileDto) {
  const imageUrl = uploadModel.buildImageUrl('avatars', fileDto.filename);
  return toUploadAvatarImageResponse(imageUrl);
}

module.exports = {
  saveProductImage,
  saveAvatarImage,
};
