const fs = require('fs');
const path = require('path');
const env = require('../../config/env');
const pool = require('../../config/db');
const AppError = require('../../utils/appError');
const aiService = require('../ai/ai.service');
const checkinModel = require('./checkin.model');

const VN_TZ = 'Asia/Ho_Chi_Minh';
const ACNE_RANK = { Level_0: 0, Level_1: 1, Level_2: 2 };
const SKIN_VI = {
  Oily: 'Da Dầu',
  Dry: 'Da Khô',
  Normal: 'Da Thường',
};
const ACNE_VI = {
  Level_0: 'Level 0 (Không mụn viêm)',
  Level_1: 'Level 1 (Mụn cám / Đầu đen)',
  Level_2: 'Level 2 (Mụn viêm đỏ / Mụn mủ)',
};

// Lưu trạng thái giả lập chốt sổ 19:00 phục vụ demo bảo vệ đồ án (key: challengeId -> todayStr)
const demoLockedTodayMap = new Map();

function getVnTimeInfo() {
  const now = new Date();
  const formatter = new Intl.DateTimeFormat('en-CA', {
    timeZone: VN_TZ,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hour12: false,
  });

  const parts = {};
  for (const part of formatter.formatToParts(now)) {
    parts[part.type] = part.value;
  }

  const hour = Number(parts.hour) % 24;
  const minute = Number(parts.minute);
  const second = Number(parts.second);
  const todayStr = `${parts.year}-${parts.month}-${parts.day}`;

  return {
    now,
    todayStr,
    hour,
    minute,
    second,
    isAfter19h: hour >= 19,
    serverTimeIso: now.toISOString(),
    deadline19hIso: `${todayStr}T19:00:00+07:00`,
  };
}

function parseYmdToUtcMs(ymd) {
  const [y, m, d] = String(ymd).split('-').map(Number);
  return Date.UTC(y, m - 1, d);
}

function diffDaysYmd(fromYmd, toYmd) {
  return Math.round((parseYmdToUtcMs(toYmd) - parseYmdToUtcMs(fromYmd)) / 86400000);
}

function addDaysYmd(ymd, days) {
  const ms = parseYmdToUtcMs(ymd) + days * 86400000;
  return new Date(ms).toISOString().slice(0, 10);
}

function formatCheckinRow(row) {
  if (!row) return null;
  let tasks = [];
  if (Array.isArray(row.tasks_json)) {
    tasks = row.tasks_json;
  } else if (typeof row.tasks_json === 'string') {
    try {
      tasks = JSON.parse(row.tasks_json);
    } catch (_) {
      tasks = [];
    }
  }

  return {
    ...row,
    skin_confidence: Number(row.skin_confidence || 0),
    acne_confidence: Number(row.acne_confidence || 0),
    tasks_json: tasks,
  };
}

