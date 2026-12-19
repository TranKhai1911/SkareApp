const fs = require('fs');
const axios = require('axios');
const FormData = require('form-data');
const env = require('../../config/env');
const AppError = require('../../utils/appError');
const aiModel = require('./ai.model');
const { toAnalyzeResponseDto } = require('./ai.dto');

const ANGLE_LABEL_MAP = {
  front: 'Chính diện',
  left: 'Góc Trái',
  right: 'Góc Phải',
};

const SKIN_SHORT_VI = {
  Oily: 'Da Dầu',
  Dry: 'Da Khô',
  Normal: 'Da Thường',
};

const ACNE_SHORT_VI = {
  Level_0: 'Level 0 (Không mụn viêm)',
  Level_1: 'Level 1 (Mụn cám/đầu đen)',
  Level_2: 'Level 2 (Mụn viêm/mủ)',
};

function buildClinicalAdvice(skinLabel, acneLabel, metrics = {}) {
  const skinMeta = {
    Oily: {
      vi: 'Da Dầu / Hỗn Hợp Thiên Dầu (Oily)',
      area: 'Vùng chữ T (Trán, Mũi, Cằm) & Hai bên cánh mũi',
      keyword: 'dầu',
    },
    Dry: {
      vi: 'Da Khô / Thiếu Ẩm Bề Mặt (Dry)',
      area: 'Hai bên gò má & Vùng da quanh miệng',
      keyword: 'ẩm',
    },
    Normal: {
      vi: 'Da Thường / Da Cân Bằng (Normal)',
      area: 'Toàn khuôn mặt (Tình trạng bề mặt ổn định)',
      keyword: 'dịu nhẹ',
    },
  };

  const acneMeta = {
    Level_0: {
      vi: 'Level 0 (Không có mụn viêm, bề mặt thông thoáng)',
    },
    Level_1: {
      vi: 'Level 1 (Mụn đầu đen, mụn cám & sợi bã nhờn nhẹ)',
    },
    Level_2: {
      vi: 'Level 2 (Mụn viêm đỏ, mụn mủ cần chăm sóc đặc trị)',
    },
  };

  // Ma trận 9 tổ hợp (3 Loại da x 3 Cấp độ mụn) diễn giải theo ngôn ngữ phổ thông, chú thích công dụng hoạt chất
  const consultationMatrix = {
    Oily_Level_0: {
      overview:
        'Tuyến bã nhờn hoạt động mạnh khiến vùng trán và mũi dễ bóng dầu vào giữa ngày, nhưng lỗ chân lông hiện vẫn thông thoáng và chưa hình thành nhân mụn.',
      cleanse:
        'Dùng nước tẩy trang (Micellar Water — làm sạch dầu thừa và bụi mịn dịu nhẹ) cùng sữa rửa mặt tạo bọt êm dịu sáng/tối mà không gây khô căng.',
      treatment:
        'Bổ sung toner hoặc serum chứa Niacinamide (Vitamin B3 — giúp điều tiết lượng dầu tiết ra và hỗ trợ thu nhỏ lỗ chân lông).',
      moisturize:
        'Thoa kem dưỡng dạng gel mỏng nhẹ thấm nhanh (Oil-free — không chứa dầu khoáng gây bí da) và kem chống nắng kiềm dầu SPF50+ (bảo vệ da khỏi tia UV) mỗi sáng.',
      lifestyle:
        'Không rửa mặt quá 2 lần/ngày hoặc chà mạnh giấy thấm dầu vì sẽ kích thích da tiết nhiều dầu hơn để bù ẩm.',
    },
    Oily_Level_1: {
      overview:
        'Lượng dầu thừa nhiều kết hợp tế bào chết tích tụ làm bít cổ nang lông, hình thành mụn đầu đen, mụn cám và sợi bã nhờn tập trung ở vùng chữ T.',
      cleanse:
        'Rửa mặt 2 lần/ngày với sữa rửa mặt chứa BHA (Salicylic Acid — hoạt chất tan trong dầu giúp đi sâu làm sạch bã nhờn và đẩy mụn cám ra ngoài).',
      treatment:
        'Dùng serum Niacinamide 5–10% (Vitamin B3 — giảm bóng nhờn, làm thông thoáng lỗ chân lông và hạn chế mụn đầu đen quay trở lại).',
      moisturize:
        'Cấp nước bằng gel dưỡng ẩm mỏng nhẹ (Oil-free — cấp ẩm không gây bít tắc) kết hợp kem chống nắng ráo mịn SPF50+ vào ban ngày.',
      lifestyle:
        'Tránh dùng tay tự nặn mụn đầu đen hay lạm dụng miếng lột mụn vì dễ làm giãn to lỗ chân lông và gây viêm.',
    },
    Oily_Level_2: {
      overview:
        'Dầu thừa ứ đọng tạo môi trường cho vi khuẩn phát triển trong lỗ chân lông bị bít tắc, gây ra các nốt mụn sưng đỏ và mụn mủ cần ưu tiên giảm viêm trước.',
      cleanse:
        'Chọn sữa rửa mặt dịu nhẹ có độ pH cân bằng (khoảng 5.5 — bảo vệ lớp màng ẩm tự nhiên) để làm sạch bụi bẩn mà không làm vỡ các nốt mụn đang sưng.',
      treatment:
        'Chấm trực tiếp gel chứa BHA/LHA (hoạt chất tan trong dầu giúp gom cồi mụn) hoặc Benzoyl Peroxide (hoạt chất diệt khuẩn gây mụn viêm) lên đúng đầu nốt mụn.',
      moisturize:
        'Dùng serum Vitamin B5 (Panthenol — làm dịu vết đỏ và phục hồi vùng da tổn thương sau mụn) cùng kem chống nắng kiềm dầu không gây bí da.',
      lifestyle:
        'Hạn chế đồ ngọt, sữa động vật và thức khuya; thay vỏ gối, khẩu trang thường xuyên để ngăn vi khuẩn lây sang vùng da lành.',
    },
    Dry_Level_0: {
      overview:
        'Da thiếu độ ẩm tự nhiên và lớp màng bảo vệ khá mỏng nên dễ có cảm giác khô căng sau khi rửa mặt, tuy nhiên bề mặt mịn và chưa xuất hiện mụn.',
      cleanse:
        'Ưu tiên sữa rửa mặt dạng kem hoặc gel ít bọt, không chứa xà phòng (Soap-free — giữ lại lớp dầu ẩm tự nhiên trên bề mặt da).',
      treatment:
        'Thoa serum chứa Hyaluronic Acid (HA — hoạt chất ngậm nước giúp cấp ẩm sâu, giảm tình trạng khô ráp bong tróc) ngay khi da còn hơi ẩm.',
      moisturize:
        'Khóa ẩm bằng kem dưỡng chứa Ceramide (thành phần củng cố hàng rào bảo vệ da, ngăn thoát hơi nước) và bôi kem chống nắng dưỡng ẩm mỗi sáng.',
      lifestyle:
        'Uống đủ 1.5–2 lít nước mỗi ngày và tránh rửa mặt bằng nước nóng vì nhiệt độ cao làm da mất nước nhanh hơn.',
    },
    Dry_Level_1: {
      overview:
        'Do thiếu ẩm kéo dài, lớp sừng trên bề mặt da trở nên khô dày và bong nhẹ, vô tình làm bít miệng lỗ chân lông và sinh ra mụn cám, mụn đầu đen li ti.',
      cleanse:
        'Dùng sữa rửa mặt cấp ẩm dịu nhẹ; có thể tẩy tế bào chết hóa học nồng độ thấp chứa AHA/PHA (hoạt chất làm mềm và lấy đi lớp da khô sần êm dịu) 1–2 lần/tuần.',
      treatment:
        'Bổ sung serum Hyaluronic Acid (cấp nước sâu) kết hợp Vitamin B5 (Panthenol — làm dịu và phục hồi da) để nhân mụn cám dễ thoát ra mà không gây rát.',
      moisturize:
        'Thoa kem dưỡng phục hồi chứa Ceramide hoặc Glycerin (thành phần giữ ẩm, ngăn mất nước) kèm kem chống nắng phổ rộng SPF50+ vào ban ngày.',
      lifestyle:
        'Không dùng sữa rửa mặt có hạt scrub to hoặc máy rửa mặt chà xát mạnh vì dễ làm trầy xước nền da khô mỏng.',
    },
    Dry_Level_2: {
      overview:
        'Hàng rào bảo vệ da đang suy yếu do thiếu ẩm kết hợp phản ứng viêm tạo mụn sưng đỏ; nền da này khá nhạy cảm nên cần giảm viêm song song với phục hồi ẩm.',
      cleanse:
        'Chỉ rửa mặt bằng sản phẩm siêu dịu nhẹ không hương liệu (Fragrance-free — hạn chế kích ứng) với nước mát, thấm khô nhẹ nhàng bằng bông tẩy trang sạch.',
      treatment:
        'Chỉ chấm thuốc trị mụn chứa Benzoyl Peroxide hoặc BHA nồng độ thấp (giúp kháng khuẩn, gom cồi dịu nhẹ) lên đúng nốt mụn viêm, tránh bôi toàn mặt.',
      moisturize:
        'Thoa serum Vitamin B5 (Panthenol — giảm châm chích, làm dịu đỏ) và kem dưỡng phục hồi chứa Ceramide (tái tạo màng bảo vệ da) để nốt mụn mau lành và hạn chế thâm.',
      lifestyle:
        'Không dùng chồng chéo nhiều hoạt chất mạnh (như Retinol hay BHA nồng độ cao) khi da đang khô viêm; chống nắng kỹ để ngừa thâm mụn.',
    },
    Normal_Level_0: {
      overview:
        'Làn da đang ở trạng thái lý tưởng với lượng dầu và độ ẩm cân bằng, bề mặt láng mịn, lỗ chân lông nhỏ và hoàn toàn không có mụn viêm.',
      cleanse:
        'Duy trì làm sạch 2 bước buổi tối (tẩy trang + sữa rửa mặt dịu nhẹ) để loại bỏ bụi mịn và kem chống nắng sau cả ngày dài.',
      treatment:
        'Có thể dùng thêm serum Vitamin C nồng độ nhẹ (chất chống oxy hóa giúp da tươi sáng, đều màu) hoặc Niacinamide (Vitamin B3 — duy trì hàng rào da khỏe) vào buổi sáng.',
      moisturize:
        'Thoa kem dưỡng ẩm kết cấu vừa phải để duy trì độ đàn hồi và dùng kem chống nắng SPF50+ (ngăn tia UV gây lão hóa sớm) mỗi sáng.',
      lifestyle:
        'Giữ ổn định quy trình chăm sóc hiện tại, hạn chế đổi mỹ phẩm liên tục để không làm xáo trộn sự cân bằng tự nhiên của da.',
    },
    Normal_Level_1: {
      overview:
        'Tổng thể làn da khá cân bằng nhưng một vài vùng nhỏ (như cánh mũi, cằm) có tích tụ bã nhờn nhẹ dẫn đến mụn cám và mụn đầu đen rải rác.',
      cleanse:
        'Rửa mặt đều đặn sáng và tối bằng sữa rửa mặt dịu nhẹ; tập trung massage kỹ khoảng 15–20 giây ở vùng cánh mũi và cằm.',
      treatment:
        'Dùng toner hoặc serum chứa BHA dịu nhẹ 1–2% (Salicylic Acid — làm sạch sâu lỗ chân lông) hoặc Niacinamide (Vitamin B3 — giảm bã nhờn) 2–3 lần/tuần tại vùng chữ T.',
      moisturize:
        'Cấp ẩm đầy đủ bằng kem dưỡng mỏng nhẹ và thoa kem chống nắng phổ rộng SPF50+ hằng ngày để bảo vệ da trước tia UV.',
      lifestyle:
        'Vệ sinh màn hình điện thoại, cọ trang điểm định kỳ và tránh thói quen chống tay lên cằm để hạn chế mụn cám tái phát.',
    },
    Normal_Level_2: {
      overview:
        'Nền da cơ bản khỏe nhưng đang xuất hiện các nốt mụn viêm/mụn mủ cục bộ (thường do thay đổi giờ giấc sinh hoạt, căng thẳng hoặc bụi bẩn tích tụ).',
      cleanse:
        'Làm sạch da nhẹ nhàng với sữa rửa mặt pH 5.5 (duy trì độ ẩm cân bằng), thao tác nhẹ tay để không làm vỡ nhân mụn viêm đang sưng.',
      treatment:
        'Chấm điểm hoạt chất kháng viêm và gom cồi như BHA (làm thông thoáng lỗ chân lông), Benzoyl Peroxide (diệt khuẩn mụn) hoặc tinh dầu tràm trà lên vùng có mụn sưng đỏ.',
      moisturize:
        'Thoa serum phục hồi chứa Vitamin B5 (Panthenol — làm dịu da) hoặc chiết xuất rau má Centella (giảm sưng đỏ, hỗ trợ lành da) và dùng kem chống nắng không gây bí lỗ chân lông.',
      lifestyle:
        'Không tự ý nặn mụn khi nhân chưa khô cồi để tránh thâm và sẹo rỗ; ngủ đủ giấc để hỗ trợ da tự phục hồi.',
    },
  };

  const skinInfo = skinMeta[skinLabel] || {
    vi: `Loại da: ${skinLabel}`,
    area: 'Vùng chữ T & Hai bên gò má',
    keyword: 'dịu nhẹ',
  };

  const acneInfo = acneMeta[acneLabel] || {
    vi: `Mức độ mụn: ${acneLabel}`,
  };

  const plan = consultationMatrix[`${skinLabel}_${acneLabel}`] || {
    overview: 'Bề mặt da cần được làm sạch dịu nhẹ và cân bằng lại độ ẩm tự nhiên.',
    cleanse: 'Làm sạch da 2 lần sáng/tối bằng sữa rửa mặt dịu nhẹ có độ pH cân bằng (5.5).',
    treatment:
      'Sử dụng serum phục hồi nhẹ nhàng chứa Vitamin B5 (làm dịu da) hoặc Niacinamide (hỗ trợ kiểm soát dầu và thu nhỏ lỗ chân lông).',
    moisturize: 'Thoa kem dưỡng ẩm phù hợp và bảo vệ da hằng ngày bằng kem chống nắng SPF50+.',
    lifestyle: 'Duy trì ngủ đủ giấc, uống đủ nước và giữ vệ sinh vật dụng tiếp xúc với da mặt.',
  };

  let sensitiveArea = skinInfo.area;
  if (metrics.sensitiveArea) {
    sensitiveArea = metrics.sensitiveArea;
  }

  const protocols = [
    `Đánh giá tổng quan: ${plan.overview}`,
    `Bước 1 - Làm sạch: ${plan.cleanse}`,
    `Bước 2 - Chăm sóc trọng tâm: ${plan.treatment}`,
    `Bước 3 - Dưỡng ẩm & Chống nắng: ${plan.moisturize}`,
    `Thói quen cần lưu ý: ${plan.lifestyle}`,
  ];

  // Bổ sung nhận định chi tiết theo từng góc chụp khi dùng chế độ Quét 3 góc
  if (metrics.angleBreakdown && typeof metrics.angleBreakdown === 'object') {
    const angleSummaries = [];
    for (const ang of ['front', 'left', 'right']) {
      const item = metrics.angleBreakdown[ang];
      if (!item) continue;
      const angName = ANGLE_LABEL_MAP[ang] || ang;
      const sLbl = SKIN_SHORT_VI[item.skin_type?.label] || item.skin_type?.label || '';
      const aLbl = ACNE_SHORT_VI[item.acne_level?.label] || item.acne_level?.label || '';
      angleSummaries.push(`${angName}: ${sLbl}, ${aLbl}`);
    }
    if (angleSummaries.length > 0) {
      protocols.push(`Đối chiếu 3 góc chụp: ${angleSummaries.join(' | ')}.`);
    }
    if (metrics.worstAcneRegion && acneLabel !== 'Level_0') {
      protocols.push(
        `Vùng ưu tiên xử lý mụn: Theo nguyên tắc Max-Severity, cần tập trung chăm sóc kỹ tại ${metrics.worstAcneRegion}.`
      );
    }
    if (metrics.isCombinationTzoneOilyCheeksDry) {
      protocols.push(
        'Chăm sóc vùng hỗn hợp: Tập trung hoạt chất kiềm dầu/BHA ở vùng chữ T (trán, mũi, cằm) và tăng cường kem dưỡng cấp ẩm dịu nhẹ (Hyaluronic Acid/Ceramide) cho hai bên má khô.'
      );
    }
  }

  if (metrics.skinConf > 0 && metrics.acneConf > 0) {
    protocols.push(
      `Chi tiết độ tin cậy AI: Nhận diện loại da đạt ${metrics.skinConf.toFixed(1)}% • Đánh giá mức độ mụn đạt ${metrics.acneConf.toFixed(1)}%.`
    );
  }

  return {
    skinTypeVi: skinInfo.vi,
    acneLevelVi: acneInfo.vi,
    sensitiveArea,
    productKeyword: skinInfo.keyword,
    protocols,
  };
}

