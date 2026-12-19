/**
 * SKARE ADMIN ORDERS CONTROLLER
 * Tích hợp API:
 * - GET /api/orders?status=&search=
 * - PUT /api/orders/:id/status
 */
(function (window, document) {
  let cachedOrders = [];
  let searchTimer = null;
  let eventsBound = false;

  function isOrdersPage() {
    return document.body?.dataset?.page === 'orders';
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
    const addressLower = String(order.address || '').toLowerCase();
    const isPos = addressLower.includes('pos') || addressLower.includes('tại quầy');

    let methodBadge = `<span class="sk-badge sk-badge-cod">${escapeHtml(rawMethod)}</span>`;
    if (rawMethod.includes('VIETQR') || rawMethod.includes('QR') || rawMethod.includes('BANK') || rawMethod.includes('CHUYỂN KHOẢN')) {
      methodBadge = '<span class="sk-badge sk-badge-bank">VietQR</span>';
    } else if (rawMethod.includes('CASH') || rawMethod.includes('TIỀN MẶT')) {
      methodBadge = '<span class="sk-badge" style="background: rgba(13, 148, 136, 0.14); color: #0f766e; border: 1px solid rgba(13, 148, 136, 0.35);">Tiền mặt</span>';
    } else if (rawMethod === 'COD') {
      methodBadge = '<span class="sk-badge sk-badge-cod">COD</span>';
    }

    const posTag = isPos
      ? '<span class="sk-badge ms-1" style="background: rgba(100, 116, 139, 0.14); color: #475569; font-size: 10px;">Tại quầy</span>'
      : '';

    let statusBadge = '<span class="d-inline-block mt-1 fw-semibold" style="font-size: 11px; color: #64748b;">Chưa thanh toán</span>';
    if (rawPayStatus === 'PAID') {
      statusBadge = '<span class="d-inline-block mt-1 fw-bold" style="font-size: 11px; color: #15803d;"><i class="fa-solid fa-circle-check"></i> Đã thanh toán</span>';
    } else if (rawPayStatus === 'WAITING_CONFIRM') {
      statusBadge = '<span class="d-inline-block mt-1 fw-bold" style="font-size: 11px; color: #d97706;"><i class="fa-solid fa-clock"></i> Chờ xác nhận CK</span>';
    } else if (rawPayStatus === 'REFUNDED') {
      statusBadge = '<span class="d-inline-block mt-1 fw-semibold" style="font-size: 11px; color: #0284c7;">Đã hoàn tiền</span>';
    }

    return `<div>${methodBadge}${posTag}</div>${statusBadge}`;
  }

  function getActionButtons(order) {
    const status = String(order.status || '').toUpperCase();
    const method = String(order.payment_method || 'COD').toUpperCase();
    const payStatus = String(order.payment_status || 'UNPAID').toUpperCase();

    const markPaidBtn =
      status !== 'CANCELLED' && payStatus !== 'PAID' && method !== 'COD'
        ? `<button type="button" class="btn-sm-sk btn-soft-edit" data-mark-paid="${order.order_id}" data-current-status="${escapeHtml(status)}" title="Xác nhận đã nhận tiền thanh toán">Đã thu tiền</button>`
        : '';

    if (status === 'PENDING') {
      return `
        <div class="btn-action-group flex-wrap">
          <button type="button" class="btn-sm-sk btn-soft-edit" data-order-id="${order.order_id}" data-next-status="PROCESSING">Xử lý</button>
          <button type="button" class="btn-sm-sk btn-approve" data-order-id="${order.order_id}" data-next-status="SHIPPING">Giao Hàng</button>
          ${markPaidBtn}
          <button type="button" class="btn-sm-sk btn-cancel" data-cancel-order="${order.order_id}">Hủy</button>
        </div>
      `;
    }

    if (status === 'PROCESSING') {
      return `
        <div class="btn-action-group flex-wrap">
          <button type="button" class="btn-sm-sk btn-approve" data-order-id="${order.order_id}" data-next-status="SHIPPING">Giao Hàng</button>
          ${markPaidBtn}
          <button type="button" class="btn-sm-sk btn-cancel" data-cancel-order="${order.order_id}">Hủy</button>
        </div>
      `;
    }

    if (status === 'SHIPPING') {
      return `
        <div class="btn-action-group flex-wrap">
          <button type="button" class="btn-sm-sk btn-complete" data-order-id="${order.order_id}" data-next-status="DELIVERED" data-payment-method="${escapeHtml(method)}">Hoàn Thành</button>
          ${markPaidBtn}
          <button type="button" class="btn-sm-sk btn-cancel" data-cancel-order="${order.order_id}">Hủy</button>
        </div>
      `;
    }

    if (status === 'DELIVERED') {
      return `
        <div class="fw-bold" style="font-size: 12px; color: #15803d;">Giao hàng thành công</div>
        ${markPaidBtn ? `<div class="mt-1">${markPaidBtn}</div>` : ''}
      `;
    }

    const reasonHtml = order.cancel_reason
      ? `<div class="text-secondary mt-1" style="font-size: 11px; max-width: 220px;">Lý do: ${escapeHtml(order.cancel_reason)}</div>`
      : '';
    const refundWarnHtml =
      payStatus === 'PAID'
        ? '<div class="fw-semibold mt-1" style="font-size: 11px; color: #b45309;"><i class="fa-solid fa-triangle-exclamation"></i> Cần đối soát hoàn tiền</div>'
        : '';

    return `
      <div class="fw-bold" style="font-size: 12px; color: #dc2626;">Đã hủy đơn hàng</div>
      ${reasonHtml}
      ${refundWarnHtml}
    `;
  }

  function formatItemsSummary(order) {
    const items = order.items;
    const summary =
      Array.isArray(items) && items.length
        ? items
            .map((i) => `${escapeHtml(i.product_name)} <strong>(x${Number(i.quantity || 0)})</strong>`)
            .join(', ')
        : '<span class="text-secondary">Không có chi tiết !!!</span>';

    const noteHtml = order.note
      ? `<div class="text-secondary fst-italic mt-1" style="font-size: 11px;"><i class="fa-regular fa-note-sticky"></i> ${escapeHtml(order.note)}</div>`
      : '';

    return `${summary}${noteHtml}`;
  }

  function renderOrders(orders) {
    const tbody = document.getElementById('orders-table-body');
    if (!tbody) return;

    if (!orders.length) {
      tbody.innerHTML = `
        <tr>
          <td colspan="7" class="text-center py-4 text-secondary">Không tìm thấy đơn hàng nào !!!</td>
        </tr>
      `;
      return;
    }

    tbody.innerHTML = orders
      .map((order) => {
        const discount = Number(order.discount_amount || 0);
        const voucherHtml =
          order.voucher_code || discount > 0
            ? `<div class="mt-1" style="font-size: 11px; color: #0f766e;">
                 <i class="fa-solid fa-ticket"></i> ${escapeHtml(order.voucher_code || 'Giảm giá')}${discount > 0 ? ` (-${window.SkareAPI.formatCurrency(discount)})` : ''}
               </div>`
            : '';

        const createdText = formatDateTime(order.created_at);
        const phoneLine = order.customer_phone
          ? `<div class="text-secondary" style="font-size: 11px;"><i class="fa-solid fa-phone fa-2xs"></i> ${escapeHtml(order.customer_phone)}</div>`
          : '';
        const addressLine = order.address
          ? `<div class="text-secondary" style="font-size: 11px; max-width: 220px;">${escapeHtml(order.address)}</div>`
          : '';

        return `
          <tr>
            <td>
              <strong style="color: #0284c7;">#SKARE-${escapeHtml(order.order_id)}</strong>
              ${createdText ? `<div class="text-secondary" style="font-size: 11px;">${escapeHtml(createdText)}</div>` : ''}
            </td>
            <td>
              <div class="fw-bold text-dark">${escapeHtml(order.customer_name || 'Khách hàng')}</div>
              ${phoneLine}
              ${addressLine}
            </td>
            <td class="table-text-wrap">${formatItemsSummary(order)}</td>
            <td>
              <strong style="color: #e11d48;">${window.SkareAPI.formatCurrency(order.total_amount)}</strong>
              ${voucherHtml}
            </td>
            <td>${getPaymentBadges(order)}</td>
            <td>${getStatusBadge(order.status)}</td>
            <td>${getActionButtons(order)}</td>
          </tr>
        `;
      })
      .join('');
  }

  async function loadOrders() {
    const searchVal = document.getElementById('order-search-input')?.value.trim() || '';
    const statusFilter = document.getElementById('order-status-filter')?.value.trim() || '';
    const params = new URLSearchParams();
    if (searchVal) params.set('search', searchVal);
    if (statusFilter) params.set('status', statusFilter);

    const qs = params.toString() ? `?${params.toString()}` : '';
    const data = await window.SkareAPI.request(`/orders${qs}`);
    cachedOrders = Array.isArray(data) ? data : [];
    renderOrders(cachedOrders);

    if (!searchVal && !statusFilter) {
      const badge = document.getElementById('sidebar-order-count');
      if (badge) {
        const pendingCount = cachedOrders.filter((o) => {
          const s = String(o?.status || '').toUpperCase();
          return s === 'PENDING' || s === 'PROCESSING';
        }).length;
        badge.textContent = pendingCount;
        badge.title = `${pendingCount} đơn chờ xử lý (Mới đặt/Đang xử lý)`;
      }
    }
  }

  async function updateOrderStatus(orderId, payload, triggerBtn) {
    const originalHtml = triggerBtn ? triggerBtn.innerHTML : '';
    if (triggerBtn) {
      triggerBtn.disabled = true;
      triggerBtn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i>';
    }

    try {
      const res = await window.SkareAPI.request(`/orders/${orderId}/status`, {
        method: 'PUT',
        body: JSON.stringify(payload),
      });
      window.SkareAPI.showToast(
        res?.message || `Đã cập nhật đơn #SKARE-${orderId}`,
        'success'
      );
      await loadOrders();
      window.updateSidebarOrderCount?.();
      return true;
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Cập nhật trạng thái đơn hàng thất bại !!!', 'danger');
      try {
        await loadOrders();
        window.updateSidebarOrderCount?.();
      } catch {}
      return false;
    } finally {
      if (triggerBtn && document.body.contains(triggerBtn)) {
        triggerBtn.disabled = false;
        triggerBtn.innerHTML = originalHtml;
      }
    }
  }

  function openCancelModal(orderId) {
    const order = cachedOrders.find((o) => Number(o.order_id) === Number(orderId));
    const modalEl = document.getElementById('modalCancelOrder');
    if (!modalEl || !window.bootstrap) return;

    document.getElementById('cancel-order-id').value = String(orderId);
    document.getElementById('cancel-order-code').textContent = `#SKARE-${orderId}`;
    const reasonInput = document.getElementById('cancel-order-reason');
    if (reasonInput) reasonInput.value = '';

    const paidWarn = document.getElementById('cancel-paid-warning');
    if (paidWarn) {
      const isPaid = String(order?.payment_status || '').toUpperCase() === 'PAID';
      paidWarn.classList.toggle('d-none', !isPaid);
    }

    window.bootstrap.Modal.getOrCreateInstance(modalEl).show();
    setTimeout(() => reasonInput?.focus(), 200);
  }

  async function submitCancelOrder(e) {
    e.preventDefault();
    const orderId = document.getElementById('cancel-order-id')?.value;
    const reason = document.getElementById('cancel-order-reason')?.value.trim() || 'Hủy bởi quản trị viên';
    const submitBtn = document.getElementById('btn-confirm-cancel-order');
    if (!orderId) return;

    const ok = await updateOrderStatus(
      orderId,
      { status: 'CANCELLED', cancel_reason: reason },
      submitBtn
    );

    if (ok) {
      const modalEl = document.getElementById('modalCancelOrder');
      if (modalEl && window.bootstrap) {
        window.bootstrap.Modal.getInstance(modalEl)?.hide();
      }
    }
  }

  function bindEvents() {
    if (eventsBound) return;
    eventsBound = true;

    document.addEventListener('input', (e) => {
      if (!isOrdersPage()) return;
      if (e.target && e.target.id === 'order-search-input') {
        clearTimeout(searchTimer);
        searchTimer = setTimeout(() => {
          loadOrders().catch((err) =>
            window.SkareAPI.showToast(err.message || 'Không tải được đơn hàng !!!', 'danger')
          );
        }, 300);
      }
    });

    document.addEventListener('change', (e) => {
      if (!isOrdersPage()) return;
      if (e.target && e.target.id === 'order-status-filter') {
        loadOrders().catch((err) =>
          window.SkareAPI.showToast(err.message || 'Không tải được đơn hàng !!!', 'danger')
        );
      }
    });

    document.addEventListener('submit', (e) => {
      if (!isOrdersPage()) return;
      if (e.target && e.target.id === 'form-cancel-order') {
        submitCancelOrder(e);
      }
    });

    document.addEventListener('click', (e) => {
      if (!isOrdersPage()) return;

      const cancelBtn = e.target.closest('#orders-table-body button[data-cancel-order]');
      if (cancelBtn) {
        openCancelModal(cancelBtn.getAttribute('data-cancel-order'));
        return;
      }

      const paidBtn = e.target.closest('#orders-table-body button[data-mark-paid]');
      if (paidBtn) {
        const orderId = paidBtn.getAttribute('data-mark-paid');
        const currentStatus = paidBtn.getAttribute('data-current-status') || 'PROCESSING';
        if (!window.confirm(`Xác nhận đã thu đủ tiền cho đơn #SKARE-${orderId}?`)) return;
        updateOrderStatus(orderId, { status: currentStatus, payment_status: 'PAID' }, paidBtn);
        return;
      }

      const btn = e.target.closest('#orders-table-body button[data-order-id][data-next-status]');
      if (!btn) return;
      const orderId = btn.getAttribute('data-order-id');
      const nextStatus = btn.getAttribute('data-next-status');
      const paymentMethod = (btn.getAttribute('data-payment-method') || '').toUpperCase();

      const payload = { status: nextStatus };
      if (nextStatus === 'DELIVERED' && paymentMethod === 'COD') {
        payload.payment_status = 'PAID';
      }
      updateOrderStatus(orderId, payload, btn);
    });
  }

  async function initOrdersPage() {
    if (!isOrdersPage()) return;
    bindEvents();
    try {
      await loadOrders();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Không tải được danh sách đơn hàng !!!', 'danger');
    }
  }

  document.addEventListener('DOMContentLoaded', initOrdersPage);
  document.addEventListener('skare:page-loaded', initOrdersPage);
})(window, document);