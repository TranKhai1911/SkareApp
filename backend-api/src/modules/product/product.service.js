const AppError = require('../../utils/appError');
const productModel = require('./product.model');

// --- Categories ---
async function getAllCategories() {
  return productModel.findAllCategories();
}

async function createCategory({ name }) {
  return productModel.createCategory(name);
}

async function deleteCategory(id) {
  const deleted = await productModel.deleteCategoryById(id);
  if (!deleted) {
    throw new AppError('Không tìm thấy danh mục để xóa !!!', 404);
  }
  return { message: 'Xóa danh mục thành công !!!' };
}

// --- Brands ---
async function getAllBrands() {
  return productModel.findAllBrands();
}

async function createBrand(dto) {
  try {
    return await productModel.createBrand(dto);
  } catch (error) {
    console.error('Lỗi thêm thương hiệu:', error);
    throw new AppError('Thương hiệu đã tồn tại hoặc lỗi server !!!', 500);
  }
}

async function deleteBrand(id) {
  const deleted = await productModel.deleteBrandById(id);
  if (!deleted) {
    throw new AppError('Không tìm thấy thương hiệu để xóa !!!', 404);
  }
  return { message: 'Xóa thương hiệu thành công !!!' };
}

// --- Products ---
async function getProducts(filters) {
  return productModel.findAllProducts(filters);
}

async function getProductById(id) {
  const product = await productModel.findProductById(id);
  if (!product) {
    throw new AppError('Không tìm thấy sản phẩm nào !!!', 404);
  }
  return product;
}

async function createProduct(dto) {
  const product = await productModel.createProduct(dto);
  return {
    message: 'Thêm sản phẩm thành công !!!',
    product,
  };
}

async function updateProduct(id, dto) {
  const product = await productModel.updateProductById(id, dto);
  if (!product) {
    throw new AppError('Không tìm thấy sản phẩm nào để cập nhật !!!', 404);
  }
  return {
    message: 'Cập nhật sản phẩm thành công !!!',
    product,
  };
}

async function deleteProduct(id) {
  const deleted = await productModel.deleteProductById(id);
  if (!deleted) {
    throw new AppError('Không tìm thấy sản phẩm để xóa !!!', 404);
  }
  return { message: 'Xóa sản phẩm thành công !!!' };
}

module.exports = {
  getAllCategories,
  createCategory,
  deleteCategory,
  getAllBrands,
  createBrand,
  deleteBrand,
  getProducts,
  getProductById,
  createProduct,
  updateProduct,
  deleteProduct,
};