function cleanupLocalFiles(paths = []) {
  for (const p of paths) {
    if (p && fs.existsSync(p)) {
      try {
        fs.unlinkSync(p);
      } catch (_) {}
    }
  }
}

function mapAiServiceError(error) {
  if (error instanceof AppError) {
    return error;
  }
  if (error.response && error.response.status === 400) {
    return new AppError(
      error.response.data?.detail ||
        'Không tìm thấy khuôn mặt trong ảnh. Vui lòng chụp chính diện và chụp trong điều kiện đủ sáng !!!',
      400,
      { success: false }
    );
  }
  if (error.code === 'ECONNREFUSED') {
    return new AppError(
      'AI Service (cổng 8000) chưa được bật. Vui lòng khởi động server Python !!!',
      503,
      { success: false }
    );
  }
  console.error('Lỗi AI Analyze:', error.message);
  return new AppError(
    'Lỗi hệ thống khi phân tích hình ảnh bằng AI !!!',
    500,
    { success: false }
  );
}

async function callAiAnalyzeSingle({ localFilePath, filename, mimeType, angle = 'front' }) {
  const form = new FormData();
  form.append('file', fs.createReadStream(localFilePath), {
    filename,
    contentType: mimeType,
  });
  form.append('angle', angle);

  const aiResponse = await axios.post(`${env.AI_SERVICE_URL}/analyze`, form, {
    headers: { ...form.getHeaders() },
    timeout: 30000,
  });

  const analysis = aiResponse.data?.analysis;
  if (!analysis) {
    throw new Error('Dữ liệu trả về từ AI Service không hợp lệ !!!');
  }
  return analysis;
}