function buildDailyTasks({ skinType, acneLevel, dayNumber, yesterdayCheckin, isCombination }) {
  const tasks = [];

  // Nhiệm vụ 1: Làm sạch phù hợp loại da & mức mụn
  if (skinType === 'Oily') {
    tasks.push({
      id: 't1',
      title: 'Làm sạch dịu nhẹ kiểm soát bã nhờn (Sáng & Tối)',
      detail:
        acneLevel === 'Level_2'
          ? 'Dùng sữa rửa mặt pH 5.5 rửa nhẹ 60 giây, tránh chà xát làm vỡ nốt mụn viêm.'
          : 'Rửa mặt sáng/tối với sữa rửa mặt dịu nhẹ, tập trung massage vùng chữ T 20 giây.',
      done: false,
    });
  } else if (skinType === 'Dry') {
    tasks.push({
      id: 't1',
      title: 'Làm sạch giữ ẩm không gây căng rát',
      detail:
        'Dùng sữa rửa mặt dạng kem/gel không xà phòng với nước mát, thấm khô nhẹ bằng bông tẩy trang.',
      done: false,
    });
  } else {
    tasks.push({
      id: 't1',
      title: 'Làm sạch cân bằng pH buổi sáng & tẩy trang buổi tối',
      detail: 'Làm sạch đủ 2 bước buổi tối để loại bỏ kem chống nắng và bụi mịn cuối ngày.',
      done: false,
    });
  }

  // Nhiệm vụ 2: Điều trị mục tiêu theo mức độ mụn (thay đổi theo diễn tiến)
  if (acneLevel === 'Level_2') {
    tasks.push({
      id: 't2',
      title: 'Chấm điểm kháng viêm trực tiếp lên nốt mụn sưng đỏ',
      detail:
        'Chấm mỏng gel BHA/LHA hoặc Benzoyl Peroxide đúng đầu nốt mụn; tuyệt đối không tự nặn mụn.',
      done: false,
    });
  } else if (acneLevel === 'Level_1') {
    tasks.push({
      id: 't2',
      title: 'Làm thông thoáng lỗ chân lông ngừa mụn đầu đen',
      detail:
        'Thoa toner/serum chứa Niacinamide hoặc BHA nồng độ dịu nhẹ tập trung ở mũi, trán, cằm.',
      done: false,
    });
  } else {
    tasks.push({
      id: 't2',
      title: 'Dưỡng sáng & củng cố hàng rào bảo vệ da',
      detail:
        'Thoa serum phục hồi (Vitamin B5 hoặc Niacinamide nồng độ nhẹ) giúp bề mặt da ổn định lâu dài.',
      done: false,
    });
  }

  // Nhiệm vụ 3: Cấp ẩm & Chống nắng
  if (isCombination) {
    tasks.push({
      id: 't3',
      title: 'Cấp ẩm phân vùng: Gel mỏng vùng chữ T & Kem ẩm hai má',
      detail:
        'Thoa lượng kem dưỡng Ceramide/HA nhiều hơn ở hai bên má khô, giữ vùng chữ T thoáng nhẹ kèm chống nắng SPF50+.',
      done: false,
    });
  } else {
    tasks.push({
      id: 't3',
      title:
        skinType === 'Dry'
          ? 'Khóa ẩm sâu (HA + Ceramide) & Chống nắng dưỡng ẩm'
          : 'Dưỡng ẩm mỏng nhẹ (Oil-free) & Bôi kem chống nắng SPF50+',
      detail:
        'Bôi đủ 2 đốt ngón tay kem chống nắng vào buổi sáng và thoa kem dưỡng phục hồi trước khi ngủ.',
      done: false,
    });
  }

  // Nhiệm vụ 4: Kế thừa từ ngày hôm qua (nhắc nhở thực tế hoặc thói quen sinh hoạt theo chu kỳ)
  const prevTotal = Number(yesterdayCheckin?.total_tasks_count || 0);
  const prevDone = Number(yesterdayCheckin?.completed_tasks_count || 0);
  if (yesterdayCheckin && prevTotal > 0 && prevDone < prevTotal) {
    tasks.push({
      id: 't4',
      title: `Hoàn tất đủ 100% chu trình (Hôm qua đạt ${prevDone}/${prevTotal} bước)`,
      detail:
        'Uống đủ 2 lít nước, ngủ trước 23:00 và tick đủ các bước chăm sóc trước giờ chốt sổ 19:00 hôm nay.',
      done: false,
    });
  } else if (dayNumber % 3 === 0) {
    tasks.push({
      id: 't4',
      title: 'Vệ sinh vỏ gối, khăn mặt & màn hình điện thoại',
      detail:
        'Thay vỏ gối hoặc lau sạch điện thoại định kỳ mỗi 3 ngày để giảm vi khuẩn tiếp xúc với vùng má.',
      done: false,
    });
  } else {
    tasks.push({
      id: 't4',
      title: 'Uống đủ 1.5–2L nước & Hạn chế chạm tay lên mặt',
      detail:
        'Giữ thói quen uống nước đều cả ngày, hạn chế đồ ngọt và ngủ đủ giấc để da tự phục hồi.',
      done: false,
    });
  }

  return tasks;
}

function buildInheritedDailyEvaluation({
  dayNumber,
  challenge,
  day1Checkin,
  yesterdayCheckin,
  lastCheckin,
  skinType,
  acneLevel,
  skinConf,
  acneConf,
  sensitiveArea,
  isCombination,
}) {
  const skinLabelVi = SKIN_VI[skinType] || skinType;
  const acneLabelVi = ACNE_VI[acneLevel] || acneLevel;
  const parts = [];

  parts.push(
    `Ngày ${dayNumber}/30: AI ghi nhận nền da ${skinLabelVi} (${skinConf.toFixed(1)}%) và mức mụn ${acneLabelVi} (${acneConf.toFixed(1)}%).`
  );

  if (dayNumber === 1 || !lastCheckin) {
    parts.push(
      'Đây là cột mốc khởi đầu của lộ trình 30 ngày để hệ thống làm chuẩn so sánh tiến triển cho các ngày tiếp theo.'
    );
  } else {
    // 1. Đối chiếu trực tiếp với Ngày N-1 (hoặc nhắc nếu bỏ lỡ hôm qua)
    if (yesterdayCheckin) {
      const yRank = ACNE_RANK[yesterdayCheckin.acne_level] ?? 0;
      const curRank = ACNE_RANK[acneLevel] ?? 0;
      const yDone = Number(yesterdayCheckin.completed_tasks_count || 0);
      const yTotal = Number(yesterdayCheckin.total_tasks_count || 0);
      const yPct = yTotal > 0 ? Math.round((yDone / yTotal) * 100) : 0;

      if (curRank < yRank) {
        parts.push(
          `So với Ngày ${dayNumber - 1}, tình trạng mụn đã có dấu hiệu giảm tích cực (từ ${yesterdayCheckin.acne_level} xuống ${acneLevel}).`
        );
      } else if (curRank > yRank) {
        parts.push(
          `So với Ngày ${dayNumber - 1}, mức độ mụn có xu hướng tăng (${yesterdayCheckin.acne_level} lên ${acneLevel}) — cần rà soát lại giấc ngủ, ăn uống và tránh chạm tay lên nốt mụn.`
        );
      } else {
        parts.push(
          `So với Ngày ${dayNumber - 1}, cấp độ mụn đang duy trì ở ${acneLevel}.`
        );
      }

      if (yTotal > 0) {
        if (yPct >= 75) {
          parts.push(
            `Khen ngợi bạn đã hoàn thành ${yDone}/${yTotal} nhiệm vụ (${yPct}%) trong ngày hôm qua — hãy tiếp tục giữ nhịp chăm sóc đều đặn!`
          );
        } else {
          parts.push(
            `Nhắc nhở: Hôm qua (Ngày ${dayNumber - 1}) bạn mới hoàn thành ${yDone}/${yTotal} nhiệm vụ (${yPct}%). Hãy cố gắng hoàn tất đủ checklist hôm nay trước 19:00 để tăng tốc độ phục hồi da.`
          );
        }
      }
    } else {
      parts.push(
        `Lưu ý: Bạn đã bỏ lỡ điểm danh Ngày ${dayNumber - 1} (tính 0%). Hôm nay hệ thống đối chiếu với lần quét gần nhất (Ngày ${lastCheckin.day_number}: ${lastCheckin.acne_level}) để điều chỉnh lại nhịp chăm sóc.`
      );
    }

    // 2. Đối chiếu với Ngày 1 (baseline ban đầu)
    const initAcne = day1Checkin?.acne_level || challenge.initial_acne_level;
    const initSkin = day1Checkin?.skin_type || challenge.initial_skin_type;
    const initRank = ACNE_RANK[initAcne] ?? 0;
    const curRank = ACNE_RANK[acneLevel] ?? 0;

    if (curRank < initRank) {
      parts.push(
        `So với Ngày 1 (${SKIN_VI[initSkin] || initSkin} - ${initAcne}), làn da đã cải thiện rõ rệt.`
      );
    } else if (curRank > initRank) {
      parts.push(
        `So với Ngày 1 (${initAcne}), vùng da đang nhạy cảm hơn — cần tập trung làm dịu và chấm điểm đúng vùng tổn thương.`
      );
    } else if (dayNumber > 2) {
      parts.push(
        `So với Ngày 1 (${initAcne}), nền da đang giữ trạng thái ổn định để chuẩn bị chuyển sang giai đoạn phục hồi sâu.`
      );
    }
  }

  if (sensitiveArea) {
    parts.push(`Trọng tâm quan sát: ${sensitiveArea}.`);
  }
  if (isCombination) {
    parts.push(
      'AI phát hiện vùng chữ T tiết dầu nhưng hai bên má hơi khô — checklist hôm nay đã tách bước cấp ẩm chuyên biệt cho vùng má.'
    );
  }

  return parts.join(' ');
}

