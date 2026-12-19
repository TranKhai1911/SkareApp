const AppError = require('../../utils/appError');

function parseCategoryDto(body = {}) {
  const { name } = body;
  if (!name || !name.trim()) {
    throw new AppError('Tên danh mục không được để trống !!!', 400);
  }
  return { name: name.trim() };
}

function parseBrandDto(body = {}) {
  const { name, logo_url } = body;
  if (!name || !name.trim()) {
    throw new AppError('Tên thương hiệu không được để trống !!!', 400);
  }
  return {
    name: name.trim(),
    logoUrl: logo_url || null,
  };
}

function parseProductFilterDto(query = {}) {
  const { skin_type, acne_level, category_id, brand_id, search } = query;
  return {
    skinType: skin_type || null,
    acneLevel: acne_level || null,
    categoryId: category_id || null,
    brandId: brand_id || null,
    search: search || null,
  };
}

function parseCreateProductDto(body = {}) {
  const {
    category_id,
    brand_id,
    name,
    price,
    original_price,
    stock,
    image_url,
    description,
    target_skin_type,
    target_acne_level,
  } = body;

  if (!name || price === undefined) {
    throw new AppError('Tên sản phẩm và giá bán là yêu cầu bắt buộc !!!', 400);
  }

  const finalOriginalPrice =
    original_price !== undefined && original_price !== null && original_price !== ''
      ? Number(original_price)
      : Number(price);

  return {
    categoryId: category_id || null,
    brandId: brand_id || null,
    name,
    price: Number(price),
    originalPrice: finalOriginalPrice,
    stock: stock || 0,
    imageUrl: image_url || null,
    description: description || null,
    targetSkinType: target_skin_type || 'All',
    targetAcneLevel: target_acne_level || 'Level_0',
  };
}

function parseUpdateProductDto(body = {}) {
  const {
    category_id,
    brand_id,
    name,
    price,
    original_price,
    stock,
    image_url,
    description,
    target_skin_type,
    target_acne_level,
  } = body;

  return {
    categoryId: category_id ?? null,
    brandId: brand_id ?? null,
    name: name ?? null,
    price: price ?? null,
    originalPrice: original_price ?? null,
    stock: stock ?? null,
    imageUrl: image_url ?? null,
    description: description ?? null,
    targetSkinType: target_skin_type ?? null,
    targetAcneLevel: target_acne_level ?? null,
  };
}

module.exports = {
  parseCategoryDto,
  parseBrandDto,
  parseProductFilterDto,
  parseCreateProductDto,
  parseUpdateProductDto,
};