async function callAiAnalyzeMultiview(files) {
  const form = new FormData();
  for (const angle of ['front', 'left', 'right']) {
    const fileMeta = files[angle];
    if (fileMeta) {
      form.append(angle, fs.createReadStream(fileMeta.localFilePath), {
        filename: fileMeta.filename,
        contentType: fileMeta.mimeType,
      });
    }
  }

  const aiResponse = await axios.post(`${env.AI_SERVICE_URL}/analyze-multiview`, form, {
    headers: { ...form.getHeaders() },
    timeout: 45000,
  });

  const analysis = aiResponse.data?.analysis;
  if (!analysis) {
    throw new Error('Dữ liệu đa góc trả về từ AI Service không hợp lệ !!!');
  }
  return analysis;
}

async function analyzeSkin(dto) {
  try {
    const analysis = await callAiAnalyzeSingle(dto);

    const skinRaw = analysis.skin_type?.label || 'Normal';
    const skinConf = Number(analysis.skin_type?.confidence || 0);
    const acneRaw = analysis.acne_level?.label || 'Level_0';
    const acneConf = Number(analysis.acne_level?.confidence || 0);
    const avgConfidence = Number(((skinConf + acneConf) / 2).toFixed(1));
    const advice = buildClinicalAdvice(skinRaw, acneRaw, {
      skinConf,
      acneConf,
      avgConfidence,
    });

    let savedRecord = null;
    if (dto.userId) {
      const adviceText = `${advice.skinTypeVi} | ${advice.acneLevelVi}\n- ${advice.protocols.join('\n- ')}`;
      savedRecord = await aiModel.insertAnalysisHistory({
        userId: dto.userId,
        imageUrl: dto.publicImageUrl,
        skinType: skinRaw,
        acneLevel: acneRaw,
        adviceText,
        scanMode: 'single',
      });
    }

    return toAnalyzeResponseDto({
      savedRecord,
      scanMode: 'single',
      publicImageUrl: dto.publicImageUrl,
      skinRaw,
      skinConf,
      skinDetails: analysis.skin_type?.details || {},
      acneRaw,
      acneConf,
      acneDetails: analysis.acne_level?.details || {},
      avgConfidence,
      advice,
    });
  } catch (error) {
    cleanupLocalFiles([dto.localFilePath]);
    throw mapAiServiceError(error);
  }
}

