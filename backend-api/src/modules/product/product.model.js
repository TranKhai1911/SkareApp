const pool = require('../../config/db');

const PRODUCT_BASE_SELECT = `
  SELECT p.*,
         c.name AS category_name,
         b.name AS brand_name,
         b.logo_url AS brand_logo_url,
         COALESCE(s.sold_count, 0)::int AS sold_count
  FROM product_catalog.products p
  LEFT JOIN product_catalog.categories c ON p.category_id = c.category_id
  LEFT JOIN product_catalog.brands b ON p.brand_id = b.brand_id
  LEFT JOIN (
    SELECT oi.product_id, SUM(oi.quantity) AS sold_count
    FROM sales_management.order_items oi
    JOIN sales_management.orders o ON oi.order_id = o.order_id
    WHERE o.status != 'CANCELLED'
    GROUP BY oi.product_id
  ) s ON p.product_id = s.product_id
`;

// --- Categories ---
async function findAllCategories(db = pool) {
  const result = await db.query(
    'SELECT * FROM product_catalog.categories ORDER BY category_id ASC'
  );
  return result.rows;
}

async function createCategory(name, db = pool) {
  const result = await db.query(
    'INSERT INTO product_catalog.categories (name) VALUES ($1) RETURNING *',
    [name]
  );
  return result.rows[0];
}

async function deleteCategoryById(id, db = pool) {
  const result = await db.query(
    'DELETE FROM product_catalog.categories WHERE category_id = $1 RETURNING category_id',
    [id]
  );
  return result.rows[0] || null;
}

// --- Brands ---
async function findAllBrands(db = pool) {
  const result = await db.query(
    'SELECT * FROM product_catalog.brands ORDER BY brand_id ASC'
  );
  return result.rows;
}

async function createBrand({ name, logoUrl }, db = pool) {
  const result = await db.query(
    'INSERT INTO product_catalog.brands (name, logo_url) VALUES ($1, $2) RETURNING *',
    [name, logoUrl]
  );
  return result.rows[0];
}

async function deleteBrandById(id, db = pool) {
  const result = await db.query(
    'DELETE FROM product_catalog.brands WHERE brand_id = $1 RETURNING brand_id',
    [id]
  );
  return result.rows[0] || null;
}

// --- Products ---
async function findAllProducts(filters, db = pool) {
  let query = `${PRODUCT_BASE_SELECT} WHERE 1=1`;
  const values = [];
  let paramIndex = 1;

  if (filters.skinType) {
    query += ` AND (p.target_skin_type ILIKE $${paramIndex} OR p.target_skin_type ILIKE 'All')`;
    values.push(filters.skinType);
    paramIndex++;
  }

  if (filters.acneLevel) {
    query += ` AND p.target_acne_level ILIKE $${paramIndex}`;
    values.push(filters.acneLevel);
    paramIndex++;
  }

  if (filters.categoryId) {
    query += ` AND p.category_id = $${paramIndex}`;
    values.push(filters.categoryId);
    paramIndex++;
  }

  if (filters.brandId) {
    query += ` AND p.brand_id = $${paramIndex}`;
    values.push(filters.brandId);
    paramIndex++;
  }

  if (filters.search) {
    query += ` AND (p.name ILIKE $${paramIndex} OR b.name ILIKE $${paramIndex})`;
    values.push(`%${filters.search}%`);
    paramIndex++;
  }

  query += ' ORDER BY p.product_id DESC';

  const result = await db.query(query, values);
  return result.rows;
}

async function findProductById(id, db = pool) {
  const result = await db.query(
    `${PRODUCT_BASE_SELECT} WHERE p.product_id = $1`,
    [id]
  );
  return result.rows[0] || null;
}

async function createProduct(data, db = pool) {
  const result = await db.query(
    `INSERT INTO product_catalog.products
     (category_id, brand_id, name, price, original_price, stock, image_url, description, target_skin_type, target_acne_level)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
     RETURNING *`,
    [
      data.categoryId,
      data.brandId,
      data.name,
      data.price,
      data.originalPrice,
      data.stock,
      data.imageUrl,
      data.description,
      data.targetSkinType,
      data.targetAcneLevel,
    ]
  );
  return result.rows[0];
}

async function updateProductById(id, data, db = pool) {
  const result = await db.query(
    `UPDATE product_catalog.products
     SET category_id = COALESCE($1, category_id),
         brand_id = COALESCE($2, brand_id),
         name = COALESCE($3, name),
         price = COALESCE($4, price),
         original_price = COALESCE($5, original_price),
         stock = COALESCE($6, stock),
         image_url = COALESCE($7, image_url),
         description = COALESCE($8, description),
         target_skin_type = COALESCE($9, target_skin_type),
         target_acne_level = COALESCE($10, target_acne_level)
     WHERE product_id = $11
     RETURNING *`,
    [
      data.categoryId,
      data.brandId,
      data.name,
      data.price,
      data.originalPrice,
      data.stock,
      data.imageUrl,
      data.description,
      data.targetSkinType,
      data.targetAcneLevel,
      id,
    ]
  );
  return result.rows[0] || null;
}

async function deleteProductById(id, db = pool) {
  const result = await db.query(
    'DELETE FROM product_catalog.products WHERE product_id = $1 RETURNING product_id',
    [id]
  );
  return result.rows[0] || null;
}

module.exports = {
  findAllCategories,
  createCategory,
  deleteCategoryById,
  findAllBrands,
  createBrand,
  deleteBrandById,
  findAllProducts,
  findProductById,
  createProduct,
  updateProductById,
  deleteProductById,
};