function buildDaysGrid({ challenge, checkins, currentDayNumber, effectiveAfter19h }) {
  const byDay = new Map();
  for (const c of checkins) {
    byDay.set(Number(c.day_number), formatCheckinRow(c));
  }

  const days = [];
  for (let day = 1; day <= 30; day++) {
    const dateStr = addDaysYmd(challenge.start_date, day - 1);
    const checkin = byDay.get(day) || null;
    let status = 'upcoming';

    if (checkin) {
      const done = Number(checkin.completed_tasks_count || 0);
      const total = Number(checkin.total_tasks_count || 0);
      if (total > 0 && done >= total) {
        status = 'completed_full';
      } else if (
        day === currentDayNumber &&
        !checkin.is_locked &&
        !effectiveAfter19h
      ) {
        status = 'in_progress';
      } else {
        status = 'completed_partial';
      }
    } else if (day < currentDayNumber) {
      status = 'missed';
    } else if (day === currentDayNumber) {
      status = effectiveAfter19h ? 'missed' : 'today_pending';
    } else {
      status = 'upcoming';
    }

    days.push({
      day_number: day,
      date: dateStr,
      status,
      checkin,
    });
  }
  return days;
}

function buildSummaryPayload(challenge, checkins, currentDayNumber) {
  const formattedCheckins = checkins.map(formatCheckinRow);
  const checkedInDays = formattedCheckins.length;
  const elapsedDays = Math.min(30, Math.max(1, currentDayNumber));
  const missedDays = Math.max(0, elapsedDays - checkedInDays);
  const attendanceRate = Math.round((checkedInDays / 30) * 100);

  let totalTasks = 0;
  let completedTasks = 0;
  for (const c of formattedCheckins) {
    totalTasks += Number(c.total_tasks_count || 0);
    completedTasks += Number(c.completed_tasks_count || 0);
  }
  const taskCompletionRate =
    totalTasks > 0 ? Math.round((completedTasks / totalTasks) * 100) : 0;

  const firstCheckin = formattedCheckins[0] || null;
  const latestCheckin =
    formattedCheckins.length > 0
      ? formattedCheckins[formattedCheckins.length - 1]
      : null;

  const day1Info = {
    day_number: firstCheckin?.day_number || 1,
    skin_type: challenge.initial_skin_type || firstCheckin?.skin_type || 'Normal',
    acne_level: challenge.initial_acne_level || firstCheckin?.acne_level || 'Level_0',
    front_image_url:
      challenge.initial_front_image || firstCheckin?.front_image_url || null,
    left_image_url:
      challenge.initial_left_image || firstCheckin?.left_image_url || null,
    right_image_url:
      challenge.initial_right_image || firstCheckin?.right_image_url || null,
  };

  const latestInfo = latestCheckin
    ? {
        day_number: latestCheckin.day_number,
        skin_type: latestCheckin.skin_type,
        acne_level: latestCheckin.acne_level,
        front_image_url: latestCheckin.front_image_url,
        left_image_url: latestCheckin.left_image_url,
        right_image_url: latestCheckin.right_image_url,
      }
    : { ...day1Info };

  const startRank = ACNE_RANK[day1Info.acne_level] ?? 0;
  const endRank = ACNE_RANK[latestInfo.acne_level] ?? 0;
  let acneDelta = 'stable';
  let acneDeltaText = `Duy trì ở mức ${latestInfo.acne_level}`;
  if (endRank < startRank) {
    acneDelta = 'improved';
    acneDeltaText = `Cải thiện rõ rệt từ ${day1Info.acne_level} xuống ${latestInfo.acne_level}`;
  } else if (endRank > startRank) {
    acneDelta = 'worsened';
    acneDeltaText = `Tăng nhẹ từ ${day1Info.acne_level} lên ${latestInfo.acne_level}`;
  }

  let evaluationNarrative = '';
  if (acneDelta === 'improved') {
    evaluationNarrative =
      `Chúc mừng bạn đã hoàn thành ${checkedInDays}/30 ngày theo dõi với tỷ lệ thực hiện nhiệm vụ đạt ${taskCompletionRate}%. ` +
      `Làn da ghi nhận bước tiến rõ rệt: mức độ mụn giảm từ ${day1Info.acne_level} (Ngày ${day1Info.day_number}) xuống ${latestInfo.acne_level} (Ngày ${latestInfo.day_number}), nền da chuyển sang trạng thái ${SKIN_VI[latestInfo.skin_type] || latestInfo.skin_type} cân bằng hơn.`;
  } else if (acneDelta === 'stable' && endRank === 0) {
    evaluationNarrative =
      `Trong ${checkedInDays}/30 ngày điểm danh (${taskCompletionRate}% nhiệm vụ hoàn thành), làn da của bạn duy trì rất tốt ở ngưỡng khỏe mạnh (${latestInfo.acne_level}), không phát sinh mụn viêm mới.`;
  } else {
    evaluationNarrative =
      `Sau ${checkedInDays}/30 ngày điểm danh với ${taskCompletionRate}% nhiệm vụ AI được tick hoàn thành, tình trạng da hiện tại ở mức ${SKIN_VI[latestInfo.skin_type] || latestInfo.skin_type} - ${latestInfo.acne_level}. ` +
      (missedDays > 5
        ? `Do có ${missedDays} ngày bị gián đoạn điểm danh, hiệu quả phục hồi chưa đạt tối đa — hãy ưu tiên duy trì đều đặn bước làm sạch và chống nắng ở chu kỳ kế tiếp.`
        : 'Bạn nên duy trì đều đặn chu trình làm dịu da và theo dõi thêm 14–30 ngày tiếp theo.');
  }

  const maintenanceRoutine = [
    `Làm sạch dịu nhẹ mỗi sáng/tối phù hợp nền ${SKIN_VI[latestInfo.skin_type] || latestInfo.skin_type} để giữ lỗ chân lông thông thoáng.`,
    latestInfo.acne_level === 'Level_0'
      ? 'Duy trì serum Niacinamide hoặc Vitamin C nồng độ nhẹ vào buổi sáng để mờ thâm và giữ da sáng đều màu.'
      : 'Tiếp tục dùng BHA/Niacinamide 2–3 lần/tuần để kiểm soát bã nhờn và ngăn mụn ẩn tái phát.',
    'Cấp ẩm phục hồi hàng rào da hằng đêm bằng Hyaluronic Acid hoặc Ceramide.',
    'Chống nắng phổ rộng SPF50+ mỗi sáng và tái quét AI định kỳ mỗi tuần để theo dõi độ ổn định.',
  ];

  const timeline = formattedCheckins.map((c) => ({
    day_number: c.day_number,
    checkin_date: c.checkin_date,
    skin_type: c.skin_type,
    acne_level: c.acne_level,
    completed_tasks_count: c.completed_tasks_count,
    total_tasks_count: c.total_tasks_count,
  }));

  return {
    checked_in_days: checkedInDays,
    total_days: 30,
    attendance_rate: attendanceRate,
    missed_days: missedDays,
    completed_tasks: completedTasks,
    total_tasks: totalTasks,
    task_completion_rate: taskCompletionRate,
    comparison: {
      day1: day1Info,
      latest: latestInfo,
      acne_delta: acneDelta,
      acne_delta_text: acneDeltaText,
    },
    ai_final_evaluation: evaluationNarrative,
    maintenance_routine: maintenanceRoutine,
    timeline,
    generated_at: new Date().toISOString(),
  };
}