async function analyzeSkinMultiview(dto) {
  const { files, userId } = dto;
  const allPaths = [
    files.front?.localFilePath,
    files.left?.localFilePath,
    files.right?.localFilePath,
  ];

  try {
    const analysis = await callAiAnalyzeMultiview(files);

    const skinRaw = analysis.skin_type?.label || 'Normal';
    const skinConf = Number(analysis.skin_type?.confidence || 0);
    const acneRaw = analysis.acne_level?.label || 'Level_0';
    const acneConf = Number(analysis.acne_level?.confidence || 0);
    const avgConfidence = Number(
      (analysis.confidence ?? (skinConf + acneConf) / 2).toFixed(1)
    );

    const advice = buildClinicalAdvice(skinRaw, acneRaw, {
      skinConf,
      acneConf,
      avgConfidence,
      sensitiveArea: analysis.sensitive_area,
      worstAcneRegion: analysis.worst_acne_region,
      isCombinationTzoneOilyCheeksDry: Boolean(
        analysis.is_combination_tzone_oily_cheeks_dry
      ),
      angleBreakdown: analysis.angle_breakdown || null,
    });

    const primaryImageUrl =
      files.front?.publicImageUrl ||
      files.left?.publicImageUrl ||
      files.right?.publicImageUrl;

    let savedRecord = null;
    if (userId) {
      const adviceText = `${advice.skinTypeVi} | ${advice.acneLevelVi}\n- ${advice.protocols.join('\n- ')}`;
      savedRecord = await aiModel.insertAnalysisHistory({
        userId,
        imageUrl: primaryImageUrl,
        skinType: skinRaw,
        acneLevel: acneRaw,
        adviceText,
        scanMode: 'multiview',
        leftImageUrl: files.left?.publicImageUrl || null,
        rightImageUrl: files.right?.publicImageUrl || null,
        angleDetails: analysis.angle_breakdown || null,
      });
    }

    return toAnalyzeResponseDto({
      savedRecord,
      scanMode: 'multiview',
      publicImageUrl: primaryImageUrl,
      leftImageUrl: files.left?.publicImageUrl || null,
      rightImageUrl: files.right?.publicImageUrl || null,
      skinRaw,
      skinConf,
      skinDetails: analysis.skin_type?.details || {},
      acneRaw,
      acneConf,
      acneDetails: analysis.acne_level?.details || {},
      avgConfidence,
      advice,
      angleBreakdown: analysis.angle_breakdown || null,
      worstAcneRegion: analysis.worst_acne_region || null,
      isCombinationTzoneOilyCheeksDry: Boolean(
        analysis.is_combination_tzone_oily_cheeks_dry
      ),
    });
  } catch (error) {
    cleanupLocalFiles(allPaths);
    throw mapAiServiceError(error);
  }
}

