/**
 * SKARE ADMIN POS CONTROLLER
 */
(function (window, document) {
  let posProducts = [];
  let cart = [];
  let appliedVoucher = null;
  const knownSkinTypes = new Set();
  const knownAcneLevels = new Set();
  let searchTimer = null;
  let eventsBound = false;

  function isPosPage() {
    return document.body?.dataset?.page === 'pos-ai';
  }

  function escapeHtml(value) {
    return String(value ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function getActiveFilters() {
    return {
      skin_type: document.getElementById('pos-skin-filter')?.value.trim() || '',
      acne_level: document.getElementById('pos-acne-filter')?.value.trim() || '',
      search: document.getElementById('pos-product-search')?.value.trim() || '',
    };
  }

  function getCartSubtotal() {
    return cart.reduce((sum, item) => sum + Number(item.price) * item.quantity, 0);
  }

  function setVoucherFeedback(message, type = 'muted') {
    const el = document.getElementById('pos-voucher-feedback');
    if (!el) return;
    if (!message) {
      el.textContent = '';
      el.className = 'mt-1';
      return;
    }
    const clsMap = {
      success: 'text-success fw-semibold',
      danger: 'text-danger fw-semibold',
      warning: 'text-warning fw-semibold',
      muted: 'text-secondary',
    };
    el.className = `mt-1 ${clsMap[type] || 'text-secondary'}`;
    el.textContent = message;
  }

  function updateTotalsDisplay() {
    const subtotalEl = document.getElementById('pos-cart-subtotal');
    const discountRow = document.getElementById('pos-discount-row');
    const discountLabel = document.getElementById('pos-discount-label');
    const discountAmtEl = document.getElementById('pos-discount-amount');
    const totalEl = document.getElementById('pos-cart-total');
    const removeBtn = document.getElementById('btn-pos-remove-voucher');

    const subtotal = getCartSubtotal();
    const discount =
      appliedVoucher && cart.length > 0 ? Number(appliedVoucher.discount_amount || 0) : 0;
    const finalTotal = Math.max(0, subtotal - discount);

    if (subtotalEl) subtotalEl.textContent = window.SkareAPI.formatCurrency(subtotal);
    if (discountRow && discountLabel && discountAmtEl) {
      if (appliedVoucher && discount > 0) {
        discountRow.classList.remove('d-none');
        discountLabel.textContent = `Giảm (${appliedVoucher.code}):`;
        discountAmtEl.textContent = `-${window.SkareAPI.formatCurrency(discount)}`;
      } else {
        discountRow.classList.add('d-none');
      }
    }
    if (removeBtn) {
      removeBtn.classList.toggle('d-none', !appliedVoucher);
    }
    if (totalEl) totalEl.textContent = window.SkareAPI.formatCurrency(finalTotal);
  }

  function invalidateVoucherPreview(reason = '') {
    const hadVoucher = Boolean(appliedVoucher);
    appliedVoucher = null;
    if (hadVoucher && reason) {
      setVoucherFeedback(reason, 'warning');
    } else if (hadVoucher && !cart.length) {
      setVoucherFeedback('');
    }
    updateTotalsDisplay();
  }

  function populateFilterOptions(products) {
    let skinAdded = false;
    let acneAdded = false;

    products.forEach((p) => {
      if (p.target_skin_type && !knownSkinTypes.has(p.target_skin_type)) {
        knownSkinTypes.add(p.target_skin_type);
        skinAdded = true;
      }
      if (p.target_acne_level && !knownAcneLevels.has(p.target_acne_level)) {
        knownAcneLevels.add(p.target_acne_level);
        acneAdded = true;
      }
    });

    const skinSelect = document.getElementById('pos-skin-filter');
    if (skinSelect && (skinAdded || skinSelect.options.length <= 1)) {
      const current = skinSelect.value;
      const options = Array.from(knownSkinTypes).sort();
      skinSelect.innerHTML =
        '<option value="">Tất cả loại da</option>' +
        options.map((v) => `<option value="${escapeHtml(v)}">${escapeHtml(v)}</option>`).join('');
      skinSelect.value = current;
    }

    const acneSelect = document.getElementById('pos-acne-filter');
    if (acneSelect && (acneAdded || acneSelect.options.length <= 1)) {
      const current = acneSelect.value;
      const options = Array.from(knownAcneLevels).sort();
      acneSelect.innerHTML =
        '<option value="">Tất cả mức mụn</option>' +
        options.map((v) => `<option value="${escapeHtml(v)}">${escapeHtml(v)}</option>`).join('');
      acneSelect.value = current;
    }
  }

  function renderProductsTable(products) {
    const tbody = document.getElementById('pos-products-body');
    const heading = document.getElementById('pos-products-heading');
    if (heading) {
      heading.textContent = `1. Danh Sách Sản Phẩm & Kho Hàng (${products.length})`;
    }
    if (!tbody) return;

    if (!products.length) {
      tbody.innerHTML = `
        <tr>
          <td colspan="5" class="text-center py-3 text-secondary">Không có sản phẩm phù hợp !!!</td>
        </tr>
      `;
      return;
    }

    tbody.innerHTML = products
      .map((p) => {
        const disabled = Number(p.stock || 0) <= 0 ? 'disabled' : '';
        return `
          <tr>
            <td>
              <div class="d-flex align-items-center gap-2">
                <img class="product-thumb" src="${escapeHtml(window.SkareAPI.resolveImageUrl(p.image_url))}" alt="${escapeHtml(p.name)}">
                <div class="table-text-wrap">
                  <strong>${escapeHtml(p.name)}</strong>
                  <div class="text-secondary" style="font-size:11px;">${escapeHtml(p.category_name || 'Mỹ phẩm')}</div>
                </div>
              </div>
            </td>
            <td><span class="skin-badge all">${escapeHtml(p.target_skin_type || 'All')} / ${escapeHtml(p.target_acne_level || 'Level_0')}</span></td>
            <td><strong>${window.SkareAPI.formatCurrency(p.price)}</strong></td>
            <td>${Number(p.stock ?? 0)}</td>
            <td>
              <button type="button" class="btn-sm-sk btn-approve" data-add-cart="${p.product_id}" ${disabled}>
                <i class="fa-solid fa-plus"></i>
              </button>
            </td>
          </tr>
        `;
      })
      .join('');
  }

  function renderCart() {
    const tbody = document.getElementById('pos-cart-body');
    if (!tbody) return;

    if (!cart.length) {
      tbody.innerHTML = `
        <tr>
          <td colspan="4" class="text-center py-3 text-secondary">Chưa có sản phẩm nào trong giỏ hàng !!!</td>
        </tr>
      `;
      updateTotalsDisplay();
      return;
    }

    tbody.innerHTML = cart
      .map((item) => {
        const lineTotal = Number(item.price) * item.quantity;
        return `
          <tr>
            <td class="table-text-wrap">
              <strong>${escapeHtml(item.name)}</strong>
              <div class="text-secondary" style="font-size:11px;">${window.SkareAPI.formatCurrency(item.price)}</div>
            </td>
            <td>
              <div class="d-flex align-items-center gap-1">
                <button type="button" class="btn-sm-sk btn-soft-edit px-2" data-qty-minus="${item.product_id}">-</button>
                <span class="fw-bold px-1">${item.quantity}</span>
                <button type="button" class="btn-sm-sk btn-soft-edit px-2" data-qty-plus="${item.product_id}">+</button>
              </div>
            </td>
            <td><strong style="color:#e11d48;">${window.SkareAPI.formatCurrency(lineTotal)}</strong></td>
            <td>
              <button type="button" class="btn-sm-sk btn-cancel px-2" data-remove-cart="${item.product_id}">
                <i class="fa-solid fa-xmark"></i>
              </button>
            </td>
          </tr>
        `;
      })
      .join('');

    updateTotalsDisplay();
  }

  function addToCart(productId) {
    const product = posProducts.find((p) => Number(p.product_id) === Number(productId));
    if (!product) return;
    if (Number(product.stock || 0) <= 0) {
      window.SkareAPI.showToast('Sản phẩm đã hết hàng !!!', 'warning');
      return;
    }

    const existing = cart.find((item) => Number(item.product_id) === Number(productId));
    if (existing) {
      if (existing.quantity >= Number(product.stock)) {
        window.SkareAPI.showToast('Vượt quá số lượng sản phẩm đang tồn kho !!!', 'warning');
        return;
      }
      existing.quantity += 1;
    } else {
      cart.push({
        product_id: product.product_id,
        name: product.name,
        price: Number(product.price),
        stock: Number(product.stock),
        quantity: 1,
      });
    }
    invalidateVoucherPreview('Giỏ hàng vừa thay đổi — bấm Áp Mã để tính lại !!!');
    renderCart();
  }

  async function loadPosProducts(filters = {}) {
    const params = new URLSearchParams();
    if (filters.skin_type) params.set('skin_type', filters.skin_type);
    if (filters.acne_level) params.set('acne_level', filters.acne_level);
    if (filters.search) params.set('search', filters.search);

    const qs = params.toString() ? `?${params.toString()}` : '';
    const data = await window.SkareAPI.request(`/products${qs}`);
    posProducts = Array.isArray(data) ? data : [];
    populateFilterOptions(posProducts);
    renderProductsTable(posProducts);
  }

  async function handleApplyVoucher() {
    if (!cart.length) {
      setVoucherFeedback('Vui lòng thêm sản phẩm vào giỏ trước khi áp mã !!!', 'warning');
      window.SkareAPI.showToast('Giỏ hàng đang trống.', 'warning');
      return;
    }

    const voucherInput = document.getElementById('pos-voucher-code');
    const code = voucherInput?.value.trim().toUpperCase() || '';
    if (!code) {
      setVoucherFeedback('Vui lòng nhập mã giảm giá !!!', 'warning');
      voucherInput?.focus();
      return;
    }

    const btn = document.getElementById('btn-pos-apply-voucher');
    const originalHtml = btn ? btn.innerHTML : '';
    if (btn) {
      btn.disabled = true;
      btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i>';
    }

    try {
      const res = await window.SkareAPI.request('/vouchers/validate', {
        method: 'POST',
        body: JSON.stringify({
          code,
          items: cart.map((item) => ({
            product_id: item.product_id,
            quantity: item.quantity,
          })),
        }),
      });

      appliedVoucher = {
        code: res?.voucher?.code || code,
        title: res?.voucher?.title || '',
        discount_amount: Number(res?.discount_amount || 0),
        subtotal: Number(res?.subtotal || getCartSubtotal()),
        final_total: Number(res?.final_total || 0),
      };
      if (voucherInput) voucherInput.value = appliedVoucher.code;

      setVoucherFeedback(
        `Áp dụng ${appliedVoucher.code} thành công (-${window.SkareAPI.formatCurrency(appliedVoucher.discount_amount)})`,
        'success'
      );
      window.SkareAPI.showToast(
        res?.message || `Đã áp dụng mã ${appliedVoucher.code}!`,
        'success'
      );
      updateTotalsDisplay();
    } catch (error) {
      appliedVoucher = null;
      setVoucherFeedback(error.message || 'Mã giảm giá không hợp lệ !!!', 'danger');
      window.SkareAPI.showToast(error.message || 'Mã giảm giá không hợp lệ !!!', 'danger');
      updateTotalsDisplay();
    } finally {
      if (btn && document.body.contains(btn)) {
        btn.disabled = false;
        btn.innerHTML = originalHtml;
      }
    }
  }

  function handleRemoveVoucher() {
    appliedVoucher = null;
    const voucherInput = document.getElementById('pos-voucher-code');
    if (voucherInput) voucherInput.value = '';
    setVoucherFeedback('');
    updateTotalsDisplay();
  }

  async function handleCreateOrder() {
    if (!cart.length) {
      window.SkareAPI.showToast('Giỏ hàng đang trống !!!', 'warning');
      return;
    }

    const addressInput = document.getElementById('pos-order-address');
    const voucherInput = document.getElementById('pos-voucher-code');
    const noteInput = document.getElementById('pos-order-note');
    const methodSelect = document.getElementById('pos-payment-method');
    const statusSelect = document.getElementById('pos-payment-status');
    const completeNowCheck = document.getElementById('pos-complete-now');

    const address = addressInput?.value.trim() || 'Mua tại quầy (POS)';
    const paymentMethod = methodSelect?.value || 'CASH';
    const paymentStatus = statusSelect?.value || (paymentMethod === 'CASH' ? 'PAID' : 'UNPAID');
    const voucherCode = appliedVoucher?.code || voucherInput?.value.trim().toUpperCase() || '';
    const note = noteInput?.value.trim() || '';
    const completeNow = Boolean(completeNowCheck?.checked);

    const btn = document.getElementById('btn-pos-create-order');
    const originalHtml = btn ? btn.innerHTML : '';
    if (btn) {
      btn.disabled = true;
      btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Đang khởi tạo đơn hàng...';
    }

    try {
      const payload = {
        address,
        payment_method: paymentMethod,
        payment_status: paymentStatus,
        items: cart.map((item) => ({
          product_id: item.product_id,
          quantity: item.quantity,
        })),
      };
      if (voucherCode) payload.voucher_code = voucherCode;
      if (note) payload.note = note;

      const res = await window.SkareAPI.request('/orders', {
        method: 'POST',
        body: JSON.stringify(payload),
      });

      const createdOrderId = res?.order?.order_id;
      const discountAmount = Number(res?.discount_amount || 0);
      const finalTotal = Number(res?.total_amount ?? res?.order?.total_amount ?? 0);

      let completedImmediately = false;
      if (completeNow && createdOrderId) {
        try {
          await window.SkareAPI.request(`/orders/${createdOrderId}/status`, {
            method: 'PUT',
            body: JSON.stringify({
              status: 'DELIVERED',
              payment_status: paymentStatus,
            }),
          });
          completedImmediately = true;
        } catch (statusErr) {
          window.SkareAPI.showToast(
            `Đã tạo đơn #SKARE-${createdOrderId}, nhưng chưa tự chuyển Hoàn thành: ${statusErr.message}`,
            'warning'
          );
        }
      }

      cart = [];
      appliedVoucher = null;
      renderCart();
      if (voucherInput) voucherInput.value = '';
      setVoucherFeedback('');
      if (noteInput) noteInput.value = '';
      if (addressInput) addressInput.value = 'Mua tại quầy (POS)';

      const discountText =
        discountAmount > 0 ? ` (giảm ${window.SkareAPI.formatCurrency(discountAmount)})` : '';
      const totalText = finalTotal > 0 ? ` — ${window.SkareAPI.formatCurrency(finalTotal)}` : '';
      const stateText = completedImmediately ? ' [Hoàn thành]' : '';
      window.SkareAPI.showToast(
        `Tạo đơn #SKARE-${createdOrderId || ''}${stateText}${totalText}${discountText} thành công!`,
        'success'
      );

      await loadPosProducts(getActiveFilters());
      window.updateSidebarOrderCount?.();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Khởi tạo đơn hàng thất bại !!!', 'danger');
    } finally {
      if (btn && document.body.contains(btn)) {
        btn.disabled = false;
        btn.innerHTML = originalHtml;
      }
    }
  }

  function bindEvents() {
    if (eventsBound) return;
    eventsBound = true;

    document.addEventListener('change', (e) => {
      if (!isPosPage()) return;

      if (e.target && (e.target.id === 'pos-skin-filter' || e.target.id === 'pos-acne-filter')) {
        loadPosProducts(getActiveFilters()).catch((err) =>
          window.SkareAPI.showToast(err.message || 'Không tải được sản phẩm !!!', 'danger')
        );
        return;
      }

      if (e.target && e.target.id === 'pos-payment-method') {
        const method = e.target.value;
        const statusSelect = document.getElementById('pos-payment-status');
        const completeCheck = document.getElementById('pos-complete-now');
        if (method === 'CASH') {
          if (statusSelect) statusSelect.value = 'PAID';
          if (completeCheck) completeCheck.checked = true;
        } else {
          if (statusSelect) statusSelect.value = 'UNPAID';
          if (completeCheck) completeCheck.checked = false;
        }
      }
    });

    document.addEventListener('input', (e) => {
      if (!isPosPage()) return;
      if (e.target && e.target.id === 'pos-product-search') {
        clearTimeout(searchTimer);
        searchTimer = setTimeout(() => {
          loadPosProducts(getActiveFilters()).catch((err) =>
            window.SkareAPI.showToast(err.message || 'Không tải được sản phẩm !!!', 'danger')
          );
        }, 300);
        return;
      }
      if (e.target && e.target.id === 'pos-voucher-code') {
        const typed = e.target.value.trim().toUpperCase();
        if (appliedVoucher && typed !== appliedVoucher.code) {
          invalidateVoucherPreview('Mã đã sửa — bấm Áp Mã để kiểm tra lại !!!');
        } else if (!typed) {
          invalidateVoucherPreview('');
          setVoucherFeedback('');
        }
      }
    });

    document.addEventListener('keydown', (e) => {
      if (!isPosPage()) return;
      if (e.target && e.target.id === 'pos-voucher-code' && e.key === 'Enter') {
        e.preventDefault();
        handleApplyVoucher();
      }
    });

    document.addEventListener('click', (e) => {
      if (!isPosPage()) return;

      if (e.target.closest('#btn-pos-apply-voucher')) {
        handleApplyVoucher();
        return;
      }

      if (e.target.closest('#btn-pos-remove-voucher')) {
        handleRemoveVoucher();
        return;
      }

      const addBtn = e.target.closest('#pos-products-body button[data-add-cart]');
      if (addBtn) {
        addToCart(addBtn.getAttribute('data-add-cart'));
        return;
      }

      const minusBtn = e.target.closest('#pos-cart-body button[data-qty-minus]');
      if (minusBtn) {
        const id = Number(minusBtn.getAttribute('data-qty-minus'));
        const item = cart.find((c) => Number(c.product_id) === id);
        if (item) {
          item.quantity -= 1;
          if (item.quantity <= 0) {
            cart = cart.filter((c) => Number(c.product_id) !== id);
          }
          invalidateVoucherPreview('Giỏ hàng vừa thay đổi — bấm Áp Mã để tính lại !!!');
          renderCart();
        }
        return;
      }

      const plusBtn = e.target.closest('#pos-cart-body button[data-qty-plus]');
      if (plusBtn) {
        const id = Number(plusBtn.getAttribute('data-qty-plus'));
        const item = cart.find((c) => Number(c.product_id) === id);
        if (item) {
          if (item.quantity >= item.stock) {
            window.SkareAPI.showToast('Vượt quá số lượng sản phẩm đang tồn kho !!!', 'warning');
            return;
          }
          item.quantity += 1;
          invalidateVoucherPreview('Giỏ hàng vừa thay đổi — bấm Áp Mã để tính lại !!!');
          renderCart();
        }
        return;
      }

      const removeBtn = e.target.closest('#pos-cart-body button[data-remove-cart]');
      if (removeBtn) {
        const id = Number(removeBtn.getAttribute('data-remove-cart'));
        cart = cart.filter((c) => Number(c.product_id) !== id);
        invalidateVoucherPreview('Giỏ hàng vừa thay đổi — bấm Áp Mã để tính lại !!!');
        renderCart();
        return;
      }

      if (e.target.closest('#btn-pos-clear-cart')) {
        cart = [];
        invalidateVoucherPreview('');
        setVoucherFeedback('');
        renderCart();
        return;
      }

      if (e.target.closest('#btn-pos-create-order')) {
        handleCreateOrder();
      }
    });
  }

  async function initPosPage() {
    if (!isPosPage()) return;
    bindEvents();
    renderCart();
    try {
      await loadPosProducts(getActiveFilters());
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Không tải được sản phẩm !!!', 'danger');
    }
  }

  document.addEventListener('DOMContentLoaded', initPosPage);
  document.addEventListener('skare:page-loaded', initPosPage);
})(window, document);