async function getCurrentChallengeState(userId) {
  const vn = getVnTimeInfo();
  const challenge = await checkinModel.findActiveOrLatestChallenge(userId);

  if (!challenge) {
    return {
      success: true,
      data: {
        challenge: null,
        checkins: [],
        days: [],
        current_day_number: 0,
        today_checkin: null,
        server_time: vn.serverTimeIso,
        deadline_19h: vn.deadline19hIso,
        is_after_19h: vn.isAfter19h,
        is_demo_locked: false,
        today_vn: vn.todayStr,
        stats: {
          checked_in_days: 0,
          attendance_rate: 0,
          completed_tasks: 0,
          total_tasks: 0,
          task_completion_rate: 0,
        },
      },
    };
  }

  const isDemoLockedToday =
    demoLockedTodayMap.get(challenge.challenge_id) === vn.todayStr;
  const effectiveAfter19h = vn.isAfter19h || isDemoLockedToday;

  await checkinModel.autoLockExpiredCheckins(
    challenge.challenge_id,
    vn.todayStr,
    effectiveAfter19h
  );

  const rawCheckins = await checkinModel.findCheckinsByChallenge(
    challenge.challenge_id
  );
  const checkins = rawCheckins.map(formatCheckinRow);

  const rawDayDiff = diffDaysYmd(challenge.start_date, vn.todayStr) + 1;
  const currentDayNumber = Math.max(1, Math.min(30, rawDayDiff));

  const days = buildDaysGrid({
    challenge,
    checkins,
    currentDayNumber,
    effectiveAfter19h,
  });

  const todayCheckin =
    checkins.find((c) => Number(c.day_number) === currentDayNumber) || null;

  let totalTasks = 0;
  let completedTasks = 0;
  for (const c of checkins) {
    totalTasks += Number(c.total_tasks_count || 0);
    completedTasks += Number(c.completed_tasks_count || 0);
  }

  return {
    success: true,
    data: {
      challenge,
      checkins,
      days,
      current_day_number: currentDayNumber,
      today_checkin: todayCheckin,
      server_time: vn.serverTimeIso,
      deadline_19h: vn.deadline19hIso,
      is_after_19h: effectiveAfter19h,
      is_demo_locked: isDemoLockedToday,
      today_vn: vn.todayStr,
      stats: {
        checked_in_days: checkins.length,
        attendance_rate: Math.round((checkins.length / 30) * 100),
        completed_tasks: completedTasks,
        total_tasks: totalTasks,
        task_completion_rate:
          totalTasks > 0 ? Math.round((completedTasks / totalTasks) * 100) : 0,
      },
    },
  };
}

