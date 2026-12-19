const pool = require('../../config/db');
const AppError = require('../../utils/appError');
const cartModel = require('./cart.model');

function parsePositiveInt(rawValue, errorMessage) {
  if (rawValue === undefined || rawValue === null || String(rawValue).trim() === '') {
    throw new AppError(errorMessage, 400);
  }
  const num = Number(rawValue);
  if (!Number.isInteger(num) || num <= 0) {
    throw new AppError(errorMessage, 400);
  }
  return num;
}

function parseNonNegativeInt(rawValue, errorMessage) {
  if (rawValue === undefined || rawValue === null || String(rawValue).trim() === '') {
    throw new AppError(errorMessage, 400);
  }
  const num = Number(rawValue);
  if (!Number.isInteger(num) || num < 0) {
    throw new AppError(errorMessage, 400);
  }
  return num;
}

function formatCartRow(row) {
  const p = row.product_data || {};
  const stock = Number(row.stock ?? p.stock ?? 0);
  const quantity = Number(row.quantity) || 0;
  const price = Math.round(Number(row.price ?? p.price ?? 0));
  const originalPrice = Math.round(Number(p.original_price ?? price));

  return {
    cart_id: Number(row.cart_id),
    product_id: Number(row.product_id),
    quantity,
    product_name: row.product_name || p.name || 'Sản phẩm Skare',
    brand_name: p.brand_name || 'Skare Medical',
    price,
    original_price: originalPrice,
    image_url: p.image_url || '',
    target_skin_type: p.target_skin_type || 'All',
    target_acne_level: p.target_acne_level || 'Level_0',
    stock,
    in_stock: stock > 0,
    exceeds_stock: quantity > stock,
    line_total: price * quantity,
  };
}

async function buildCartResponse(userId, db = pool) {
  const rows = await cartModel.findCartItemsByUser(userId, db);
  const items = rows.map(formatCartRow);
  const totalQuantity = items.reduce((sum, item) => sum + item.quantity, 0);
  const subtotal = items.reduce((sum, item) => sum + item.line_total, 0);

  return {
    items,
    total_quantity: totalQuantity,
    subtotal,
  };
}

async function getCart(userId) {
  const cart = await buildCartResponse(userId);
  return {
    success: true,
    ...cart,
  };
}

async function addItem(userId, rawProductId, rawQuantity = 1) {
  const productId = parsePositiveInt(rawProductId, 'Mã sản phẩm không hợp lệ !!!');
  const quantity = parsePositiveInt(rawQuantity, 'Số lượng thêm vào giỏ phải lớn hơn 0 !!!');

  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    await cartModel.acquireCartLock(userId, client);

    const product = await cartModel.findProductById(productId, client);
    if (!product) {
      throw new AppError('Không tìm thấy sản phẩm này !!!', 404);
    }

    const stock = Number(product.stock) || 0;
    if (stock <= 0) {
      throw new AppError(`Sản phẩm "${product.name}" hiện đã hết hàng !!!`, 400);
    }

    const existingRows = await cartModel.findUserProductRowsForUpdate(userId, productId, client);
    const currentQty = existingRows.reduce((sum, r) => sum + (Number(r.quantity) || 0), 0);
    const nextQty = currentQty + quantity;

    if (nextQty > stock) {
      const msg =
        currentQty > 0
          ? `Sản phẩm "${product.name}" chỉ còn ${stock} trong kho (giỏ hàng đã có ${currentQty}) !!!`
          : `Sản phẩm "${product.name}" chỉ còn ${stock} trong kho !!!`;
      throw new AppError(msg, 400);
    }

    if (existingRows.length > 0) {
      await cartModel.updateCartItemQuantity(existingRows[0].cart_id, nextQty, client);
      if (existingRows.length > 1) {
        const duplicateIds = existingRows.slice(1).map((r) => r.cart_id);
        await cartModel.deleteCartItemsByIds(duplicateIds, client);
      }
    } else {
      await cartModel.insertCartItem(userId, productId, nextQty, client);
    }

    const cart = await buildCartResponse(userId, client);
    await client.query('COMMIT');

    return {
      success: true,
      message: 'Đã thêm sản phẩm vào giỏ hàng !!!',
      ...cart,
    };
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

async function updateItemQuantity(userId, rawProductId, rawQuantity) {
  const productId = parsePositiveInt(rawProductId, 'Mã sản phẩm không hợp lệ !!!');
  const quantity = parseNonNegativeInt(rawQuantity, 'Số lượng cập nhật không hợp lệ !!!');

  if (quantity === 0) {
    return removeItem(userId, productId);
  }

  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    await cartModel.acquireCartLock(userId, client);

    const product = await cartModel.findProductById(productId, client);
    if (!product) {
      throw new AppError('Không tìm thấy sản phẩm này !!!', 404);
    }

    const stock = Number(product.stock) || 0;
    if (stock <= 0) {
      throw new AppError(`Sản phẩm "${product.name}" hiện đã hết hàng !!!`, 400);
    }

    if (quantity > stock) {
      throw new AppError(`Sản phẩm "${product.name}" chỉ còn ${stock} trong kho !!!`, 400);
    }

    const existingRows = await cartModel.findUserProductRowsForUpdate(userId, productId, client);
    if (existingRows.length > 0) {
      await cartModel.updateCartItemQuantity(existingRows[0].cart_id, quantity, client);
      if (existingRows.length > 1) {
        const duplicateIds = existingRows.slice(1).map((r) => r.cart_id);
        await cartModel.deleteCartItemsByIds(duplicateIds, client);
      }
    } else {
      await cartModel.insertCartItem(userId, productId, quantity, client);
    }

    const cart = await buildCartResponse(userId, client);
    await client.query('COMMIT');

    return {
      success: true,
      message: 'Đã cập nhật số lượng giỏ hàng !!!',
      ...cart,
    };
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

async function removeItem(userId, rawProductId) {
  const productId = parsePositiveInt(rawProductId, 'Mã sản phẩm không hợp lệ !!!');
  await cartModel.deleteCartItemByProduct(userId, productId);
  const cart = await buildCartResponse(userId);

  return {
    success: true,
    message: 'Đã xóa sản phẩm khỏi giỏ hàng !!!',
    ...cart,
  };
}

async function clearCart(userId) {
  await cartModel.clearCartByUser(userId);
  return {
    success: true,
    message: 'Đã xóa toàn bộ giỏ hàng !!!',
    items: [],
    total_quantity: 0,
    subtotal: 0,
  };
}

module.exports = {
  getCart,
  addItem,
  updateItemQuantity,
  removeItem,
  clearCart,
};