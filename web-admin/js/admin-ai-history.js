/**
 * SKARE ADMIN AI HISTORY CONTROLLER
 * Tích hợp API:
 * - GET /api/ai/admin/history
 * - GET /api/ai/admin/status
 */
(function (window, document) {
  let cachedRows = [];
  let searchTimer = null;
  let isLoadingHistory = false;
  let eventsBound = false;

  const SKIN_LABELS = {
    Oily: { text: 'Da dầu (Oily)', color: '#e11d48' },
    Dry: { text: 'Da khô (Dry)', color: '#0284c7' },
    Normal: { text: 'Da thường (Normal)', color: '#15803d' },
  };

  const ACNE_LABELS = {
    Level_0: { text: 'Level 0 (Không mụn viêm)', cls: 'skin-badge dry' },
    Level_1: { text: 'Level 1 (Mụn cám / đầu đen)', cls: 'skin-badge acne' },
    Level_2: { text: 'Level 2 (Mụn viêm / mủ)', cls: 'skin-badge oil' },
  };

  const ANGLE_LABELS = {
    front: 'Chính diện',
    left: 'Góc Trái',
    right: 'Góc Phải',
  };

  function isAiHistoryPage() {
    return document.body?.dataset?.page === 'ai-history';
  }

  function escapeHtml(value) {
    return String(value ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function formatDateTime(raw) {
    if (!raw) return '—';
    const d = new Date(raw);
    if (Number.isNaN(d.getTime())) return '—';
    return d.toLocaleString('vi-VN', {
      timeZone: 'Asia/Ho_Chi_Minh',
      day: '2-digit',
      month: '2-digit',
      year: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
    });
  }

  function getSkinDisplay(skinType) {
    return SKIN_LABELS[skinType] || { text: skinType || '—', color: '#475569' };
  }

  function getAcneDisplay(acneLevel) {
    return ACNE_LABELS[acneLevel] || { text: acneLevel || '—', cls: 'skin-badge all' };
  }

  async function loadAiServiceStatus() {
    const badge = document.getElementById('ai-service-status-badge');
    if (!badge || !window.SkareAPI || !window.SkareAPI.getToken()) return;

    badge.textContent = '● Đang kiểm tra AI...';
    badge.className = 'sk-badge';
    badge.style.background = 'rgba(100, 116, 139, 0.14)';
    badge.style.color = '#475569';
    badge.title = '';

    try {
      const data = await window.SkareAPI.request('/ai/admin/status');
      if (!isAiHistoryPage()) return;
      if (data?.online) {
        const latency = data.latency_ms !== null ? ` (${data.latency_ms}ms)` : '';
        badge.className = 'sk-badge sk-badge-success';
        badge.style.background = '';
        badge.style.color = '';
        badge.textContent = `● AI Online${latency}`;
        badge.title = data.message || 'Microservice đang hoạt động';
      } else {
        badge.className = 'sk-badge sk-badge-danger';
        badge.style.background = '';
        badge.style.color = '';
        badge.textContent = '● AI Offline';
        badge.title = data?.message || 'Không kết nối được AI Service';
      }
    } catch (error) {
      badge.className = 'sk-badge sk-badge-danger';
      badge.style.background = '';
      badge.style.color = '';
      badge.textContent = '● AI Offline';
      badge.title = error.message || 'Không kiểm tra được trạng thái AI Service';
    }
  }

  function renderHistoryTable(rows) {
    const tbody = document.getElementById('ai-history-table-body');
    const heading = document.getElementById('ai-history-heading');
    if (heading) {
      heading.textContent = `Nhật Ký Dữ Liệu Phân Tích Da Mặt AI (${rows.length})`;
    }
    if (!tbody) return;

    if (!rows.length) {
      tbody.innerHTML = `
        <tr>
          <td colspan="7" class="text-center py-4 text-secondary">Chưa có bản ghi soi da nào khớp bộ lọc.</td>
        </tr>
      `;
      return;
    }

    tbody.innerHTML = rows
      .map((row) => {
        const imgUrl = window.SkareAPI.resolveImageUrl(row.image_url);
        const skin = getSkinDisplay(row.skin_type);
        const acne = getAcneDisplay(row.acne_level);
        const isMultiview = String(row.scan_mode || 'single').toLowerCase() === 'multiview';

        const confBadge =
          row.confidence !== null && row.confidence !== undefined
            ? `<span class="sk-badge sk-badge-success">${Number(row.confidence).toFixed(1)}%</span>`
            : '<span class="text-secondary">—</span>';

        const modeBadge = isMultiview
          ? '<span class="sk-badge sk-badge-bank">3 góc</span>'
          : '<span class="sk-badge" style="background: rgba(100, 116, 139, 0.14); color: #475569;">1 góc</span>';

        const contactLine = row.customer_phone || row.customer_email || `User #${row.user_id || '-'}`;

        return `
          <tr>
            <td>
              <img class="product-thumb" src="${escapeHtml(imgUrl)}" data-skare-fallback="1" alt="Scan #${escapeHtml(row.analysis_id)}">
            </td>
            <td>
              <strong>${escapeHtml(row.customer_name || 'Khách hàng')}</strong>
              <div class="text-secondary" style="font-size: 11px;">${escapeHtml(contactLine)}</div>
            </td>
            <td>${escapeHtml(formatDateTime(row.analyzed_at))}</td>
            <td><strong style="color: ${skin.color};">${escapeHtml(skin.text)}</strong></td>
            <td><span class="${acne.cls}">${escapeHtml(acne.text)}</span></td>
            <td>${confBadge}</td>
            <td>
              <div class="d-flex align-items-center gap-2 flex-wrap">
                ${modeBadge}
                <button type="button" class="btn-sm-sk btn-soft-edit" data-ai-detail-id="${row.analysis_id}">
                  <i class="fa-solid fa-eye"></i> Chi tiết
                </button>
              </div>
            </td>
          </tr>
        `;
      })
      .join('');
  }

  async function loadAiHistory() {
    if (!isAiHistoryPage() || isLoadingHistory) return;
    if (!window.SkareAPI || !window.SkareAPI.getToken()) return;

    const params = new URLSearchParams();
    const search = document.getElementById('ai-search-input')?.value.trim() || '';
    const skinType = document.getElementById('ai-filter-skin')?.value.trim() || '';
    const acneLevel = document.getElementById('ai-filter-acne')?.value.trim() || '';
    const scanMode = document.getElementById('ai-filter-mode')?.value.trim() || '';

    if (search) params.set('search', search);
    if (skinType) params.set('skin_type', skinType);
    if (acneLevel) params.set('acne_level', acneLevel);
    if (scanMode) params.set('scan_mode', scanMode);

    const qs = params.toString() ? `?${params.toString()}` : '';
    isLoadingHistory = true;

    try {
      const res = await window.SkareAPI.request(`/ai/admin/history${qs}`);
      if (!isAiHistoryPage()) return;
      cachedRows = Array.isArray(res?.data) ? res.data : [];
      renderHistoryTable(cachedRows);
    } catch (error) {
      const tbody = document.getElementById('ai-history-table-body');
      if (tbody) {
        tbody.innerHTML = `
          <tr>
            <td colspan="7" class="text-center py-4 text-danger">${escapeHtml(error.message || 'Không tải được nhật ký AI.')}</td>
          </tr>
        `;
      }
      window.SkareAPI.showToast(error.message || 'Không tải được nhật ký AI.', 'danger');
    } finally {
      isLoadingHistory = false;
    }
  }

  function openDetailModal(analysisId) {
    const row = cachedRows.find((r) => Number(r.analysis_id) === Number(analysisId));
    const modalEl = document.getElementById('modalAiDetail');
    if (!row || !modalEl || !window.bootstrap) return;

    const isMultiview = String(row.scan_mode || 'single').toLowerCase() === 'multiview';
    const skin = getSkinDisplay(row.skin_type);
    const acne = getAcneDisplay(row.acne_level);

    document.getElementById('ai-detail-id').textContent = `#${row.analysis_id}`;
    document.getElementById('ai-detail-customer').textContent =
      row.customer_name || row.customer_email || `User #${row.user_id || '-'}`;
    document.getElementById('ai-detail-time').textContent = formatDateTime(row.analyzed_at);
    document.getElementById('ai-detail-skin').textContent = skin.text;
    document.getElementById('ai-detail-acne').textContent = acne.text;
    document.getElementById('ai-detail-mode').textContent = isMultiview ? '3 góc (Multiview)' : '1 góc (Single)';

    const confParts = [];
    if (row.confidence !== null && row.confidence !== undefined) {
      confParts.push(`TB ${Number(row.confidence).toFixed(1)}%`);
    }
    if (row.skin_confidence !== null && row.skin_confidence !== undefined) {
      confParts.push(`Da ${Number(row.skin_confidence).toFixed(1)}%`);
    }
    if (row.acne_confidence !== null && row.acne_confidence !== undefined) {
      confParts.push(`Mụn ${Number(row.acne_confidence).toFixed(1)}%`);
    }
    document.getElementById('ai-detail-confidence').textContent = confParts.length ? confParts.join(' • ') : '—';

    const imagesWrap = document.getElementById('ai-detail-images');
    if (imagesWrap) {
      const images = [{ label: isMultiview ? 'Chính diện' : 'Ảnh soi da', url: row.image_url }];
      if (isMultiview && row.left_image_url) {
        images.push({ label: 'Góc Trái', url: row.left_image_url });
      }
      if (isMultiview && row.right_image_url) {
        images.push({ label: 'Góc Phải', url: row.right_image_url });
      }

      const colCls = images.length > 1 ? 'col-4' : 'col-12 text-center';
      const maxH = images.length > 1 ? '180px' : '240px';
      imagesWrap.innerHTML = images
        .map(
          (img) => `
            <div class="${colCls}">
              <div class="border rounded p-2 text-center">
                <img src="${escapeHtml(window.SkareAPI.resolveImageUrl(img.url))}" data-skare-fallback="1"
                     alt="${escapeHtml(img.label)}" class="rounded" style="max-height: ${maxH}; max-width: 100%; object-fit: cover;">
                <div class="text-secondary mt-1" style="font-size: 11px;">${escapeHtml(img.label)}</div>
              </div>
            </div>
          `
        )
        .join('');
    }

    const anglesWrap = document.getElementById('ai-detail-angles-wrap');
    const anglesContainer = document.getElementById('ai-detail-angles');
    let parsedAngles = row.angle_details;
    if (typeof parsedAngles === 'string') {
      try {
        parsedAngles = JSON.parse(parsedAngles);
      } catch {
        parsedAngles = null;
      }
    }
    if (anglesWrap && anglesContainer && parsedAngles && typeof parsedAngles === 'object') {
      const items = ['front', 'left', 'right']
        .filter((k) => parsedAngles[k])
        .map((k) => {
          const item = parsedAngles[k];
          const s = getSkinDisplay(item?.skin_type?.label).text;
          const a = item?.acne_level?.label || '—';
          return `
            <div class="col-12 col-md-4">
              <div class="detail-info-item h-100">
                <div class="detail-info-label">${ANGLE_LABELS[k]}</div>
                <div style="font-size: 12px;">
                  <div><strong>${escapeHtml(s)}</strong></div>
                  <div class="text-secondary">${escapeHtml(a)}</div>
                </div>
              </div>
            </div>
          `;
        });
      if (items.length) {
        anglesContainer.innerHTML = items.join('');
        anglesWrap.classList.remove('d-none');
      } else {
        anglesWrap.classList.add('d-none');
      }
    } else if (anglesWrap) {
      anglesWrap.classList.add('d-none');
    }

    const adviceEl = document.getElementById('ai-detail-advice');
    if (adviceEl) {
      const lines = String(row.advice_text || '')
        .split('\n')
        .map((l) => l.trim())
        .filter(Boolean);
      adviceEl.innerHTML = lines.length
        ? lines
            .map((line, i) =>
              i === 0
                ? `<div class="fw-bold mb-2">${escapeHtml(line)}</div>`
                : `<div class="mb-1">${escapeHtml(line)}</div>`
            )
            .join('')
        : '<span class="text-secondary">Không có lời khuyên lưu kèm.</span>';
    }

    window.bootstrap.Modal.getOrCreateInstance(modalEl).show();
  }

  function bindEvents() {
    if (eventsBound) return;
    eventsBound = true;

    document.addEventListener(
      'error',
      (e) => {
        const img = e.target;
        if (img && img.tagName === 'IMG' && img.dataset.skareFallback === '1' && !img.dataset.fallbackApplied) {
          img.dataset.fallbackApplied = '1';
          img.src = window.SkareAPI.FALLBACK_IMG;
        }
      },
      true
    );

    document.addEventListener('input', (e) => {
      if (!isAiHistoryPage()) return;
      if (e.target && e.target.id === 'ai-search-input') {
        clearTimeout(searchTimer);
        searchTimer = setTimeout(() => {
          loadAiHistory();
        }, 300);
      }
    });

    document.addEventListener('change', (e) => {
      if (!isAiHistoryPage()) return;
      if (
        e.target &&
        (e.target.id === 'ai-filter-skin' ||
          e.target.id === 'ai-filter-acne' ||
          e.target.id === 'ai-filter-mode')
      ) {
        loadAiHistory();
      }
    });

    document.addEventListener('click', (e) => {
      if (!isAiHistoryPage()) return;
      if (e.target.closest('#btn-refresh-ai-status')) {
        loadAiServiceStatus();
        return;
      }
      const detailBtn = e.target.closest('button[data-ai-detail-id]');
      if (detailBtn) {
        openDetailModal(detailBtn.getAttribute('data-ai-detail-id'));
      }
    });
  }

  function initAiHistoryPage() {
    if (!isAiHistoryPage()) return;
    bindEvents();
    loadAiHistory();
    loadAiServiceStatus();
  }

  document.addEventListener('DOMContentLoaded', initAiHistoryPage);
  document.addEventListener('skare:page-loaded', initAiHistoryPage);
})(window, document);