async function getHistory(userId) {
  if (!userId) {
    throw new AppError(
      'Vui lòng đăng nhập để xem lịch sử soi da của quý khách !!!',
      401,
      { success: false }
    );
  }

  try {
    const rows = await aiModel.findHistoryByUserId(userId);
    return { success: true, data: rows };
  } catch (error) {
    console.error('Lỗi lấy lịch sử soi da:', error.message);
    throw new AppError('Không thể tải lịch sử soi da !!!', 500, { success: false });
  }
}

function extractConfidenceFromAdvice(adviceText) {
  const text = String(adviceText || '');
  const skinMatch = text.match(/loại da đạt\s+(\d+(?:[.,]\d+)?)\s*%/i);
  const acneMatch = text.match(/mức độ mụn đạt\s+(\d+(?:[.,]\d+)?)\s*%/i);

  const skinConf = skinMatch ? Number(skinMatch[1].replace(',', '.')) : null;
  const acneConf = acneMatch ? Number(acneMatch[1].replace(',', '.')) : null;

  let avgConf = null;
  if (
    skinConf !== null &&
    acneConf !== null &&
    Number.isFinite(skinConf) &&
    Number.isFinite(acneConf)
  ) {
    avgConf = Number(((skinConf + acneConf) / 2).toFixed(1));
  } else if (skinConf !== null && Number.isFinite(skinConf)) {
    avgConf = Number(skinConf.toFixed(1));
  } else if (acneConf !== null && Number.isFinite(acneConf)) {
    avgConf = Number(acneConf.toFixed(1));
  }

  return {
    skin_confidence: skinConf,
    acne_confidence: acneConf,
    confidence: avgConf,
  };
}

