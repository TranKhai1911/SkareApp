const express = require('express');
const { verifyToken, isAdmin } = require('../../middlewares/auth.middleware');
const productController = require('./product.controller');

const router = express.Router();

// Categories (đặt trước /:id để tránh xung đột route param)
router.get('/categories/all', productController.getAllCategories);
router.post('/categories', verifyToken, isAdmin, productController.createCategory);
router.delete('/categories/:id', verifyToken, isAdmin, productController.deleteCategory);

// Brands (đặt trước /:id để tránh xung đột route param)
router.get('/brands/all', productController.getAllBrands);
router.post('/brands', verifyToken, isAdmin, productController.createBrand);
router.delete('/brands/:id', verifyToken, isAdmin, productController.deleteBrand);

// Products
router.get('/', productController.getProducts);
router.get('/:id', productController.getProductById);
router.post('/', verifyToken, isAdmin, productController.createProduct);
router.put('/:id', verifyToken, isAdmin, productController.updateProduct);
router.delete('/:id', verifyToken, isAdmin, productController.deleteProduct);

module.exports = router;
