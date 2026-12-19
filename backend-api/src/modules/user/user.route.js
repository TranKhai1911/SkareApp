const express = require('express');
const { verifyToken, isAdmin } = require('../../middlewares/auth.middleware');
const userController = require('./user.controller');

const router = express.Router();

router.get('/', verifyToken, isAdmin, userController.getUsers);
router.put('/:id', verifyToken, isAdmin, userController.updateUser);
router.delete('/:id', verifyToken, isAdmin, userController.deleteUser);

module.exports = router;