const userService = require('./user.service');

async function getUsers(req, res, next) {
  try {
    const users = await userService.getAllUsers(req.query.search || '');
    res.json(users);
  } catch (error) {
    next(error);
  }
}

async function updateUser(req, res, next) {
  try {
    const result = await userService.updateUser(req.params.id, req.user.user_id, req.body);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function deleteUser(req, res, next) {
  try {
    const result = await userService.deleteUser(req.params.id, req.user.user_id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  getUsers,
  updateUser,
  deleteUser,
};