async function startChallenge(dto) {
  const vn = getVnTimeInfo();
  const client = await pool.connect();

  try {
    await client.query('BEGIN');
    await checkinModel.archiveActiveChallengesByUser(dto.userId, client);

    const endDate = addDaysYmd(vn.todayStr, 29);
    const challenge = await checkinModel.createChallenge(
      {
        userId: dto.userId,
        title: dto.title,
        startDate: vn.todayStr,
        endDate,
        initialSkinType: dto.initialSkinType,
        initialAcneLevel: dto.initialAcneLevel,
        initialFrontImage: dto.initialFrontImage,
        initialLeftImage: dto.initialLeftImage,
        initialRightImage: dto.initialRightImage,
        status: 'active',
      },
      client
    );

    demoLockedTodayMap.delete(challenge.challenge_id);

    const hasInitialImage = Boolean(
      dto.initialFrontImage || dto.initialLeftImage || dto.initialRightImage
    );

    if (dto.createDay1 && hasInitialImage) {
      const isComb =
        dto.angleBreakdown?.front?.skin_type?.label === 'Oily' &&
        (dto.angleBreakdown?.left?.skin_type?.label === 'Dry' ||
          dto.angleBreakdown?.right?.skin_type?.label === 'Dry');

      const tasks = buildDailyTasks({
        skinType: dto.initialSkinType,
        acneLevel: dto.initialAcneLevel,
        dayNumber: 1,
        yesterdayCheckin: null,
        isCombination: isComb,
      });

      const evalText = buildInheritedDailyEvaluation({
        dayNumber: 1,
        challenge,
        day1Checkin: null,
        yesterdayCheckin: null,
        lastCheckin: null,
        skinType: dto.initialSkinType,
        acneLevel: dto.initialAcneLevel,
        skinConf: dto.skinConfidence || 90,
        acneConf: dto.acneConfidence || 90,
        sensitiveArea: dto.sensitiveArea,
        isCombination: isComb,
      });

      await checkinModel.insertDailyCheckin(
        {
          challengeId: challenge.challenge_id,
          userId: dto.userId,
          dayNumber: 1,
          checkinDate: vn.todayStr,
          scanMode: dto.scanMode,
          frontImageUrl: dto.initialFrontImage,
          leftImageUrl: dto.initialLeftImage,
          rightImageUrl: dto.initialRightImage,
          skinType: dto.initialSkinType,
          acneLevel: dto.initialAcneLevel,
          skinConfidence: dto.skinConfidence || 0,
          acneConfidence: dto.acneConfidence || 0,
          angleBreakdown: dto.angleBreakdown,
          aiDailyEvaluation: evalText,
          tasksJson: tasks,
          completedTasksCount: 0,
          totalTasksCount: tasks.length,
          isLocked: vn.isAfter19h,
          lockedAt: vn.isAfter19h ? new Date().toISOString() : null,
        },
        client
      );
    }

    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK');
    console.error('Lỗi khởi tạo lộ trình 30 ngày:', error);
    throw new AppError('Không thể khởi tạo lộ trình 30 ngày mới !!!', 500);
  } finally {
    client.release();
  }

  const state = await getCurrentChallengeState(dto.userId);
  return {
    ...state,
    message: vn.isAfter19h
      ? 'Đã khởi tạo lộ trình 30 ngày mới! Lưu ý: hiện đã sau 19:00 nên chu kỳ hôm nay đã chốt sổ, bạn có thể điểm danh tiếp từ 00:00 ngày mai.'
      : 'Đã khởi tạo lộ trình chăm sóc da 30 ngày thành công !!!',
  };
}

