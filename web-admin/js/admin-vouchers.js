/**
 * SKARE ADMIN VOUCHERS CONTROLLER
 */
(function (window, document) {
  let cachedVouchers = [];
  let searchTimer = null;
  let isLoading = false;
  let eventsBound = false;

  function isVouchersPage() {
    return document.body?.dataset?.page === 'vouchers';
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
    if (!raw) return 'Không giới hạn';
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

  function toDatetimeLocalValue(raw) {
    const d = raw ? new Date(raw) : new Date();
    if (Number.isNaN(d.getTime())) return '';
    const pad = (n) => String(n).padStart(2, '0');
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
  }

  function getStatusBadge(status) {
    switch (String(status || '').toUpperCase()) {
      case 'ACTIVE':
        return '<span class="sk-badge sk-badge-success">Đang hoạt động</span>';
      case 'UPCOMING':
        return '<span class="sk-badge sk-badge-bank">Sắp diễn ra</span>';
      case 'EXPIRED':
        return '<span class="sk-badge sk-badge-danger">Đã hết hạn</span>';
      case 'EXHAUSTED':
        return '<span class="sk-badge sk-badge-pending">Đã hết lượt</span>';
      case 'INACTIVE':
        return '<span class="sk-badge" style="background: rgba(100, 116, 139, 0.16); color: #475569;">Tạm ngưng</span>';
      default:
        return `<span class="sk-badge sk-badge-pending">${escapeHtml(status)}</span>`;
    }
  }

  function syncDiscountTypeUI() {
    const type = document.getElementById('voucher-discount-type')?.value || 'PERCENT';
    const maxGroup = document.getElementById('voucher-max-discount-group');
    const maxInput = document.getElementById('voucher-max-discount');
    const valueLabel = document.getElementById('voucher-value-label');
    const valueInput = document.getElementById('voucher-discount-value');

    if (type === 'PERCENT') {
      if (maxGroup) maxGroup.classList.remove('d-none');
      if (valueLabel) valueLabel.textContent = 'Giá Trị Giảm (%) *';
      if (valueInput) {
        valueInput.max = '100';
        valueInput.placeholder = 'VD: 15';
      }
    } else {
      if (maxGroup) maxGroup.classList.add('d-none');
      if (maxInput) maxInput.value = '';
      if (valueLabel) valueLabel.textContent = 'Số Tiền Giảm (đ) *';
      if (valueInput) {
        valueInput.removeAttribute('max');
        valueInput.placeholder = 'VD: 50000';
      }
    }
  }

  function renderVouchers(vouchers) {
    const tbody = document.getElementById('vouchers-table-body');
    const heading = document.getElementById('vouchers-heading');
    if (heading) {
      heading.textContent = `Danh Sách Mã Giảm Giá (${vouchers.length})`;
    }
    if (!tbody) return;

    if (!vouchers.length) {
      tbody.innerHTML = `
        <tr>
          <td colspan="7" class="text-center py-4 text-secondary">Chưa có mã giảm giá nào khớp bộ lọc !!!</td>
        </tr>
      `;
      return;
    }

    tbody.innerHTML = vouchers
      .map((v) => {
        const discountText =
          v.discount_type === 'PERCENT'
            ? `<strong style="color: #e11d48;">-${Number(v.discount_value)}%</strong>${
                v.max_discount_amount
                  ? `<div class="text-secondary" style="font-size: 11px;">Tối đa ${window.SkareAPI.formatCurrency(v.max_discount_amount)}</div>`
                  : ''
              }`
            : `<strong style="color: #e11d48;">-${window.SkareAPI.formatCurrency(v.discount_value)}</strong>`;

        const minOrderText =
          Number(v.min_order_amount || 0) > 0
            ? `Đơn từ ${window.SkareAPI.formatCurrency(v.min_order_amount)}`
            : 'Mọi giá trị đơn';
        const perUserText =
          v.per_user_limit !== null ? `${v.per_user_limit} lượt / khách` : 'Không giới hạn / khách';

        const usageLimitText = v.usage_limit !== null ? v.usage_limit : '∞';
        const hasUsage =
          Number(v.reference_count || 0) > 0 || Number(v.used_count || 0) > 0;
        const toggleTitle = v.is_active ? 'Tạm ngưng' : 'Kích hoạt';
        const toggleIcon = v.is_active ? 'fa-pause' : 'fa-play';

        return `
          <tr>
            <td>
              <strong style="color: #0284c7; letter-spacing: 0.4px;">${escapeHtml(v.code)}</strong>
              <div class="fw-semibold" style="font-size: 12.5px;">${escapeHtml(v.title)}</div>
              ${v.description ? `<div class="text-secondary" style="font-size: 11px; max-width: 240px;">${escapeHtml(v.description)}</div>` : ''}
            </td>
            <td>${discountText}</td>
            <td>
              <div style="font-size: 12px;">${escapeHtml(minOrderText)}</div>
              <div class="text-secondary" style="font-size: 11px;">${escapeHtml(perUserText)}</div>
            </td>
            <td>
              <strong>${Number(v.used_count || 0)}</strong> / ${usageLimitText}
            </td>
            <td style="font-size: 11.5px;">
              <div><span class="text-secondary">Từ:</span> ${escapeHtml(formatDateTime(v.starts_at))}</div>
              <div><span class="text-secondary">Đến:</span> ${escapeHtml(formatDateTime(v.ends_at))}</div>
            </td>
            <td>${getStatusBadge(v.computed_status)}</td>
            <td>
              <div class="btn-action-group flex-wrap">
                <button type="button" class="btn-sm-sk btn-soft-edit" data-edit-voucher="${v.voucher_id}" title="Chỉnh sửa">
                  <i class="fa-solid fa-pen"></i>
                </button>
                <button type="button" class="btn-sm-sk ${v.is_active ? 'btn-approve' : 'btn-soft-edit'}" data-toggle-voucher="${v.voucher_id}" title="${toggleTitle}">
                  <i class="fa-solid ${toggleIcon}"></i>
                </button>
                <button type="button" class="btn-sm-sk btn-cancel" data-delete-voucher="${v.voucher_id}"
                        style="${hasUsage ? 'opacity: 0.55;' : ''}"
                        title="${hasUsage ? 'Đã có đơn dùng — bấm để xem hướng dẫn' : 'Xóa mã giảm giá'}">
                  <i class="fa-solid fa-trash"></i>
                </button>
              </div>
              ${hasUsage ? '<div class="text-secondary mt-1" style="font-size: 10.5px;">Đã có đơn dùng</div>' : ''}
            </td>
          </tr>
        `;
      })
      .join('');
  }

  async function loadVouchers() {
    if (!isVouchersPage() || isLoading) return;
    if (!window.SkareAPI || !window.SkareAPI.getToken()) return;

    const search = document.getElementById('voucher-search-input')?.value.trim() || '';
    const status = document.getElementById('voucher-status-filter')?.value || 'all';
    const params = new URLSearchParams();
    if (search) params.set('search', search);
    if (status && status !== 'all') params.set('status', status);

    const qs = params.toString() ? `?${params.toString()}` : '';
    isLoading = true;
    try {
      const res = await window.SkareAPI.request(`/vouchers/admin${qs}`);
      if (!isVouchersPage()) return;
      cachedVouchers = Array.isArray(res?.vouchers) ? res.vouchers : [];
      renderVouchers(cachedVouchers);
    } catch (error) {
      const tbody = document.getElementById('vouchers-table-body');
      if (tbody) {
        tbody.innerHTML = `
          <tr>
            <td colspan="7" class="text-center py-4 text-danger">${escapeHtml(error.message || 'Không tải được mã giảm giá !!!')}</td>
          </tr>
        `;
      }
      window.SkareAPI.showToast(error.message || 'Không tải được mã giảm giá !!!', 'danger');
    } finally {
      isLoading = false;
    }
  }

  function openVoucherModal(voucher = null) {
    const modalEl = document.getElementById('modalVoucher');
    if (!modalEl || !window.bootstrap) return;

    const isEdit = Boolean(voucher);
    document.getElementById('voucher-modal-title-text').textContent = isEdit
      ? `Chỉnh Sửa Mã ${voucher.code}`
      : 'Thêm Mã Giảm Giá Mới';

    document.getElementById('voucher-id').value = isEdit ? String(voucher.voucher_id) : '';
    const codeInput = document.getElementById('voucher-code');
    const codeHint = document.getElementById('voucher-code-hint');
    codeInput.value = isEdit ? voucher.code : '';
    const lockCode = isEdit && Number(voucher.used_count || 0) > 0;
    codeInput.disabled = lockCode;
    if (codeHint) {
      codeHint.textContent = lockCode
        ? 'Mã đã có lượt sử dụng nên không thể đổi tên code !!!'
        : '3–40 ký tự: chữ in hoa, số, dấu - hoặc _';
    }

    document.getElementById('voucher-title').value = isEdit ? voucher.title || '' : '';
    document.getElementById('voucher-description').value = isEdit ? voucher.description || '' : '';
    document.getElementById('voucher-discount-type').value = isEdit ? voucher.discount_type || 'PERCENT' : 'PERCENT';
    document.getElementById('voucher-discount-value').value = isEdit ? voucher.discount_value : '';
    document.getElementById('voucher-max-discount').value =
      isEdit && voucher.max_discount_amount !== null ? voucher.max_discount_amount : '';
    document.getElementById('voucher-min-order').value = isEdit ? voucher.min_order_amount ?? 0 : 0;
    document.getElementById('voucher-usage-limit').value =
      isEdit && voucher.usage_limit !== null ? voucher.usage_limit : '';
    document.getElementById('voucher-per-user-limit').value =
      isEdit && voucher.per_user_limit !== null ? voucher.per_user_limit : '';
    document.getElementById('voucher-starts-at').value = toDatetimeLocalValue(
      isEdit ? voucher.starts_at : null
    );
    document.getElementById('voucher-ends-at').value =
      isEdit && voucher.ends_at ? toDatetimeLocalValue(voucher.ends_at) : '';
    document.getElementById('voucher-is-active').checked = isEdit ? Boolean(voucher.is_active) : true;

    syncDiscountTypeUI();
    window.bootstrap.Modal.getOrCreateInstance(modalEl).show();
  }

  async function handleSaveVoucher(e) {
    e.preventDefault();
    const id = document.getElementById('voucher-id')?.value.trim() || '';
    const startsRaw = document.getElementById('voucher-starts-at')?.value || '';
    const endsRaw = document.getElementById('voucher-ends-at')?.value || '';

    const payload = {
      code: document.getElementById('voucher-code')?.value.trim().toUpperCase(),
      title: document.getElementById('voucher-title')?.value.trim(),
      description: document.getElementById('voucher-description')?.value.trim() || null,
      discount_type: document.getElementById('voucher-discount-type')?.value || 'PERCENT',
      discount_value: document.getElementById('voucher-discount-value')?.value,
      max_discount_amount: document.getElementById('voucher-max-discount')?.value || null,
      min_order_amount: document.getElementById('voucher-min-order')?.value || 0,
      usage_limit: document.getElementById('voucher-usage-limit')?.value || null,
      per_user_limit: document.getElementById('voucher-per-user-limit')?.value || null,
      starts_at: startsRaw ? new Date(startsRaw).toISOString() : '',
      ends_at: endsRaw ? new Date(endsRaw).toISOString() : null,
      is_active: Boolean(document.getElementById('voucher-is-active')?.checked),
    };

    const btn = document.getElementById('btn-save-voucher');
    const originalHtml = btn ? btn.innerHTML : '';
    if (btn) {
      btn.disabled = true;
      btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Đang lưu mã giảm giá...';
    }

    try {
      const endpoint = id ? `/vouchers/admin/${id}` : '/vouchers/admin';
      const method = id ? 'PUT' : 'POST';
      const res = await window.SkareAPI.request(endpoint, {
        method,
        body: JSON.stringify(payload),
      });

      window.SkareAPI.showToast(res?.message || 'Lưu mã giảm giá thành công !!!', 'success');
      const modalEl = document.getElementById('modalVoucher');
      if (modalEl && window.bootstrap) {
        window.bootstrap.Modal.getInstance(modalEl)?.hide();
      }
      await loadVouchers();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Lưu mã giảm giá thất bại !!!', 'danger');
    } finally {
      if (btn && document.body.contains(btn)) {
        btn.disabled = false;
        btn.innerHTML = originalHtml;
      }
    }
  }

  async function handleToggleVoucher(voucherId, btn) {
    const voucher = cachedVouchers.find((v) => Number(v.voucher_id) === Number(voucherId));
    if (!voucher) return;
    if (btn) btn.disabled = true;
    try {
      const res = await window.SkareAPI.request(`/vouchers/admin/${voucherId}/toggle`, {
        method: 'PATCH',
        body: JSON.stringify({ is_active: !voucher.is_active }),
      });
      window.SkareAPI.showToast(res?.message || 'Cập nhật trạng thái mã thành công !!!', 'success');
      await loadVouchers();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Cập nhật thất bại !!!', 'danger');
    } finally {
      if (btn && document.body.contains(btn)) btn.disabled = false;
    }
  }

  async function handleDeleteVoucher(voucherId, btn) {
    const voucher = cachedVouchers.find((v) => Number(v.voucher_id) === Number(voucherId));
    if (!voucher) return;

    const hasUsage =
      Number(voucher.reference_count || 0) > 0 || Number(voucher.used_count || 0) > 0;
    if (hasUsage) {
      window.SkareAPI.showToast(
        `Mã ${voucher.code} đã được đơn hàng sử dụng nên không thể xóa. Vui lòng dùng nút Tạm ngưng !!!`,
        'warning'
      );
      return;
    }

    if (!window.confirm(`Xóa vĩnh viễn mã giảm giá ${voucher.code}?`)) return;
    if (btn) btn.disabled = true;
    try {
      const res = await window.SkareAPI.request(`/vouchers/admin/${voucherId}`, {
        method: 'DELETE',
      });
      window.SkareAPI.showToast(res?.message || 'Đã xóa mã giảm giá !!!', 'success');
      await loadVouchers();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Không xóa được mã giảm giá !!!', 'danger');
    } finally {
      if (btn && document.body.contains(btn)) btn.disabled = false;
    }
  }

  function bindEvents() {
    if (eventsBound) return;
    eventsBound = true;

    document.addEventListener('input', (e) => {
      if (!isVouchersPage()) return;
      if (e.target && e.target.id === 'voucher-search-input') {
        clearTimeout(searchTimer);
        searchTimer = setTimeout(() => {
          loadVouchers();
        }, 300);
      }
    });

    document.addEventListener('change', (e) => {
      if (!isVouchersPage()) return;
      if (e.target && e.target.id === 'voucher-status-filter') {
        loadVouchers();
        return;
      }
      if (e.target && e.target.id === 'voucher-discount-type') {
        syncDiscountTypeUI();
      }
    });

    document.addEventListener('submit', (e) => {
      if (!isVouchersPage()) return;
      if (e.target && e.target.id === 'form-voucher') {
        handleSaveVoucher(e);
      }
    });

    document.addEventListener('click', (e) => {
      if (!isVouchersPage()) return;

      if (e.target.closest('#btn-open-create-voucher')) {
        openVoucherModal(null);
        return;
      }

      const editBtn = e.target.closest('button[data-edit-voucher]');
      if (editBtn) {
        const id = Number(editBtn.getAttribute('data-edit-voucher'));
        const voucher = cachedVouchers.find((v) => Number(v.voucher_id) === id);
        if (voucher) openVoucherModal(voucher);
        return;
      }

      const toggleBtn = e.target.closest('button[data-toggle-voucher]');
      if (toggleBtn) {
        handleToggleVoucher(toggleBtn.getAttribute('data-toggle-voucher'), toggleBtn);
        return;
      }

      const delBtn = e.target.closest('button[data-delete-voucher]');
      if (delBtn) {
        handleDeleteVoucher(delBtn.getAttribute('data-delete-voucher'), delBtn);
      }
    });
  }

  function initVouchersPage() {
    if (!isVouchersPage()) return;
    bindEvents();
    loadVouchers();
  }

  document.addEventListener('DOMContentLoaded', initVouchersPage);
  document.addEventListener('skare:page-loaded', initVouchersPage);
})(window, document);