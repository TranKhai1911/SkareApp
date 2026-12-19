/**
 * SKARE ADMIN POS & AI SKIN ANALYSIS CONTROLLER
 * Tích hợp API:
 * - POST /api/ai/analyze (form-data field "image")
 * - GET /api/products (lọc theo skin_type / acne_level / search)
 * - POST /api/orders
 */
(function (window, document) {
  let posProducts = [];
  let cart = [];
  let searchTimer = null;
  let eventsBound = false;

  function isPosPage() {
    return document.body?.dataset?.page === 'pos-ai';
  }

  function renderProductsTable(products) {
    const tbody = document.getElementById('pos-products-body');
    if (!tbody) return;

    if (!products.length) {
      tbody.innerHTML = `
        <tr>
          <td colspan="5" class="text-center py-3 text-secondary">Không có sản phẩm phù hợp.</td>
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
                <img class="product-thumb" src="${window.SkareAPI.resolveImageUrl(p.image_url)}" alt="${p.name}">
                <div class="table-text-wrap">
                  <strong>${p.name}</strong>
                  <div class="text-secondary" style="font-size:11px;">${p.category_name || 'Mỹ phẩm'}</div>
                </div>
              </div>
            </td>
            <td><span class="skin-badge all">${p.target_skin_type || 'All'} / ${p.target_acne_level || 'Level_0'}</span></td>
            <td><strong>${window.SkareAPI.formatCurrency(p.price)}</strong></td>
            <td>${p.stock ?? 0}</td>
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
    const totalEl = document.getElementById('pos-cart-total');
    if (!tbody || !totalEl) return;

    if (!cart.length) {
      tbody.innerHTML = `
        <tr>
          <td colspan="4" class="text-center py-3 text-secondary">Chưa có sản phẩm trong giỏ.</td>
        </tr>
      `;
      totalEl.textContent = '0 đ';
      return;
    }

    let total = 0;
    tbody.innerHTML = cart
      .map((item) => {
        const lineTotal = Number(item.price) * item.quantity;
        total += lineTotal;
        return `
          <tr>
            <td class="table-text-wrap">
              <strong>${item.name}</strong>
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

    totalEl.textContent = window.SkareAPI.formatCurrency(total);
  }

  function addToCart(productId) {
    const product = posProducts.find((p) => Number(p.product_id) === Number(productId));
    if (!product) return;
    if (Number(product.stock || 0) <= 0) {
      window.SkareAPI.showToast('Sản phẩm đã hết hàng.', 'warning');
      return;
    }

    const existing = cart.find((item) => Number(item.product_id) === Number(productId));
    if (existing) {
      if (existing.quantity >= Number(product.stock)) {
        window.SkareAPI.showToast('Vượt quá số lượng tồn kho.', 'warning');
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
    renderProductsTable(posProducts);
  }

  async function handleAnalyzeFace() {
    const fileInput = document.getElementById('pos-ai-image');
    const file = fileInput?.files?.[0];
    if (!file) {
      window.SkareAPI.showToast('Vui lòng chọn ảnh khuôn mặt trước khi phân tích.', 'warning');
      return;
    }

    const btn = document.getElementById('btn-pos-analyze');
    const originalHtml = btn ? btn.innerHTML : '';
    if (btn) {
      btn.disabled = true;
      btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Đang phân tích AI...';
    }

    try {
      const formData = new FormData();
      formData.append('image', file);

      const res = await window.SkareAPI.request('/ai/analyze', {
        method: 'POST',
        body: formData,
      });

      const payload = res?.data || {};
      const display = payload.display || {};
      const raw = payload.raw || {};

      document.getElementById('pos-ai-empty')?.classList.add('d-none');
      document.getElementById('pos-ai-result')?.classList.remove('d-none');

      document.getElementById('pos-res-skin').textContent = display.skin_type || raw.skin_type || '-';
      document.getElementById('pos-res-acne').textContent = display.acne_level || raw.acne_level || '-';
      document.getElementById('pos-res-area').textContent = display.sensitive_area || '-';
      document.getElementById('pos-res-conf').textContent = display.confidence || '-';

      const protoList = document.getElementById('pos-res-protocols');
      if (protoList) {
        const protocols = Array.isArray(display.protocols) ? display.protocols : [];
        protoList.innerHTML = protocols.map((p) => `<li>${p}</li>`).join('');
      }

      const heading = document.getElementById('pos-products-heading');
      if (heading) {
        heading.textContent = `2. Sản Phẩm Gợi Ý (${raw.skin_type || 'All'} / ${raw.acne_level || 'Level_0'})`;
      }

      await loadPosProducts({
        skin_type: raw.skin_type,
        acne_level: raw.acne_level,
      });

      if (!posProducts.length && raw.skin_type) {
        await loadPosProducts({ skin_type: raw.skin_type });
      }

      window.SkareAPI.showToast('Phân tích da AI thành công!', 'success');
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Phân tích AI thất bại.', 'danger');
    } finally {
      if (btn) {
        btn.disabled = false;
        btn.innerHTML = originalHtml;
      }
    }
  }

  async function handleCreateOrder() {
    if (!cart.length) {
      window.SkareAPI.showToast('Giỏ hàng đang trống.', 'warning');
      return;
    }

    const address = document.getElementById('pos-order-address')?.value.trim() || 'Mua tại quầy (POS)';
    const btn = document.getElementById('btn-pos-create-order');
    const originalHtml = btn ? btn.innerHTML : '';
    if (btn) {
      btn.disabled = true;
      btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Đang tạo đơn...';
    }

    try {
      const res = await window.SkareAPI.request('/orders', {
        method: 'POST',
        body: JSON.stringify({
          address,
          items: cart.map((item) => ({
            product_id: item.product_id,
            quantity: item.quantity,
          })),
        }),
      });

      cart = [];
      renderCart();
      window.SkareAPI.showToast(`Tạo đơn hàng #${res?.order?.order_id || ''} thành công!`, 'success');
      await loadPosProducts();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Tạo đơn hàng thất bại.', 'danger');
    } finally {
      if (btn) {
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
      if (e.target && e.target.id === 'pos-ai-image') {
        const file = e.target.files?.[0];
        if (!file) return;
        const previewWrap = document.getElementById('pos-ai-preview-wrap');
        const previewImg = document.getElementById('pos-ai-preview-img');
        if (previewWrap && previewImg) {
          previewImg.src = URL.createObjectURL(file);
          previewWrap.classList.remove('d-none');
        }
      }
    });

    document.addEventListener('input', (e) => {
      if (!isPosPage()) return;
      if (e.target && e.target.id === 'pos-product-search') {
        clearTimeout(searchTimer);
        searchTimer = setTimeout(() => {
          loadPosProducts({ search: e.target.value.trim() });
        }, 300);
      }
    });

    document.addEventListener('click', (e) => {
      if (!isPosPage()) return;

      if (e.target.closest('#btn-pos-analyze')) {
        handleAnalyzeFace();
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
            window.SkareAPI.showToast('Vượt quá số lượng tồn kho.', 'warning');
            return;
          }
          item.quantity += 1;
          renderCart();
        }
        return;
      }

      const removeBtn = e.target.closest('#pos-cart-body button[data-remove-cart]');
      if (removeBtn) {
        const id = Number(removeBtn.getAttribute('data-remove-cart'));
        cart = cart.filter((c) => Number(c.product_id) !== id);
        renderCart();
        return;
      }

      if (e.target.closest('#btn-pos-clear-cart')) {
        cart = [];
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
      await loadPosProducts();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Không tải được sản phẩm.', 'danger');
    }
  }

  document.addEventListener('DOMContentLoaded', initPosPage);
  document.addEventListener('skare:page-loaded', initPosPage);
})(window, document);