async function submitDailyCheckin(dto) {
  const vn = getVnTimeInfo();
  const uploadedPaths = [
    dto.files.front?.localFilePath,
    dto.files.left?.localFilePath,
    dto.files.right?.localFilePath,
  ];

  try {
    const challenge = await checkinModel.findActiveOrLatestChallenge(dto.userId);
    if (!challenge || challenge.status !== 'active') {
      throw new AppError(
        'Bạn chưa có lộ trình 30 ngày đang hoạt động. Vui lòng khởi tạo lộ trình trước !!!',
        404
      );
    }

    const isDemoLockedToday =
      demoLockedTodayMap.get(challenge.challenge_id) === vn.todayStr;
    if (vn.isAfter19h || isDemoLockedToday) {
      throw new AppError(
        'Đã quá 19:00 (giờ chốt sổ). Chu kỳ điểm danh hôm nay đã khóa, không thể chụp ảnh điểm danh thêm !!!',
        403
      );
    }

    const dayNumber = diffDaysYmd(challenge.start_date, vn.todayStr) + 1;
    if (dayNumber < 1 || dayNumber > 30) {
      throw new AppError(
        'Lộ trình 30 ngày hiện tại đã kết thúc. Bạn có thể xem Báo cáo Tổng kết hoặc tạo lộ trình mới !!!',
        400
      );
    }

    const existingCheckins = await checkinModel.findCheckinsByChallenge(
      challenge.challenge_id
    );
    const alreadyToday = existingCheckins.find(
      (c) => Number(c.day_number) === dayNumber || c.checkin_date === vn.todayStr
    );
    if (alreadyToday) {
      throw new AppError(
        `Hôm nay (Ngày ${dayNumber}) bạn đã điểm danh rồi. Hãy tick hoàn thành các nhiệm vụ trước 19:00 !!!`,
        409
      );
    }

    let analysis;
    if (dto.scanMode === 'multiview') {
      analysis = await aiService.callAiAnalyzeMultiview(dto.files);
    } else {
      const singleFile =
        dto.files.front || dto.files.left || dto.files.right;
      analysis = await aiService.callAiAnalyzeSingle({
        ...singleFile,
        angle: 'front',
      });
    }

    const skinType = analysis.skin_type?.label || 'Normal';
    const skinConf = Number(analysis.skin_type?.confidence || 0);
    const acneLevel = analysis.acne_level?.label || 'Level_0';
    const acneConf = Number(analysis.acne_level?.confidence || 0);
    const angleBreakdown = analysis.angle_breakdown || null;
    const isCombination = Boolean(
      analysis.is_combination_tzone_oily_cheeks_dry
    );

    const day1Checkin =
      existingCheckins.find((c) => Number(c.day_number) === 1) || null;
    const yesterdayCheckin =
      existingCheckins.find((c) => Number(c.day_number) === dayNumber - 1) ||
      null;
    const lastCheckin =
      existingCheckins.length > 0
        ? existingCheckins[existingCheckins.length - 1]
        : null;

    const tasks = buildDailyTasks({
      skinType,
      acneLevel,
      dayNumber,
      yesterdayCheckin,
      isCombination,
    });

    const aiDailyEvaluation = buildInheritedDailyEvaluation({
      dayNumber,
      challenge,
      day1Checkin,
      yesterdayCheckin,
      lastCheckin,
      skinType,
      acneLevel,
      skinConf,
      acneConf,
      sensitiveArea: analysis.sensitive_area,
      isCombination,
    });

    const frontUrl =
      dto.files.front?.publicImageUrl ||
      (dto.scanMode === 'single'
        ? dto.files.left?.publicImageUrl || dto.files.right?.publicImageUrl
        : null);

    const inserted = await checkinModel.insertDailyCheckin({
      challengeId: challenge.challenge_id,
      userId: dto.userId,
      dayNumber,
      checkinDate: vn.todayStr,
      scanMode: dto.scanMode,
      frontImageUrl: frontUrl,
      leftImageUrl: dto.files.left?.publicImageUrl || null,
      rightImageUrl: dto.files.right?.publicImageUrl || null,
      skinType,
      acneLevel,
      skinConfidence: skinConf,
      acneConfidence: acneConf,
      angleBreakdown,
      aiDailyEvaluation,
      tasksJson: tasks,
      completedTasksCount: 0,
      totalTasksCount: tasks.length,
      isLocked: false,
      lockedAt: null,
    });

    const state = await getCurrentChallengeState(dto.userId);
    return {
      ...state,
      message: `Điểm danh Ngày ${dayNumber}/30 thành công! Hãy hoàn thành các nhiệm vụ trước 19:00 nhé.`,
      created_checkin: formatCheckinRow(inserted),
    };
  } catch (error) {
    aiService.cleanupLocalFiles(uploadedPaths);
    throw aiService.mapAiServiceError(error);
  }
}

