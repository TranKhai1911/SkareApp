const checkinDto = require('./checkin.dto');
const checkinService = require('./checkin.service');

async function getCurrent(req, res, next) {
  try {
    const result = await checkinService.getCurrentChallengeState(req.user.user_id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function startChallenge(req, res, next) {
  try {
    const dto = checkinDto.parseStartChallengeDto(req);
    const result = await checkinService.startChallenge(dto);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

async function submitDailyCheckin(req, res, next) {
  try {
    const dto = checkinDto.parseDailyCheckinDto(req);
    const result = await checkinService.submitDailyCheckin(dto);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

async function updateTasks(req, res, next) {
  try {
    const dto = checkinDto.parseUpdateTaskDto(req);
    const result = await checkinService.updateDailyTasks(dto);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function getSummary(req, res, next) {
  try {
    const challengeId = req.body?.challenge_id
      ? Number(req.body.challenge_id)
      : null;
    const result = await checkinService.generateChallengeSummary(
      req.user.user_id,
      challengeId
    );
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function demoLock19h(req, res, next) {
  try {
    const result = await checkinService.demoLock19h(req.user.user_id);
    res.json(result);
  } catch (error) {
    next(error);
  }
}

async function demoSeed30Days(req, res, next) {
  try {
    const result = await checkinService.demoSeed30Days(req.user.user_id);
    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
}

module.exports = {
  getCurrent,
  startChallenge,
  submitDailyCheckin,
  updateTasks,
  getSummary,
  demoLock19h,
  demoSeed30Days,
};
