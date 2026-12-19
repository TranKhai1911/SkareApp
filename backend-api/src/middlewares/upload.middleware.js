const fs = require('fs');
const path = require('path');
const multer = require('multer');
const env = require('../config/env');

/**
 * Tạo middleware multer lưu ảnh vào thư mục uploads/<subfolder>.
 */
function createImageUpload({ subfolder, filePrefix, maxFileSize }) {
  const uploadDir = path.join(env.UPLOADS_DIR, subfolder);
  if (!fs.existsSync(uploadDir)) {
    fs.mkdirSync(uploadDir, { recursive: true });
  }

  const storage = multer.diskStorage({
    destination: (req, file, cb) => cb(null, uploadDir),
    filename: (req, file, cb) => {
      const ext = path.extname(file.originalname) || '.jpg';
      cb(null, `${filePrefix}_${Date.now()}_${Math.round(Math.random() * 1e6)}${ext}`);
    },
  });

  return multer({
    storage,
    limits: { fileSize: maxFileSize },
  });
}

const uploadProductImage = createImageUpload({
  subfolder: 'products',
  filePrefix: 'prod',
  maxFileSize: 5 * 1024 * 1024,
});

const uploadScanImage = createImageUpload({
  subfolder: 'scans',
  filePrefix: 'scan',
  maxFileSize: 10 * 1024 * 1024,
});

const uploadAvatarImage = createImageUpload({
  subfolder: 'avatars',
  filePrefix: 'avatar',
  maxFileSize: 5 * 1024 * 1024,
});

module.exports = {
  createImageUpload,
  uploadProductImage,
  uploadScanImage,
  uploadAvatarImage,
};
