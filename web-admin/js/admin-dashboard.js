/**
 * SKARE ADMIN DASHBOARD CONTROLLER
 */
(function (window, document) {
  let isLoading = false;

  function isDashboardPage() {
    return document.body?.dataset?.page === 'index';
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
    if (!raw) return '';
    const d = new Date(raw);
    if (Number.isNaN(d.getTime())) return '';
    return d.toLocaleString('vi-VN', {
      timeZone: 'Asia/Ho_Chi_Minh',
      day: '2-digit',
      month: '2-digit',
      year: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
    });
  }

  function getStatusBadge(status) {
    switch (String(status || '').toUpperCase()) {
      case 'PENDING':
        return '<span class="sk-badge sk-badge-pending">Chờ duyệt</span>';
      case 'PROCESSING':
        return '<span class="sk-badge" style="background: rgba(2, 132, 199, 0.14); color: #0284c7; border: 1px solid rgba(2, 132, 199, 0.35);">Đang xử lý</span>';
      case 'SHIPPING':
        return '<span class="sk-badge sk-badge-shipping">Đang vận chuyển</span>';
      case 'DELIVERED':
        return '<span class="sk-badge sk-badge-success">Hoàn thành</span>';
      case 'CANCELLED':
        return '<span class="sk-badge sk-badge-danger">Đã hủy</span>';
      default:
        return `<span class="sk-badge sk-badge-pending">${escapeHtml(status || 'PENDING')}</span>`;
    }
  }

  function getPaymentBadges(order) {
    const rawMethod = String(order.payment_method || 'COD').trim().toUpperCase();
    const rawPayStatus = String(order.payment_status || 'UNPAID').trim().toUpperCase();

    let methodBadge = `<span class="sk-badge sk-badge-cod">${escapeHtml(rawMethod)}</span>`;
    if (
      rawMethod.includes('VIETQR') ||
      rawMethod.includes('QR') ||
      rawMethod.includes('BANK') ||
      rawMethod.includes('CHUYỂN KHOẢN')
    ) {
      methodBadge = '<span class="sk-badge sk-badge-bank">VietQR</span>';
    } else if (rawMethod.includes('CASH') || rawMethod.includes('TIỀN MẶT')) {
      methodBadge = '<span class="sk-badge" style="background: rgba(13, 148, 136, 0.14); color: #0f766e; border: 1px solid rgba(13, 148, 136, 0.35);">Tiền mặt</span>';
    } else if (rawMethod === 'COD') {
      methodBadge = '<span class="sk-badge sk-badge-cod">COD</span>';
    }

    const payText =
      rawPayStatus === 'PAID'
        ? '<span class="d-inline-block mt-1 fw-bold" style="font-size: 11px; color: #15803d;">Đã thanh toán</span>'
        : rawPayStatus === 'WAITING_CONFIRM'
          ? '<span class="d-inline-block mt-1 fw-bold" style="font-size: 11px; color: #d97706;">Chờ xác nhận</span>'
          : '<span class="d-inline-block mt-1 fw-semibold" style="font-size: 11px; color: #64748b;">Chưa thanh toán</span>';

    return `<div>${methodBadge}</div>${payText}`;
  }

  function renderKpis(kpi) {
    const monthLabelEl = document.getElementById('kpi-month-label');
    const monthRevEl = document.getElementById('kpi-month-revenue');
    const monthOrdersEl = document.getElementById('kpi-month-orders');
    const pendingEl = document.getElementById('kpi-pending-orders');
    const pendingBreakEl = document.getElementById('kpi-pending-breakdown');
    const aiEl = document.getElementById('kpi-ai-scans');
    const custEl = document.getElementById('kpi-customers');

    if (monthLabelEl) {
      monthLabelEl.textContent = `Doanh Thu ${kpi.month_label || 'Tháng Này'}`;
    }
    if (monthRevEl) {
      monthRevEl.textContent = window.SkareAPI.formatCurrency(kpi.month_revenue);
    }
    if (monthOrdersEl) {
      monthOrdersEl.textContent = `${Number(kpi.month_paid_orders || 0).toLocaleString('vi-VN')} đơn đã thanh toán`;
    }
    if (pendingEl) {
      pendingEl.textContent = `${Number(kpi.pending_order_count || 0).toLocaleString('vi-VN')} Đơn hàng`;
    }
    if (pendingBreakEl) {
      pendingBreakEl.textContent = `${Number(kpi.pending_only_count || 0)} chờ duyệt • ${Number(kpi.processing_count || 0)} đang xử lý`;
    }
    if (aiEl) {
      aiEl.textContent = `${Number(kpi.ai_scan_count || 0).toLocaleString('vi-VN')} Lượt phân tích`;
    }
    if (custEl) {
      custEl.textContent = `${Number(kpi.customer_count || 0).toLocaleString('vi-VN')} Khách hàng`;
    }

    const badge = document.getElementById('sidebar-order-count');
    if (badge) {
      const pendingCount = Number(kpi.pending_order_count || 0);
      badge.textContent = pendingCount;
      badge.title = `${pendingCount} đơn chờ xử lý (Mới đặt / Đang xử lý)`;
    }
  }

  function renderRecentOrders(orders) {
    const tbody = document.getElementById('dashboard-recent-orders-body');
    if (!tbody) return;

    if (!orders.length) {
      tbody.innerHTML = `
        <tr>
          <td colspan="6" class="text-center py-4 text-secondary">Chưa có đơn hàng nào được tìm thấy trên hệ thống !!!</td>
        </tr>
      `;
      return;
    }

    tbody.innerHTML = orders
      .map((order) => {
        const itemsText =
          Array.isArray(order.items) && order.items.length
            ? order.items
                .map((i) => `${escapeHtml(i.product_name)} <strong>(x${Number(i.quantity || 0)})</strong>`)
                .join(', ')
            : '<span class="text-secondary">Không có chi tiết</span>';

        const discount = Number(order.discount_amount || 0);
        const voucherHtml =
          order.voucher_code || discount > 0
            ? `<div class="mt-1" style="font-size: 11px; color: #0f766e;">
                 <i class="fa-solid fa-ticket"></i> ${escapeHtml(order.voucher_code || 'Giảm giá')}${discount > 0 ? ` (-${window.SkareAPI.formatCurrency(discount)})` : ''}
               </div>`
            : '';

        const createdText = formatDateTime(order.created_at);

        return `
          <tr>
            <td>
              <strong style="color: #0284c7;">#SKARE-${escapeHtml(order.order_id)}</strong>
              ${createdText ? `<div class="text-secondary" style="font-size: 11px;">${escapeHtml(createdText)}</div>` : ''}
            </td>
            <td>
              <div class="fw-bold text-dark">${escapeHtml(order.customer_name || 'Khách hàng')}</div>
              <div class="text-secondary" style="font-size: 11px;">${escapeHtml(order.customer_phone || order.address || '')}</div>
            </td>
            <td class="table-text-wrap">${itemsText}</td>
            <td>
              <strong style="color: #e11d48;">${window.SkareAPI.formatCurrency(order.total_amount)}</strong>
              ${voucherHtml}
            </td>
            <td>${getPaymentBadges(order)}</td>
            <td>${getStatusBadge(order.status)}</td>
          </tr>
        `;
      })
      .join('');
  }

  async function loadDashboard() {
    if (!isDashboardPage() || isLoading) return;
    if (!window.SkareAPI || !window.SkareAPI.getToken()) return;

    isLoading = true;
    try {
      const data = await window.SkareAPI.request('/stats/dashboard');
      if (!isDashboardPage()) return;
      renderKpis(data?.kpi || {});
      renderRecentOrders(Array.isArray(data?.recent_orders) ? data.recent_orders : []);
    } catch (error) {
      const tbody = document.getElementById('dashboard-recent-orders-body');
      if (tbody) {
        tbody.innerHTML = `
          <tr>
            <td colspan="6" class="text-center py-4 text-danger">${escapeHtml(error.message || 'Không tải được dữ liệu Dashboard !!!')}</td>
          </tr>
        `;
      }
      window.SkareAPI.showToast(error.message || 'Không tải được dữ liệu Dashboard !!!', 'danger');
    } finally {
      isLoading = false;
    }
  }

  document.addEventListener('DOMContentLoaded', loadDashboard);
  document.addEventListener('skare:page-loaded', loadDashboard);
})(window, document);