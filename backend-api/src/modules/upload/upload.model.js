const path = require('path');
const env = require('../../config/env');

function buildImageUrl(subfolder, filename) {
  return `/uploads/${subfolder}/${filename}`;
}

function resolveImagePath(subfolder, filename) {
  return path.join(env.UPLOADS_DIR, subfolder, filename);
}

module.exports = {
  buildImageUrl,
  resolveImagePath,
};
