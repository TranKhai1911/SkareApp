/**
 * SKARE ADMIN CUSTOMERS & ADMINS CONTROLLER
 * Tích hợp API:
 * - GET    /api/users
 * - PUT    /api/users/:id
 * - DELETE /api/users/:id
 */
(function (window, document) {
  let allUsers = [];
  let selectedUserId = null;
  let eventsBound = false;

  function isCustomersPage() {
    return document.body?.dataset?.page === 'customers';
  }

  function escapeHtml(str) {
    return String(str ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function formatDate(dateStr) {
    if (!dateStr) return '-';
    const d = new Date(dateStr);
    if (Number.isNaN(d.getTime())) return '-';
    return d.toLocaleDateString('vi-VN');
  }

  function formatSkinBadge(user) {
    if (!user.latest_skin_type) {
      return '<span class="text-secondary" style="font-size: 12px;">Chưa sử dụng tính năng Phân Tích</span>';
    }

    const skinMap = {
      Oily: 'Da dầu',
      Dry: 'Da khô',
      Normal: 'Da thường',
    };
    const acneMap = {
      Level_0: 'Không mụn',
      Level_1: 'Mụn nhẹ',
      Level_2: 'Mụn nặng',
    };

    const skinLabel = skinMap[user.latest_skin_type] || user.latest_skin_type;
    const acneLabel = user.latest_acne_level
      ? ` (${acneMap[user.latest_acne_level] || user.latest_acne_level})`
      : '';

    return `<span class="skin-badge oil">${escapeHtml(skinLabel + acneLabel)}</span>`;
  }

  function renderUserRow(user, currentAdminId) {
    const isSelf = Number(user.user_id) === Number(currentAdminId);
    const isActive = user.is_active !== false;
    const statusBadge = isActive
      ? '<span class="sk-badge sk-badge-success">Hoạt động</span>'
      : '<span class="sk-badge sk-badge-danger">Đã khóa</span>';

    const selfTag = isSelf
      ? ' <span class="sk-badge sk-badge-bank ms-1" style="font-size:10px;">Bạn</span>'
      : '';

    const deleteButton = isSelf
      ? ''
      : `<button type="button" class="btn-sm-sk btn-cancel" data-user-action="delete" data-user-id="${user.user_id}">
           <i class="fa-regular fa-trash-can"></i> Xóa
         </button>`;

    return `
      <tr>
        <td>
          <strong>${escapeHtml(user.full_name || 'Người dùng')}</strong>${selfTag}
        </td>
        <td>
          <div>${escapeHtml(user.email || '-')}</div>
          <small class="text-secondary">${escapeHtml(user.phone || 'Chưa cập nhật số điện thoại')}</small>
        </td>
        <td>${formatDate(user.created_at)}</td>
        <td>${formatSkinBadge(user)}</td>
        <td>${Number(user.order_count || 0)} đơn (${window.SkareAPI.formatCurrency(user.total_spent)})</td>
        <td>${statusBadge}</td>
        <td>
          <div class="btn-action-group">
            <button type="button" class="btn-sm-sk btn-view-detail" data-user-action="detail" data-user-id="${user.user_id}">
              <i class="fa-regular fa-eye"></i> Chi Tiết
            </button>
            <button type="button" class="btn-sm-sk btn-soft-edit" data-user-action="edit" data-user-id="${user.user_id}">
              <i class="fa-solid fa-pen"></i> Sửa
            </button>
            ${deleteButton}
          </div>
        </td>
      </tr>
    `;
  }

  function filterList(list, keyword) {
    const q = (keyword || '').trim().toLowerCase();
    if (!q) return list;
    return list.filter(
      (u) =>
        (u.full_name || '').toLowerCase().includes(q) ||
        (u.email || '').toLowerCase().includes(q) ||
        (u.phone || '').toLowerCase().includes(q)
    );
  }

  function renderTables() {
    const customerBody = document.getElementById('customers-table-body');
    const adminBody = document.getElementById('admins-table-body');
    if (!customerBody || !adminBody) return;

    const currentAdmin = window.SkareAPI.getUser();
    const currentAdminId = currentAdmin?.user_id;

    const customerKeyword = document.getElementById('customer-search-input')?.value || '';
    const adminKeyword = document.getElementById('admin-search-input')?.value || '';

    const rawCustomers = allUsers.filter((u) => (u.role || '').toUpperCase() !== 'ADMIN');
    const rawAdmins = allUsers.filter((u) => (u.role || '').toUpperCase() === 'ADMIN');

    const customers = filterList(rawCustomers, customerKeyword);
    const admins = filterList(rawAdmins, adminKeyword);

    const customerBadge = document.getElementById('customer-total-badge');
    const adminBadge = document.getElementById('admin-total-badge');
    if (customerBadge) customerBadge.textContent = rawCustomers.length;
    if (adminBadge) adminBadge.textContent = rawAdmins.length;

    customerBody.innerHTML = customers.length
      ? customers.map((u) => renderUserRow(u, currentAdminId)).join('')
      : '<tr><td colspan="7" class="text-center py-4 text-secondary">Không tìm thấy khách hàng nào !!!</td></tr>';

    adminBody.innerHTML = admins.length
      ? admins.map((u) => renderUserRow(u, currentAdminId)).join('')
      : '<tr><td colspan="7" class="text-center py-4 text-secondary">Không tìm thấy admin nào !!!</td></tr>';
  }

  function showModal(id) {
    const el = document.getElementById(id);
    if (!el || !window.bootstrap) return;
    window.bootstrap.Modal.getOrCreateInstance(el).show();
  }

  function hideModal(id) {
    const el = document.getElementById(id);
    if (!el || !window.bootstrap) return;
    const instance = window.bootstrap.Modal.getInstance(el);
    if (instance) instance.hide();
  }

  function openDetailModal(user) {
    selectedUserId = user.user_id;

    const avatarEl = document.getElementById('detail-customer-avatar');
    if (avatarEl) {
      if (user.avatar) {
        avatarEl.innerHTML = `<img src="${escapeHtml(window.SkareAPI.resolveImageUrl(user.avatar))}" alt="Avatar" style="width:100%;height:100%;object-fit:cover;border-radius:inherit;">`;
      } else {
        const firstChar = (user.full_name || user.email || 'U').trim().charAt(0).toUpperCase();
        avatarEl.textContent = firstChar;
      }
    }

    const statusEl = document.getElementById('detail-customer-status');
    if (statusEl) {
      const isActive = user.is_active !== false;
      statusEl.className = isActive ? 'sk-badge sk-badge-success' : 'sk-badge sk-badge-danger';
      statusEl.textContent = isActive ? 'Hoạt động' : 'Đã khóa';
    }

    const roleEl = document.getElementById('detail-customer-role');
    if (roleEl) {
      const isAdminRole = (user.role || '').toUpperCase() === 'ADMIN';
      roleEl.className = isAdminRole ? 'sk-badge sk-badge-bank' : 'sk-badge sk-badge-cod';
      roleEl.textContent = isAdminRole ? 'ADMIN' : 'CUSTOMER';
    }

    document.getElementById('detail-customer-name').textContent = user.full_name || '-';
    document.getElementById('detail-customer-contact').textContent = `${user.email || '-'} • ${user.phone || 'Chưa có số điện thoại'}`;
    document.getElementById('detail-customer-created').textContent = formatDate(user.created_at);
    document.getElementById('detail-customer-orders').textContent =
      `${Number(user.order_count || 0)} đơn • ${window.SkareAPI.formatCurrency(user.total_spent)}`;
    document.getElementById('detail-customer-skin').innerHTML = formatSkinBadge(user);
    document.getElementById('detail-customer-scans').textContent = `${Number(user.ai_scan_count || 0)} lần phân tích`;
    document.getElementById('detail-customer-address').textContent =
      user.default_address || 'Chưa cập nhật địa chỉ giao hàng';

    showModal('modalCustomerDetail');
  }

  function openEditModal(user) {
    selectedUserId = user.user_id;
    document.getElementById('edit-customer-name').value = user.full_name || '';
    document.getElementById('edit-customer-email').value = user.email || '';
    document.getElementById('edit-customer-phone').value = user.phone || '';
    document.getElementById('edit-customer-role').value =
      (user.role || '').toUpperCase() === 'ADMIN' ? 'ADMIN' : 'CUSTOMER';
    document.getElementById('edit-customer-status').value =
      user.is_active === false ? 'false' : 'true';

    showModal('modalEditCustomer');
  }

  function openDeleteModal(user) {
    selectedUserId = user.user_id;
    const labelEl = document.getElementById('delete-customer-name');
    if (labelEl) {
      labelEl.textContent = `Bạn muốn xóa tài khoản "${user.full_name}" (${user.email})?`;
    }
    showModal('modalDeleteCustomer');
  }

  async function loadUsers() {
    const data = await window.SkareAPI.request('/users');
    allUsers = Array.isArray(data) ? data : [];
    renderTables();
  }

  async function handleSaveCustomer() {
    if (!selectedUserId) return;

    const full_name = document.getElementById('edit-customer-name')?.value.trim() || '';
    const email = document.getElementById('edit-customer-email')?.value.trim() || '';
    const phone = document.getElementById('edit-customer-phone')?.value.trim() || '';
    const role = document.getElementById('edit-customer-role')?.value || 'CUSTOMER';
    const is_active = document.getElementById('edit-customer-status')?.value === 'true';

    if (!full_name || !email) {
      window.SkareAPI.showToast('Vui lòng nhập đầy đủ họ tên và email !!!', 'warning');
      return;
    }

    const btn = document.getElementById('btn-save-customer');
    if (btn) btn.disabled = true;

    try {
      const res = await window.SkareAPI.request(`/users/${selectedUserId}`, {
        method: 'PUT',
        body: JSON.stringify({ full_name, email, phone, role, is_active }),
      });
      hideModal('modalEditCustomer');
      window.SkareAPI.showToast(res.message || 'Cập nhật tài khoản thành công !!!', 'success');
      await loadUsers();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Cập nhật thất bại !!.', 'danger');
    } finally {
      if (btn) btn.disabled = false;
    }
  }

  async function handleConfirmDeleteCustomer() {
    if (!selectedUserId) return;

    const btn = document.getElementById('btn-confirm-delete-customer');
    if (btn) btn.disabled = true;

    try {
      const res = await window.SkareAPI.request(`/users/${selectedUserId}`, {
        method: 'DELETE',
      });
      hideModal('modalDeleteCustomer');
      window.SkareAPI.showToast(res.message || 'Xóa tài khoản thành công !!!', 'success');
      await loadUsers();
    } catch (error) {
      hideModal('modalDeleteCustomer');
      window.SkareAPI.showToast(error.message || 'Không thể xóa tài khoản !!!', 'danger');
    } finally {
      if (btn) btn.disabled = false;
    }
  }

  function bindEvents() {
    if (eventsBound) return;
    eventsBound = true;

    document.addEventListener('input', (e) => {
      if (!isCustomersPage()) return;
      if (e.target.id === 'customer-search-input' || e.target.id === 'admin-search-input') {
        renderTables();
      }
    });

    document.addEventListener('click', (e) => {
      if (!isCustomersPage()) return;

      const actionBtn = e.target.closest('[data-user-action][data-user-id]');
      if (actionBtn) {
        const userId = Number(actionBtn.getAttribute('data-user-id'));
        const action = actionBtn.getAttribute('data-user-action');
        const user = allUsers.find((u) => Number(u.user_id) === userId);
        if (!user) return;

        if (action === 'detail') openDetailModal(user);
        else if (action === 'edit') openEditModal(user);
        else if (action === 'delete') openDeleteModal(user);
        return;
      }

      if (e.target.closest('#btn-detail-edit-customer')) {
        const user = allUsers.find((u) => Number(u.user_id) === Number(selectedUserId));
        if (!user) return;
        hideModal('modalCustomerDetail');
        openEditModal(user);
        return;
      }

      if (e.target.closest('#btn-save-customer')) {
        handleSaveCustomer();
        return;
      }

      if (e.target.closest('#btn-confirm-delete-customer')) {
        handleConfirmDeleteCustomer();
      }
    });
  }

  async function initCustomersPage() {
    if (!isCustomersPage()) return;
    bindEvents();
    try {
      await loadUsers();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Không tải được danh sách người dùng !!!', 'danger');
    }
  }

  document.addEventListener('DOMContentLoaded', initCustomersPage);
  document.addEventListener('skare:page-loaded', initCustomersPage);
})(window, document);