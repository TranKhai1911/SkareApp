const cartService = require('./cart.service');

async function getCart(req, res, next) {
  try {
    const result = await cartService.getCart(req.user.user_id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function addItem(req, res, next) {
  try {
    const result = await cartService.addItem(
      req.user.user_id,
      req.body?.product_id,
      req.body?.quantity ?? 1
    );
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

async function updateItem(req, res, next) {
  try {
    const result = await cartService.updateItemQuantity(
      req.user.user_id,
      req.params.productId,
      req.body?.quantity
    );
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function removeItem(req, res, next) {
  try {
    const result = await cartService.removeItem(req.user.user_id, req.params.productId);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function clearCart(req, res, next) {
  try {
    const result = await cartService.clearCart(req.user.user_id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  getCart,
  addItem,
  updateItem,
  removeItem,
  clearCart,
};