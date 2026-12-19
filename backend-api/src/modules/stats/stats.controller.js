const statsService = require('./stats.service');

async function getDashboard(req, res, next) {
  try {
    const data = await statsService.getDashboard();
    res.json(data);
  } catch (error) {
    next(error);
  }
}

async function getRevenueStats(req, res, next) {
  try {
    const data = await statsService.getRevenueStats(req.query.days);
    res.json(data);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  getDashboard,
  getRevenueStats,
};