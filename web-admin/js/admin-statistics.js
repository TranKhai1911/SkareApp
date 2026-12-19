/**
 * SKARE ADMIN STATISTICS CONTROLLER
 * Tích hợp API:
 * - GET /api/stats/revenue?days=7|30
 */
(function (window, document) {
  let currentDays = 7;
  let isLoading = false;
  let eventsBound = false;

  function isStatisticsPage() {
    return document.body?.dataset?.page === 'statistics';
  }

  function escapeHtml(value) {
    return String(value ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function formatCompactMoney(amount) {
    const num = Number(amount || 0);
    if (num >= 1_000_000) {
      const m = num / 1_000_000;
      return `${Number.isInteger(m) ? m : m.toFixed(1)}M`;
    }
    if (num >= 1_000) {
      return `${Math.round(num / 1_000)}K`;
    }
    return `${num}`;
  }

  function formatDateParts(dateStr) {
    const parts = String(dateStr || '').split('-');
    if (parts.length !== 3) return { short: dateStr, full: dateStr, weekday: '' };
    const [year, month, day] = parts.map(Number);
    const utcDate = new Date(Date.UTC(year, month - 1, day));
    const weekdays = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];
    const dd = String(day).padStart(2, '0');
    const mm = String(month).padStart(2, '0');
    return {
      short: `${dd}/${mm}`,
      full: `${dd}/${mm}/${year}`,
      weekday: weekdays[utcDate.getUTCDay()],
    };
  }

  function syncFilterButtons() {
    document.querySelectorAll('button[data-stats-days]').forEach((btn) => {
      const d = Number(btn.getAttribute('data-stats-days'));
      const active = d === currentDays;
      btn.classList.toggle('is-active', active);
      btn.setAttribute('aria-pressed', active ? 'true' : 'false');
    });
  }

  function renderSummary(days, summary) {
    const labelEl = document.getElementById('stats-total-rev-label');
    const revEl = document.getElementById('stats-total-revenue');
    const prevEl = document.getElementById('stats-prev-revenue');
    const ordersEl = document.getElementById('stats-total-orders');
    const aovEl = document.getElementById('stats-aov');
    const chartTitleEl = document.getElementById('stats-chart-title');
    const growthEl = document.getElementById('stats-growth-badge');

    if (labelEl) labelEl.textContent = `Tổng Doanh Thu (${days} Ngày)`;
    if (chartTitleEl) chartTitleEl.textContent = `BIỂU ĐỒ DOANH THU ${days} NGÀY GẦN NHẤT`;
    if (revEl) revEl.textContent = window.SkareAPI.formatCurrency(summary.total_revenue);
    if (prevEl) {
      prevEl.textContent = `Kỳ trước: ${window.SkareAPI.formatCurrency(summary.previous_revenue)} (${Number(summary.previous_orders || 0)} đơn)`;
    }
    if (ordersEl) ordersEl.textContent = `${Number(summary.total_orders || 0).toLocaleString('vi-VN')} Đơn`;
    if (aovEl) aovEl.textContent = window.SkareAPI.formatCurrency(summary.avg_order_value);

    if (growthEl) {
      const g = summary.growth_percent;
      if (g === null || g === undefined) {
        growthEl.textContent = 'Mới phát sinh (kỳ trước: 0 đ)';
        growthEl.style.color = '#0284c7';
      } else if (g > 0) {
        growthEl.textContent = `+${g}% so với kỳ trước`;
        growthEl.style.color = '#15803d';
      } else if (g < 0) {
        growthEl.textContent = `${g}% so với kỳ trước`;
        growthEl.style.color = '#dc2626';
      } else {
        growthEl.textContent = '0% so với kỳ trước';
        growthEl.style.color = '#64748b';
      }
    }
  }

  function renderChart(days, series) {
    const wrap = document.getElementById('stats-revenue-chart');
    if (!wrap) return;

    if (!series.length) {
      wrap.style.minWidth = '';
      wrap.innerHTML = '<div class="w-100 text-center text-secondary py-5">Chưa có dữ liệu biểu đồ.</div>';
      return;
    }

    const maxRevenue = Math.max(...series.map((s) => Number(s.revenue || 0)), 0);
    if (maxRevenue <= 0) {
      wrap.style.minWidth = '';
      wrap.innerHTML = `<div class="w-100 text-center text-secondary py-5">Chưa có đơn hàng đã thanh toán trong ${days} ngày gần nhất.</div>`;
      return;
    }

    wrap.style.minWidth = days === 30 ? '960px' : '';
    wrap.style.gap = days === 30 ? '6px' : '';

    const peakValue = maxRevenue;
    wrap.innerHTML = series
      .map((item, idx) => {
        const rev = Number(item.revenue || 0);
        const orders = Number(item.order_count || 0);
        const isPeak = rev > 0 && rev === peakValue;
        const heightPercent = rev > 0 ? Math.max(8, Math.round((rev / maxRevenue) * 100)) : 2;
        const barStyle =
          rev > 0
            ? `height: ${heightPercent}%;`
            : 'height: 2px; opacity: 0.25;';

        const dInfo = formatDateParts(item.date);
        const tooltip = `${dInfo.full}: ${window.SkareAPI.formatCurrency(rev)} (${orders} đơn)`;

        let labelText = '';
        if (days === 7) {
          labelText = `${dInfo.weekday} ${dInfo.short} (${formatCompactMoney(rev)})`;
        } else {
          const showTick = idx === 0 || idx === series.length - 1 || idx % 3 === 0;
          labelText = showTick ? dInfo.short : '';
        }

        const barClass = isPeak ? 'revenue-bar is-highlight' : 'revenue-bar';
        const labelClass = isPeak ? 'revenue-bar-label is-peak' : 'revenue-bar-label';
        const labelStyle = days === 30 ? 'font-size: 10px; white-space: nowrap;' : '';

        return `
          <div class="revenue-bar-col" title="${escapeHtml(tooltip)}">
            <div class="${barClass}" style="${barStyle}"></div>
            <span class="${labelClass}" style="${labelStyle}">${escapeHtml(labelText)}</span>
          </div>
        `;
      })
      .join('');
  }

  function renderTopProducts(days, products) {
    const container = document.getElementById('stats-bestseller-list');
    if (!container) return;

    if (!products.length) {
      container.innerHTML = `
        <div class="text-center text-secondary py-4" style="font-size: 13px;">
          Chưa có sản phẩm nào bán ra (PAID) trong ${days} ngày qua.
        </div>
      `;
      return;
    }

    container.innerHTML = products
      .map((item, idx) => {
        const imgSrc = window.SkareAPI.resolveImageUrl(item.image_url);
        return `
          <div class="bestseller-item">
            <div class="bestseller-main">
              <img class="product-thumb flex-shrink-0" src="${escapeHtml(imgSrc)}" data-skare-fallback="1" alt="${escapeHtml(item.product_name)}" style="width: 38px; height: 38px;">
              <div class="bestseller-info">
                <div class="text-dark bestseller-title" title="${escapeHtml(item.product_name)}">
                  ${idx + 1}. ${escapeHtml(item.product_name)}
                </div>
                <div class="text-secondary" style="font-size: 11px;">
                  ${Number(item.sold_quantity || 0).toLocaleString('vi-VN')} sản phẩm đã bán
                </div>
              </div>
            </div>
            <strong class="bestseller-price">
              ${window.SkareAPI.formatCurrency(item.gross_revenue)}
            </strong>
          </div>
        `;
      })
      .join('');
  }

  async function loadStatistics(days = currentDays) {
    if (!isStatisticsPage() || isLoading) return;
    if (!window.SkareAPI || !window.SkareAPI.getToken()) return;

    currentDays = days === 30 ? 30 : 7;
    syncFilterButtons();
    isLoading = true;

    try {
      const data = await window.SkareAPI.request(`/stats/revenue?days=${currentDays}`);
      if (!isStatisticsPage()) return;
      renderSummary(data.days || currentDays, data.summary || {});
      renderChart(data.days || currentDays, Array.isArray(data.series) ? data.series : []);
      renderTopProducts(
        data.days || currentDays,
        Array.isArray(data.top_products) ? data.top_products : []
      );
    } catch (error) {
      const wrap = document.getElementById('stats-revenue-chart');
      if (wrap) {
        wrap.innerHTML = `<div class="w-100 text-center text-danger py-5">${escapeHtml(error.message || 'Không tải được dữ liệu thống kê.')}</div>`;
      }
      window.SkareAPI.showToast(error.message || 'Không tải được dữ liệu thống kê.', 'danger');
    } finally {
      isLoading = false;
    }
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

    document.addEventListener('click', (e) => {
      if (!isStatisticsPage()) return;
      const btn = e.target.closest('button[data-stats-days]');
      if (!btn) return;
      const days = Number(btn.getAttribute('data-stats-days'));
      if (days === currentDays && !isLoading) return;
      loadStatistics(days);
    });
  }

  function initStatisticsPage() {
    if (!isStatisticsPage()) return;
    bindEvents();
    loadStatistics(currentDays);
  }

  document.addEventListener('DOMContentLoaded', initStatisticsPage);
  document.addEventListener('skare:page-loaded', initStatisticsPage);
})(window, document);