async function updateDailyTasks(dto) {
  const vn = getVnTimeInfo();
  const checkin = await checkinModel.findCheckinByIdAndUser(
    dto.checkinId,
    dto.userId
  );

  if (!checkin) {
    throw new AppError('Không tìm thấy nhật ký điểm danh này !!!', 404);
  }

  const isDemoLockedToday =
    demoLockedTodayMap.get(checkin.challenge_id) === vn.todayStr;
  const effectiveAfter19h = vn.isAfter19h || isDemoLockedToday;

  const isPastDay = checkin.checkin_date < vn.todayStr;
  const isTodayExpired =
    checkin.checkin_date === vn.todayStr && effectiveAfter19h;

  if (isPastDay || isTodayExpired) {
    await checkinModel.lockCheckinByChallengeAndDate(
      checkin.challenge_id,
      checkin.checkin_date
    );
    throw new AppError(
      'Nhật ký ngày này đã chốt sổ lúc 19:00, không thể chỉnh sửa nhiệm vụ !!!',
      403
    );
  }

  if (checkin.is_locked) {
    throw new AppError(
      'Nhật ký ngày này đã bị khóa sổ, không thể thay đổi trạng thái nhiệm vụ !!!',
      403
    );
  }

  const formatted = formatCheckinRow(checkin);
  let nextTasks = formatted.tasks_json;

  if (Array.isArray(dto.tasks)) {
    nextTasks = dto.tasks.map((t, idx) => ({
      id: String(t.id || `t${idx + 1}`),
      title: String(t.title || ''),
      detail: String(t.detail || ''),
      done: Boolean(t.done),
    }));
  } else {
    let found = false;
    nextTasks = nextTasks.map((t) => {
      if (String(t.id) === dto.taskId) {
        found = true;
        return { ...t, done: dto.done };
      }
      return t;
    });
    if (!found) {
      throw new AppError('Không tìm thấy nhiệm vụ cần cập nhật !!!', 404);
    }
  }

  const completedCount = nextTasks.filter((t) => Boolean(t.done)).length;
  const totalCount = nextTasks.length;

  const updated = await checkinModel.updateCheckinTasks({
    checkinId: checkin.checkin_id,
    tasksJson: nextTasks,
    completedCount,
    totalCount,
  });

  const state = await getCurrentChallengeState(dto.userId);
  return {
    ...state,
    message: `Đã cập nhật nhiệm vụ (${completedCount}/${totalCount}) !!!`,
    updated_checkin: formatCheckinRow(updated),
  };
}

async function generateChallengeSummary(userId, challengeId = null) {
  const vn = getVnTimeInfo();
  const challenge = challengeId
    ? await checkinModel.findChallengeByIdAndUser(challengeId, userId)
    : await checkinModel.findActiveOrLatestChallenge(userId);

  if (!challenge) {
    throw new AppError(
      'Bạn chưa có lộ trình 30 ngày nào để tổng kết !!!',
      404
    );
  }

  const checkins = await checkinModel.findCheckinsByChallenge(
    challenge.challenge_id
  );
  const rawDayDiff = diffDaysYmd(challenge.start_date, vn.todayStr) + 1;
  const currentDayNumber = Math.max(1, Math.min(30, rawDayDiff));

  const summary = buildSummaryPayload(challenge, checkins, currentDayNumber);
  const nextStatus =
    checkins.length >= 25 || rawDayDiff > 30 ? 'completed' : null;

  const updatedChallenge = await checkinModel.updateChallengeSummary({
    challengeId: challenge.challenge_id,
    finalSummary: summary,
    status: nextStatus,
  });

  return {
    success: true,
    message: 'Đã tổng hợp báo cáo lộ trình chăm sóc da 30 ngày !!!',
    data: {
      challenge: updatedChallenge,
      summary,
    },
  };
}

async function demoLock19h(userId) {
  const vn = getVnTimeInfo();
  const challenge = await checkinModel.findActiveOrLatestChallenge(userId);
  if (!challenge) {
    throw new AppError(
      'Vui lòng khởi tạo lộ trình 30 ngày trước khi giả lập chốt sổ 19:00 !!!',
      404
    );
  }

  demoLockedTodayMap.set(challenge.challenge_id, vn.todayStr);
  await checkinModel.lockCheckinByChallengeAndDate(
    challenge.challenge_id,
    vn.todayStr
  );

  const state = await getCurrentChallengeState(userId);
  return {
    ...state,
    message:
      'Demo: Đã kích hoạt giả lập sau 19:00 — nhật ký hôm nay đã bị chốt sổ & khóa checkbox!',
  };
}

function findAvailableDemoScanUrls() {
  const scansDir = path.join(env.UPLOADS_DIR, 'scans');
  if (fs.existsSync(scansDir)) {
    const files = fs
      .readdirSync(scansDir)
      .filter((name) => /\.(jpg|jpeg|png|webp)$/i.test(name));
    if (files.length > 0) {
      return files.map((name) => `/uploads/scans/${name}`);
    }
  }
  return ['assets/images/face_scan.jpg'];
}