async function getAdminHistory(query = {}) {
  try {
    const rows = await aiModel.findAllHistoryForAdmin({
      search: query.search && String(query.search).trim() ? String(query.search).trim() : null,
      skinType:
        query.skin_type && String(query.skin_type).trim()
          ? String(query.skin_type).trim()
          : null,
      acneLevel:
        query.acne_level && String(query.acne_level).trim()
          ? String(query.acne_level).trim()
          : null,
      scanMode:
        query.scan_mode && String(query.scan_mode).trim()
          ? String(query.scan_mode).trim()
          : null,
      limit: query.limit,
    });

    const data = rows.map((row) => ({
      ...row,
      ...extractConfidenceFromAdvice(row.advice_text),
    }));

    return { success: true, data };
  } catch (error) {
    console.error('Lỗi lấy lịch sử phân tích da mặt & mức độ mụn Admin:', error.message);
    throw new AppError('Không thể tải lịch sử phân tích da mặt & mức độ mụn bằng AI !!!', 500, { success: false });
  }
}

async function checkAiServiceStatus() {
  const baseUrl = String(env.AI_SERVICE_URL || '').trim().replace(/\/+$/, '');
  if (!baseUrl) {
    return {
      online: false,
      http_status: null,
      latency_ms: null,
      checked_at: new Date().toISOString(),
      message: 'Chưa cấu hình AI_SERVICE_URL',
    };
  }

  const startedAt = Date.now();
  try {
    // Chấp nhận mọi mã HTTP < 500 để xác nhận tiến trình FastAPI đang phản hồi
    const response = await axios.get(`${baseUrl}/`, {
      timeout: 3000,
      validateStatus: (status) => status < 500,
    });
    return {
      online: true,
      http_status: response.status,
      latency_ms: Date.now() - startedAt,
      checked_at: new Date().toISOString(),
      message: 'Microservice AI đang hoạt động',
    };
  } catch (error) {
    const isTimeout = error.code === 'ECONNABORTED';
    return {
      online: false,
      http_status: error.response?.status || null,
      latency_ms: Date.now() - startedAt,
      checked_at: new Date().toISOString(),
      message: isTimeout
        ? 'AI Service phản hồi quá thời gian chờ'
        : error.code === 'ECONNREFUSED'
          ? 'AI Service chưa được bật'
          : 'Không thể kết nối AI Service',
    };
  }
}

module.exports = {
  buildClinicalAdvice,
  analyzeSkin,
  analyzeSkinMultiview,
  getHistory,
  getAdminHistory,
  checkAiServiceStatus,
  callAiAnalyzeSingle,
  callAiAnalyzeMultiview,
  cleanupLocalFiles,
  mapAiServiceError,
};
