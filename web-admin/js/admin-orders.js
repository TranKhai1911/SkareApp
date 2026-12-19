/**
 * SKARE ADMIN ORDERS CONTROLLER
 * Tích hợp API:
 * - GET /api/orders
 * - PUT /api/orders/:id/status
 */
(function (window, document) {
    let searchTimer = null;
    let eventsBound = false;

    function isOrdersPage() {
        return document.body?.dataset?.page === 'orders';
    }

    function getStatusBadge(status) {
        switch ((status || '').toUpperCase()) {
          case 'PENDING':
            return '<span class="sk-badge sk-badge-pending">Chờ duyệt</span>';
          case 'SHIPPING':
            return '<span class="sk-badge sk-badge-shipping">Đang vận chuyển</span>';
          case 'DELIVERED':
            return '<span class="sk-badge sk-badge-success">Hoàn thành</span>';
          case 'CANCELLED':
            return '<span class="sk-badge sk-badge-danger">Đã hủy</span>';
          default:
            return `<span class="sk-badge sk-badge-pending">${status || 'PENDING'}</span>`;
        }
    }

    function getActionButtons(order) {
        const status = (order.status || '').toUpperCase();
        if (status === 'PENDING') {
          return `
            <div class="btn-action-group">
              <button type="button" class="btn-sm-sk btn-approve" data-order-id="${order.order_id}" data-next-status="SHIPPING">Duyệt Đơn</button>
              <button type="button" class="btn-sm-sk btn-cancel" data-order-id="${order.order_id}" data-next-status="CANCELLED">Hủy</button>
            </div>
          `;
        }
        if (status === 'SHIPPING') {
          return `
            <div class="btn-action-group">
              <button type="button" class="btn-sm-sk btn-complete" data-order-id="${order.order_id}" data-next-status="DELIVERED">Hoàn Thành</button>
              <button type="button" class="btn-sm-sk btn-cancel" data-order-id="${order.order_id}" data-next-status="CANCELLED">Hủy</button>
            </div>
          `;
        }
        if (status === 'DELIVERED') {
          return '<span class="fw-bold" style="font-size: 12px; color: #15803d;">Giao hàng thành công</span>';
        }
        return '<span class="fw-bold" style="font-size: 12px; color: #dc2626;">Đã hủy đơn hàng</span>';
    }

    function formatItemsSummary(items) {
        if (!Array.isArray(items) || !items.length) {
          return '<span class="text-secondary">Không có chi tiết</span>';
        }
        return items.map((i) => `${i.product_name} (x${i.quantity})`).join(', ');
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
            const isPos = (order.address || '').toLowerCase().includes('pos');
            const methodBadge = isPos
              ? '<span class="sk-badge sk-badge-bank">Tại Quầy</span>'
              : '<span class="sk-badge sk-badge-cod">COD</span>';
    
            return `
              <tr>
                <td><strong style="color: #0284c7;">#SKARE-${order.order_id}</strong></td>
                <td>
                  <div class="fw-bold text-dark">${order.customer_name || 'Khách hàng'}</div>
                  <div class="text-secondary" style="font-size: 11px;">${order.customer_phone || order.address || ''}</div>
                </td>
                <td class="table-text-wrap">${formatItemsSummary(order.items)}</td>
                <td><strong style="color: #e11d48;">${window.SkareAPI.formatCurrency(order.total_amount)}</strong></td>
                <td>${methodBadge}</td>
                <td>${getStatusBadge(order.status)}</td>
                <td>${getActionButtons(order)}</td>
              </tr>
            `;
        })
        .join('');
    }

    async function loadOrders() {
        const searchVal = document.getElementById('order-search-input')?.value.trim() || '';
        const qs = searchVal ? `?search=${encodeURIComponent(searchVal)}` : '';
        const data = await window.SkareAPI.request(`/orders${qs}`);
        const orders = Array.isArray(data) ? data : [];
        renderOrders(orders);
    
        if (!searchVal) {
          const badge = document.getElementById('sidebar-order-count');
          if (badge) badge.textContent = orders.length;
        }
      }

    async function updateOrderStatus(orderId, nextStatus) {
        try {
          await window.SkareAPI.request(`/orders/${orderId}/status`, {
            method: 'PUT',
            body: JSON.stringify({ status: nextStatus }),
          });
          window.SkareAPI.showToast(`Đã cập nhật đơn #SKARE-${orderId} sang ${nextStatus}`, 'success');
          await loadOrders();
        } catch (error) {
          window.SkareAPI.showToast(error.message || 'Cập nhật trạng thái thất bại.', 'danger');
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
              loadOrders();
            }, 300);
          }
        });
    
        document.addEventListener('click', (e) => {
          if (!isOrdersPage()) return;
          const btn = e.target.closest('#orders-table-body button[data-order-id][data-next-status]');
          if (!btn) return;
          const orderId = btn.getAttribute('data-order-id');
          const nextStatus = btn.getAttribute('data-next-status');
          updateOrderStatus(orderId, nextStatus);
        });
    }

    async function initOrdersPage() {
        if (!isOrdersPage()) return;
        bindEvents();
        try {
          await loadOrders();
        } catch (error) {
          window.SkareAPI.showToast(error.message || 'Không tải được danh sách đơn hàng.', 'danger');
        }
    }

    document.addEventListener('DOMContentLoaded', initOrdersPage);
    document.addEventListener('skare:page-loaded', initOrdersPage);
})(window, document);