async function demoSeed30Days(userId) {
  const vn = getVnTimeInfo();
  const startDate = addDaysYmd(vn.todayStr, -29);
  const endDate = vn.todayStr;
  const scanUrls = findAvailableDemoScanUrls();
  const day1Img = scanUrls[0];
  const day30Img = scanUrls[scanUrls.length - 1];

  const client = await pool.connect();
  let challenge;

  try {
    await client.query('BEGIN');
    await checkinModel.archiveActiveChallengesByUser(userId, client);

    challenge = await checkinModel.createChallenge(
      {
        userId,
        title: 'Lộ trình phục hồi da mụn 30 ngày (Demo)',
        startDate,
        endDate,
        initialSkinType: 'Oily',
        initialAcneLevel: 'Level_2',
        initialFrontImage: day1Img,
        initialLeftImage: day1Img,
        initialRightImage: day1Img,
        status: 'completed',
      },
      client
    );

    demoLockedTodayMap.delete(challenge.challenge_id);

    // Bỏ lỡ 3 ngày (Ngày 8, 16, 23) để lưới 30 ngày thể hiện đủ các trạng thái trực quan
    const missedDays = new Set([8, 16, 23]);
    let prevCheckin = null;
    let day1Checkin = null;

    for (let day = 1; day <= 30; day++) {
      if (missedDays.has(day)) {
        prevCheckin = null;
        continue;
      }

      const dateStr = addDaysYmd(startDate, day - 1);
      let skinType = 'Oily';
      let acneLevel = 'Level_2';
      let skinConf = 88.5;
      let acneConf = 90.2;

      if (day >= 11 && day <= 21) {
        skinType = 'Oily';
        acneLevel = 'Level_1';
        skinConf = 89.4;
        acneConf = 91.6;
      } else if (day >= 22) {
        skinType = 'Normal';
        acneLevel = day >= 25 ? 'Level_0' : 'Level_1';
        skinConf = 92.8;
        acneConf = 94.1;
      }

      const tasks = buildDailyTasks({
        skinType,
        acneLevel,
        dayNumber: day,
        yesterdayCheckin: prevCheckin,
        isCombination: day <= 14,
      });

      // Xen kẽ hoàn thành 4/4 (xanh đậm) và 3/4 (vàng/xanh nhạt) để biểu đồ sinh động
      const doneCount = day % 5 === 0 ? 3 : tasks.length;
      const markedTasks = tasks.map((t, idx) => ({
        ...t,
        done: idx < doneCount,
      }));

      const evalText = buildInheritedDailyEvaluation({
        dayNumber: day,
        challenge,
        day1Checkin,
        yesterdayCheckin: prevCheckin,
        lastCheckin: prevCheckin || day1Checkin,
        skinType,
        acneLevel,
        skinConf,
        acneConf,
        sensitiveArea:
          day <= 12
            ? 'Góc Trái (Má trái có mụn viêm sưng đỏ)'
            : day <= 22
              ? 'Vùng chữ T (Mụn cám nhẹ ở cánh mũi)'
              : 'Toàn khuôn mặt ổn định, thông thoáng',
        isCombination: day <= 14,
      });

      const imgForDay = day >= 22 ? day30Img : day1Img;
      const inserted = await checkinModel.insertDailyCheckin(
        {
          challengeId: challenge.challenge_id,
          userId,
          dayNumber: day,
          checkinDate: dateStr,
          scanMode: day === 1 || day === 30 ? 'multiview' : 'single',
          frontImageUrl: imgForDay,
          leftImageUrl: day === 1 || day === 30 ? imgForDay : null,
          rightImageUrl: day === 1 || day === 30 ? imgForDay : null,
          skinType,
          acneLevel,
          skinConfidence: skinConf,
          acneConfidence: acneConf,
          angleBreakdown:
            day === 1 || day === 30
              ? {
                  front: {
                    angle: 'front',
                    angle_vi: 'Chính diện',
                    skin_type: { label: skinType, confidence: skinConf },
                    acne_level: { label: acneLevel, confidence: acneConf },
                  },
                  left: {
                    angle: 'left',
                    angle_vi: 'Góc Trái',
                    skin_type: { label: skinType, confidence: skinConf - 1.2 },
                    acne_level: { label: acneLevel, confidence: acneConf },
                  },
                  right: {
                    angle: 'right',
                    angle_vi: 'Góc Phải',
                    skin_type: { label: skinType, confidence: skinConf - 0.8 },
                    acne_level: {
                      label: day === 1 ? 'Level_1' : acneLevel,
                      confidence: acneConf - 1.5,
                    },
                  },
                }
              : null,
          aiDailyEvaluation: evalText,
          tasksJson: markedTasks,
          completedTasksCount: doneCount,
          totalTasksCount: markedTasks.length,
          isLocked: true,
          lockedAt: `${dateStr}T19:00:05+07:00`,
        },
        client
      );

      if (day === 1) day1Checkin = inserted;
      prevCheckin = inserted;
    }

    const seededCheckins = await checkinModel.findCheckinsByChallenge(
      challenge.challenge_id,
      client
    );
    const summary = buildSummaryPayload(challenge, seededCheckins, 30);
    await checkinModel.updateChallengeSummary(
      {
        challengeId: challenge.challenge_id,
        finalSummary: summary,
        status: 'completed',
      },
      client
    );

    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK');
    console.error('Lỗi seed demo 30 ngày:', error);
    throw new AppError('Không thể nạp dữ liệu mẫu 30 ngày !!!', 500);
  } finally {
    client.release();
  }

  const state = await getCurrentChallengeState(userId);
  return {
    ...state,
    message:
      'Demo: Đã nạp thành công dữ liệu tiến triển 30 ngày (Level 2 → Level 0) và mở sẵn Báo cáo Tổng kết!',
  };
}

module.exports = {
  getCurrentChallengeState,
  startChallenge,
  submitDailyCheckin,
  updateDailyTasks,
  generateChallengeSummary,
  demoLock19h,
  demoSeed30Days,
};
