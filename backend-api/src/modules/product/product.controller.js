const productDto = require('./product.dto');
const productService = require('./product.service');

// --- Categories ---
async function getAllCategories(req, res, next) {
  try {
    const categories = await productService.getAllCategories();
    res.json(categories);
  } catch (error) {
    next(error);
  }
}

async function createCategory(req, res, next) {
  try {
    const dto = productDto.parseCategoryDto(req.body);
    const category = await productService.createCategory(dto);
    res.status(201).json(category);
  } catch (error) {
    next(error);
  }
}

async function deleteCategory(req, res, next) {
  try {
    const result = await productService.deleteCategory(req.params.id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

// --- Brands ---
async function getAllBrands(req, res, next) {
  try {
    const brands = await productService.getAllBrands();
    res.json(brands);
  } catch (error) {
    next(error);
  }
}

async function createBrand(req, res, next) {
  try {
    const dto = productDto.parseBrandDto(req.body);
    const brand = await productService.createBrand(dto);
    res.status(201).json(brand);
  } catch (error) {
    next(error);
  }
}

async function deleteBrand(req, res, next) {
  try {
    const result = await productService.deleteBrand(req.params.id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

// --- Products ---
async function getProducts(req, res, next) {
  try {
    const filters = productDto.parseProductFilterDto(req.query);
    const products = await productService.getProducts(filters);
    res.json(products);
  } catch (error) {
    next(error);
  }
}

async function getProductById(req, res, next) {
  try {
    const product = await productService.getProductById(req.params.id);
    res.json(product);
  } catch (error) {
    next(error);
  }
}

async function createProduct(req, res, next) {
  try {
    const dto = productDto.parseCreateProductDto(req.body);
    const result = await productService.createProduct(dto);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

async function updateProduct(req, res, next) {
  try {
    const dto = productDto.parseUpdateProductDto(req.body);
    const result = await productService.updateProduct(req.params.id, dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function deleteProduct(req, res, next) {
  try {
    const result = await productService.deleteProduct(req.params.id);
    res.json(result);
  } catch (error) {
    next(error);
  }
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
