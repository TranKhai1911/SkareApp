const aiDto = require('./ai.dto');
const aiService = require('./ai.service');

async function analyzeSkin(req, res, next) {
  try {
    const dto = aiDto.parseAnalyzeRequestDto(req);
    const result = await aiService.analyzeSkin(dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function analyzeSkinMultiview(req, res, next) {
  try {
    const dto = aiDto.parseAnalyzeMultiviewRequestDto(req);
    const result = await aiService.analyzeSkinMultiview(dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function getHistory(req, res, next) {
  try {
    const result = await aiService.getHistory(req.optionalUserId);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function getAdminHistory(req, res, next) {
  try {
    const result = await aiService.getAdminHistory(req.query);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function getAiServiceStatus(req, res, next) {
  try {
    const result = await aiService.checkAiServiceStatus();
    res.json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  analyzeSkin,
  analyzeSkinMultiview,
  getHistory,
  getAdminHistory,
  getAiServiceStatus,
};