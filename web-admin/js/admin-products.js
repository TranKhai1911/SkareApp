(function (window, document) {
  let categoriesCache = [];
  let brandsCache = [];
  let productsCache = [];
  let selectedCategoryId = '';
  let selectedBrandId = '';
  let activeProductId = null;
  let activeCategoryId = null;
  let activeBrandId = null;
  let searchDebounce = null;
  let eventsBound = false;

  const FALLBACK_IMG =
    "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E%3Crect width='64' height='64' rx='10' fill='%23f0fdfa'/%3E%3Crect x='25' y='10' width='14' height='8' rx='2' fill='%230e7490'/%3E%3Crect x='20' y='20' width='24' height='32' rx='6' fill='%2306b6d4' opacity='0.22' stroke='%230e7490' stroke-width='2.5'/%3E%3C/svg%3E";

  function isProductsPage() {
    return document.body?.dataset?.page === 'products';
  }

  function escapeHtml(str) {
    return String(str ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function hideModal(modalId) {
    const el = document.getElementById(modalId);
    if (el && window.bootstrap) {
      const instance = window.bootstrap.Modal.getInstance(el) || new window.bootstrap.Modal(el);
      instance.hide();
    }
  }

  function showModal(modalId) {
    const el = document.getElementById(modalId);
    if (el && window.bootstrap) {
      const instance = window.bootstrap.Modal.getInstance(el) || new window.bootstrap.Modal(el);
      instance.show();
    }
  }

  function getSkinBadgeClass(skinType) {
    const val = (skinType || '').toLowerCase();
    if (val === 'oily') return 'oil';
    if (val === 'dry') return 'dry';
    if (val === 'normal') return 'acne';
    return 'all';
  }

  function formatSkinLabel(skinType, acneLevel) {
    const skinMap = {
      Oily: 'Da Dầu',
      Dry: 'Da Khô',
      Normal: 'Da Thường',
      All: 'Mọi Loại Da',
    };
    const skinText = skinMap[skinType] || skinType || 'Mọi Loại Da';
    return acneLevel ? `${skinText} / ${acneLevel.replace('_', ' ')}` : skinText;
  }

  function populateCategorySelects() {
    const selectIds = ['add-product-category', 'edit-product-category'];
    selectIds.forEach((id) => {
      const select = document.getElementById(id);
      if (!select) return;
      const currentVal = select.value;
      select.innerHTML = '<option value="">-- Chọn danh mục --</option>';
      categoriesCache.forEach((cat) => {
        const opt = document.createElement('option');
        opt.value = cat.category_id;
        opt.textContent = cat.name;
        select.appendChild(opt);
      });
      if (currentVal) select.value = currentVal;
    });
  }

  function populateBrandSelects() {
    const selectIds = ['add-product-brand', 'edit-product-brand'];
    selectIds.forEach((id) => {
      const select = document.getElementById(id);
      if (!select) return;
      const currentVal = select.value;
      select.innerHTML = '<option value="">-- Chọn thương hiệu --</option>';
      brandsCache.forEach((brand) => {
        const opt = document.createElement('option');
        opt.value = brand.brand_id;
        opt.textContent = brand.name;
        select.appendChild(opt);
      });
      if (currentVal) select.value = currentVal;
    });
  }

  function renderCategories() {
    const container = document.getElementById('category-pills-list');
    if (!container) return;

    if (!categoriesCache.length) {
      container.innerHTML = '<span class="text-secondary" style="font-size:13px;">Chưa có danh mục nào !!!</span>';
      return;
    }

    const allPill = `
      <span class="category-pill ${selectedCategoryId === '' ? 'bg-info bg-opacity-25 border-info' : ''}"
            data-category-id="" style="cursor:pointer;">
        Tất Cả (${productsCache.length} SP)
      </span>
    `;

    const catPills = categoriesCache
      .map((cat) => {
        const count = productsCache.filter((p) => Number(p.category_id) === Number(cat.category_id)).length;
        const isActive = String(selectedCategoryId) === String(cat.category_id);
        return `
          <span class="category-pill ${isActive ? 'bg-info bg-opacity-25 border-info' : ''}"
                data-category-id="${cat.category_id}" style="cursor:pointer;">
            ${escapeHtml(cat.name)} (${count} SP)
            <i class="fa-solid fa-xmark category-pill-remove" data-delete-category="${cat.category_id}" title="Xóa danh mục"></i>
          </span>
        `;
      })
      .join('');

    container.innerHTML = allPill + catPills;
  }

  function renderBrands() {
    const container = document.getElementById('brand-pills-list');
    if (!container) return;

    if (!brandsCache.length) {
      container.innerHTML = '<span class="text-secondary" style="font-size:13px;">Chưa có thương hiệu nào !!!</span>';
      return;
    }

    const allPill = `
      <span class="category-pill ${selectedBrandId === '' ? 'bg-info bg-opacity-25 border-info' : ''}"
            data-brand-id="" style="cursor:pointer;">
        Tất Cả (${productsCache.length} SP)
      </span>
    `;

    const brandPills = brandsCache
      .map((b) => {
        const count = productsCache.filter((p) => Number(p.brand_id) === Number(b.brand_id)).length;
        const isActive = String(selectedBrandId) === String(b.brand_id);
        const logoHtml = b.logo_url
          ? `<img src="${escapeHtml(window.SkareAPI.resolveImageUrl(b.logo_url))}" alt="${escapeHtml(b.name)}"
                  onerror="this.style.display='none'"
                  style="width:16px;height:16px;object-fit:contain;border-radius:4px;margin-right:4px;">`
          : '';
        return `
          <span class="category-pill d-inline-flex align-items-center ${isActive ? 'bg-info bg-opacity-25 border-info' : ''}"
                data-brand-id="${b.brand_id}" style="cursor:pointer;">
            ${logoHtml}${escapeHtml(b.name)} (${count} SP)
            <i class="fa-solid fa-xmark category-pill-remove ms-1" data-delete-brand="${b.brand_id}" title="Xóa thương hiệu"></i>
          </span>
        `;
      })
      .join('');

    container.innerHTML = allPill + brandPills;
  }

  function renderProducts(products) {
    const tbody = document.getElementById('products-table-body');
    if (!tbody) return;

    if (!products.length) {
      tbody.innerHTML = `
        <tr>
          <td colspan="8" class="text-center py-4 text-secondary">
            Không tìm thấy sản phẩm nào hiện có trên shop !!!
          </td>
        </tr>
      `;
      return;
    }

    tbody.innerHTML = products
      .map((p) => {
        const stockNum = Number(p.stock || 0);
        const soldNum = Number(p.sold_count || 0);
        const priceNum = Number(p.price || 0);
        const origNum = Number(p.original_price || priceNum);
        const statusBadge =
          stockNum > 0
            ? '<span class="sk-badge sk-badge-success">Đang bán</span>'
            : '<span class="sk-badge sk-badge-danger">Hết hàng</span>';
        const imgSrc = window.SkareAPI.resolveImageUrl(p.image_url);
        const skinLabel = formatSkinLabel(p.target_skin_type, p.target_acne_level);
        const skinBadgeClass = getSkinBadgeClass(p.target_skin_type);
        const brandLabel = p.brand_name || p.brand || 'Chưa phân loại';

        const brandHtml = p.brand_logo_url
          ? `<div class="d-flex align-items-center gap-2">
               <img src="${escapeHtml(window.SkareAPI.resolveImageUrl(p.brand_logo_url))}" alt="${escapeHtml(brandLabel)}"
                    onerror="this.style.display='none'"
                    style="width:20px;height:20px;object-fit:contain;border-radius:4px;">
               <strong>${escapeHtml(brandLabel)}</strong>
             </div>`
          : `<strong>${escapeHtml(brandLabel)}</strong>`;

        const priceHtml =
          origNum > priceNum
            ? `<div><strong style="color:#0e7490;">${window.SkareAPI.formatCurrency(priceNum)}</strong></div>
               <div class="text-secondary text-decoration-line-through" style="font-size:11px;">${window.SkareAPI.formatCurrency(origNum)}</div>`
            : `<strong style="color:#0e7490;">${window.SkareAPI.formatCurrency(priceNum)}</strong>`;

        return `
          <tr data-product-id="${p.product_id}">
            <td>#SP-${p.product_id}</td>
            <td>
              <div class="d-flex align-items-center gap-2">
                <img class="product-thumb" src="${imgSrc}" onerror="this.onerror=null;this.src='${FALLBACK_IMG}'" alt="${escapeHtml(p.name)}">
                <div class="table-text-wrap">
                  <strong>${escapeHtml(p.name)}</strong>
                  <div class="text-secondary" style="font-size: 11px;">${escapeHtml(p.category_name || 'Chưa phân loại')}</div>
                </div>
              </div>
            </td>
            <td>${brandHtml}</td>
            <td>${priceHtml}</td>
            <td><span class="skin-badge ${skinBadgeClass}">${escapeHtml(skinLabel)}</span></td>
            <td>
              <div>Kho: <strong>${stockNum}</strong></div>
              <div class="text-secondary" style="font-size:11px;">Đã bán: ${soldNum}</div>
            </td>
            <td>${statusBadge}</td>
            <td>
              <div class="btn-action-group">
                <button type="button" class="btn-sm-sk btn-soft-view" data-action="view" data-id="${p.product_id}">
                  <i class="fa-regular fa-eye"></i> Xem
                </button>
                <button type="button" class="btn-sm-sk btn-soft-edit" data-action="edit" data-id="${p.product_id}">
                  <i class="fa-solid fa-pen"></i> Sửa
                </button>
                <button type="button" class="btn-sm-sk btn-cancel" data-action="delete" data-id="${p.product_id}">
                  <i class="fa-regular fa-trash-can"></i> Xóa
                </button>
              </div>
            </td>
          </tr>
        `;
      })
      .join('');
  }

  async function loadCategories() {
    const data = await window.SkareAPI.request('/products/categories/all');
    categoriesCache = Array.isArray(data) ? data : [];
    populateCategorySelects();
    renderCategories();
  }

  async function loadBrands() {
    const data = await window.SkareAPI.request('/products/brands/all');
    brandsCache = Array.isArray(data) ? data : [];
    populateBrandSelects();
    renderBrands();
  }

  async function loadProducts() {
    const searchVal = document.getElementById('product-search-input')?.value.trim() || '';
    const params = new URLSearchParams();
    if (selectedCategoryId) params.set('category_id', selectedCategoryId);
    if (selectedBrandId) params.set('brand_id', selectedBrandId);
    if (searchVal) params.set('search', searchVal);

    const queryString = params.toString() ? `?${params.toString()}` : '';
    const data = await window.SkareAPI.request(`/products${queryString}`);
    productsCache = Array.isArray(data) ? data : [];
    renderCategories();
    renderBrands();
    renderProducts(productsCache);
  }

  function resetUploadBox(fileInputId, defaultTitle) {
    const fileInput = document.getElementById(fileInputId);
    if (!fileInput) return;
    fileInput.value = '';
    const box = fileInput.closest('.image-upload-wrapper');
    const preview = box?.querySelector('.image-upload-preview');
    const title = box?.querySelector('.image-upload-title');
    if (preview) preview.innerHTML = '<i class="fa-regular fa-image"></i>';
    if (title && defaultTitle) title.textContent = defaultTitle;
  }

  function openDeleteCategory(categoryId, categoryName) {
    activeCategoryId = categoryId;
    const titleEl = document.getElementById('delete-category-name');
    if (titleEl) {
      titleEl.textContent = `Bạn muốn xóa danh mục "${categoryName}"?`;
    }
    showModal('modalDeleteCategory');
  }

  async function handleDeleteCategory() {
    if (!activeCategoryId) return;
    try {
      await window.SkareAPI.request(`/products/categories/${activeCategoryId}`, {
        method: 'DELETE',
      });
      if (String(selectedCategoryId) === String(activeCategoryId)) {
        selectedCategoryId = '';
      }
      hideModal('modalDeleteCategory');
      activeCategoryId = null;
      window.SkareAPI.showToast('Xóa danh mục thành công !!!', 'success');
      await Promise.all([loadCategories(), loadProducts()]);
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Xóa danh mục thất bại !!!', 'danger');
    }
  }

  async function handleCreateCategory() {
    const input = document.getElementById('add-category-name');
    const name = input?.value.trim() || '';
    if (!name) {
      window.SkareAPI.showToast('Vui lòng nhập tên danh mục !!!', 'warning');
      return;
    }

    try {
      await window.SkareAPI.request('/products/categories', {
        method: 'POST',
        body: JSON.stringify({ name }),
      });
      if (input) input.value = '';
      hideModal('modalAddCategory');
      window.SkareAPI.showToast('Thêm danh mục thành công !!!', 'success');
      await loadCategories();
    } catch (error) {
      window.SkareAPI.showToast(error.message, 'danger');
    }
  }

  function openDeleteBrand(brandId, brandName) {
    activeBrandId = brandId;
    const titleEl = document.getElementById('delete-brand-name');
    if (titleEl) {
      titleEl.textContent = `Bạn muốn xóa thương hiệu "${brandName}"?`;
    }
    showModal('modalDeleteBrand');
  }

  async function handleDeleteBrand() {
    if (!activeBrandId) return;
    try {
      await window.SkareAPI.request(`/products/brands/${activeBrandId}`, {
        method: 'DELETE',
      });
      if (String(selectedBrandId) === String(activeBrandId)) {
        selectedBrandId = '';
      }
      hideModal('modalDeleteBrand');
      activeBrandId = null;
      window.SkareAPI.showToast('Xóa thương hiệu thành công !!!', 'success');
      await Promise.all([loadBrands(), loadProducts()]);
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Xóa thương hiệu thất bại !!!', 'danger');
    }
  }

  async function handleCreateBrand() {
    const nameInput = document.getElementById('add-brand-name');
    const logoInput = document.getElementById('add-brand-logo-url');
    const name = nameInput?.value.trim() || '';
    const logoUrl = logoInput?.value.trim() || '';

    if (!name) {
      window.SkareAPI.showToast('Vui lòng nhập tên thương hiệu !!!', 'warning');
      return;
    }

    try {
      await window.SkareAPI.request('/products/brands', {
        method: 'POST',
        body: JSON.stringify({
          name,
          logo_url: logoUrl || null,
        }),
      });
      if (nameInput) nameInput.value = '';
      if (logoInput) logoInput.value = '';
      resetUploadBox('b-image-file', 'Chọn logo thương hiệu từ máy tính');
      hideModal('modalAddBrand');
      window.SkareAPI.showToast('Thêm thương hiệu thành công !!!', 'success');
      await loadBrands();
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Thêm thương hiệu thất bại !!!', 'danger');
    }
  }

  async function handleCreateProduct() {
    const name = document.getElementById('add-product-name')?.value.trim() || '';
    const brandId = document.getElementById('add-product-brand')?.value || '';
    const categoryId = document.getElementById('add-product-category')?.value || '';
    const price = document.getElementById('add-product-price')?.value;
    const originalPrice = document.getElementById('add-product-original-price')?.value;
    const stock = document.getElementById('add-product-stock')?.value || 0;
    const imageUrl = document.getElementById('add-product-image-url')?.value.trim() || '';
    const skinType = document.getElementById('add-product-skin-type')?.value || 'All';
    const acneLevel = document.getElementById('add-product-acne-level')?.value || 'Level_0';
    const description = document.getElementById('add-product-description')?.value.trim() || '';

    if (!name || price === '' || price === undefined) {
      window.SkareAPI.showToast('Vui lòng nhập tên sản phẩm và giá bán !!!', 'warning');
      return;
    }

    try {
      await window.SkareAPI.request('/products', {
        method: 'POST',
        body: JSON.stringify({
          name,
          brand_id: brandId ? Number(brandId) : null,
          category_id: categoryId ? Number(categoryId) : null,
          price: Number(price),
          original_price: originalPrice !== '' ? Number(originalPrice) : Number(price),
          stock: Number(stock),
          image_url: imageUrl || null,
          description: description || null,
          target_skin_type: skinType,
          target_acne_level: acneLevel,
        }),
      });

      document.getElementById('add-product-name').value = '';
      document.getElementById('add-product-brand').value = '';
      document.getElementById('add-product-category').value = '';
      document.getElementById('add-product-price').value = '';
      document.getElementById('add-product-original-price').value = '';
      document.getElementById('add-product-stock').value = '50';
      document.getElementById('add-product-image-url').value = '';
      document.getElementById('add-product-description').value = '';
      resetUploadBox('p-image-file', 'Chọn ảnh sản phẩm từ máy tính');
      hideModal('modalAddProduct');
      window.SkareAPI.showToast('Thêm sản phẩm thành công !!!', 'success');
      await loadProducts();
    } catch (error) {
      window.SkareAPI.showToast(error.message, 'danger');
    }
  }

  async function openProductDetail(productId) {
    try {
      const p = await window.SkareAPI.request(`/products/${productId}`);
      activeProductId = p.product_id;

      const imgEl = document.getElementById('detail-product-img');
      imgEl.src = window.SkareAPI.resolveImageUrl(p.image_url);
      imgEl.onerror = () => { imgEl.src = FALLBACK_IMG; };

      const priceNum = Number(p.price || 0);
      const origNum = Number(p.original_price || priceNum);

      document.getElementById('detail-product-status').textContent = Number(p.stock) > 0 ? 'Đang bán' : 'Hết hàng';
      document.getElementById('detail-product-status').className =
        Number(p.stock) > 0 ? 'sk-badge sk-badge-success mb-1' : 'sk-badge sk-badge-danger mb-1';
      document.getElementById('detail-product-name').textContent = p.name;
      document.getElementById('detail-product-meta').textContent = `Mã sản phẩm: #SP-${p.product_id}`;
      document.getElementById('detail-product-brand').textContent = p.brand_name || p.brand || 'Chưa phân loại';
      document.getElementById('detail-product-category').textContent = p.category_name || 'Chưa phân loại';
      document.getElementById('detail-product-price').innerHTML =
        origNum > priceNum
          ? `${window.SkareAPI.formatCurrency(priceNum)} <span class="text-secondary text-decoration-line-through fw-normal" style="font-size:12px;">${window.SkareAPI.formatCurrency(origNum)}</span>`
          : window.SkareAPI.formatCurrency(priceNum);
      document.getElementById('detail-product-stock').textContent = `${p.stock} tồn kho • ${p.sold_count || 0} đã bán`;
      document.getElementById('detail-product-skin').innerHTML = `<span class="skin-badge ${getSkinBadgeClass(p.target_skin_type)}">${escapeHtml(formatSkinLabel(p.target_skin_type, p.target_acne_level))}</span>`;
      document.getElementById('detail-product-description').textContent = p.description || 'Chưa có mô tả chi tiết cho sản phẩm này !!!';
      showModal('modalProductDetail');
    } catch (error) {
      window.SkareAPI.showToast(error.message, 'danger');
    }
  }

  async function openEditProduct(productId) {
    try {
      const p = await window.SkareAPI.request(`/products/${productId}`);
      activeProductId = p.product_id;

      document.getElementById('edit-product-name').value = p.name || '';
      document.getElementById('edit-product-brand').value = p.brand_id || '';
      document.getElementById('edit-product-category').value = p.category_id || '';
      document.getElementById('edit-product-price').value = Number(p.price || 0);
      document.getElementById('edit-product-original-price').value = Number(p.original_price || p.price || 0);
      document.getElementById('edit-product-stock').value = Number(p.stock || 0);
      document.getElementById('edit-product-image-url').value = p.image_url || '';
      document.getElementById('edit-product-skin-type').value = p.target_skin_type || 'All';
      document.getElementById('edit-product-acne-level').value = p.target_acne_level || 'Level_0';
      document.getElementById('edit-product-description').value = p.description || '';
      resetUploadBox('p-edit-image-file', 'Chọn ảnh mới từ máy');
      showModal('modalEditProduct');
    } catch (error) {
      window.SkareAPI.showToast(error.message, 'danger');
    }
  }

  async function handleUpdateProduct() {
    if (!activeProductId) return;
    const name = document.getElementById('edit-product-name')?.value.trim() || '';
    const brandId = document.getElementById('edit-product-brand')?.value || '';
    const categoryId = document.getElementById('edit-product-category')?.value || '';
    const price = document.getElementById('edit-product-price')?.value;
    const originalPrice = document.getElementById('edit-product-original-price')?.value;
    const stock = document.getElementById('edit-product-stock')?.value;
    const imageUrl = document.getElementById('edit-product-image-url')?.value.trim() || '';
    const skinType = document.getElementById('edit-product-skin-type')?.value || 'All';
    const acneLevel = document.getElementById('edit-product-acne-level')?.value || 'Level_0';
    const description = document.getElementById('edit-product-description')?.value.trim() || '';

    if (!name || price === '') {
      window.SkareAPI.showToast('Tên sản phẩm và giá bán không được để trống !!!', 'warning');
      return;
    }

    try {
      await window.SkareAPI.request(`/products/${activeProductId}`, {
        method: 'PUT',
        body: JSON.stringify({
          name,
          brand_id: brandId ? Number(brandId) : null,
          category_id: categoryId ? Number(categoryId) : null,
          price: Number(price),
          original_price: originalPrice !== '' ? Number(originalPrice) : Number(price),
          stock: Number(stock || 0),
          image_url: imageUrl || null,
          description: description || null,
          target_skin_type: skinType,
          target_acne_level: acneLevel,
        }),
      });
      hideModal('modalEditProduct');
      window.SkareAPI.showToast('Cập nhật sản phẩm thành công !!!', 'success');
      await loadProducts();
    } catch (error) {
      window.SkareAPI.showToast(error.message, 'danger');
    }
  }

  function openDeleteProduct(productId) {
    activeProductId = productId;
    const found = productsCache.find((p) => Number(p.product_id) === Number(productId));
    const titleEl = document.getElementById('delete-product-name');
    if (titleEl && found) {
      titleEl.textContent = `Bạn muốn xóa sản phẩm "${found.name}"?`;
    }
    showModal('modalDeleteProduct');
  }

  async function handleDeleteProduct() {
    if (!activeProductId) return;
    try {
      await window.SkareAPI.request(`/products/${activeProductId}`, {
        method: 'DELETE',
      });
      hideModal('modalDeleteProduct');
      window.SkareAPI.showToast('Xóa sản phẩm thành công !!!', 'success');
      activeProductId = null;
      await loadProducts();
    } catch (error) {
      window.SkareAPI.showToast(error.message, 'danger');
    }
  }

  function bindGlobalEventsOnce() {
    if (eventsBound) return;
    eventsBound = true;

    document.addEventListener('click', (e) => {
      if (!isProductsPage()) return;

      const delCatBtn = e.target.closest('.category-pill-remove[data-delete-category]');
      if (delCatBtn) {
        e.stopPropagation();
        const catId = delCatBtn.getAttribute('data-delete-category');
        const found = categoriesCache.find((c) => String(c.category_id) === String(catId));
        openDeleteCategory(catId, found?.name || `#${catId}`);
        return;
      }

      const pill = e.target.closest('#category-pills-list .category-pill[data-category-id]');
      if (pill) {
        selectedCategoryId = pill.getAttribute('data-category-id') || '';
        loadProducts();
        return;
      }

      const delBrandBtn = e.target.closest('.category-pill-remove[data-delete-brand]');
      if (delBrandBtn) {
        e.stopPropagation();
        const brandId = delBrandBtn.getAttribute('data-delete-brand');
        const found = brandsCache.find((b) => String(b.brand_id) === String(brandId));
        openDeleteBrand(brandId, found?.name || `#${brandId}`);
        return;
      }

      const brandPill = e.target.closest('#brand-pills-list .category-pill[data-brand-id]');
      if (brandPill) {
        selectedBrandId = brandPill.getAttribute('data-brand-id') || '';
        loadProducts();
        return;
      }

      const rowBtn = e.target.closest('#products-table-body button[data-action]');
      if (rowBtn) {
        const action = rowBtn.getAttribute('data-action');
        const id = rowBtn.getAttribute('data-id');
        if (action === 'view') openProductDetail(id);
        if (action === 'edit') openEditProduct(id);
        if (action === 'delete') openDeleteProduct(id);
        return;
      }

      if (e.target.closest('#btn-save-category')) {
        handleCreateCategory();
      } else if (e.target.closest('#btn-save-brand')) {
        handleCreateBrand();
      } else if (e.target.closest('#btn-save-product')) {
        handleCreateProduct();
      } else if (e.target.closest('#btn-update-product')) {
        handleUpdateProduct();
      } else if (e.target.closest('#btn-confirm-delete-product')) {
        handleDeleteProduct();
      } else if (e.target.closest('#btn-confirm-delete-category')) {
        handleDeleteCategory();
      } else if (e.target.closest('#btn-confirm-delete-brand')) {
        handleDeleteBrand();
      } else if (e.target.closest('#btn-detail-to-edit')) {
        hideModal('modalProductDetail');
        if (activeProductId) openEditProduct(activeProductId);
      }
    });

    document.addEventListener('input', (e) => {
      if (!isProductsPage()) return;
      if (e.target && e.target.id === 'product-search-input') {
        clearTimeout(searchDebounce);
        searchDebounce = setTimeout(() => {
          loadProducts();
        }, 300);
      }
    });

    document.addEventListener('change', async (e) => {
      if (!isProductsPage()) return;
      const targetId = e.target?.id;
      if (targetId === 'p-image-file' || targetId === 'p-edit-image-file' || targetId === 'b-image-file') {
        const file = e.target.files?.[0];
        if (!file) return;

        const urlInputMap = {
          'p-image-file': 'add-product-image-url',
          'p-edit-image-file': 'edit-product-image-url',
          'b-image-file': 'add-brand-logo-url',
        };
        const box = e.target.closest('.image-upload-wrapper');
        const preview = box?.querySelector('.image-upload-preview');
        const title = box?.querySelector('.image-upload-title');
        const urlInput = document.getElementById(urlInputMap[targetId]);

        if (preview) {
          const objUrl = URL.createObjectURL(file);
          preview.innerHTML = `<img src="${objUrl}" alt="Preview" style="width:100%;height:100%;object-fit:cover;border-radius:8px;">`;
        }
        if (title) {
          title.textContent = 'Đang tải ảnh lên...';
        }

        try {
          const formData = new FormData();
          formData.append('image', file);
          const res = await window.SkareAPI.request('/upload/product-image', {
            method: 'POST',
            body: formData,
          });
          if (urlInput && res?.image_url) {
            urlInput.value = res.image_url;
          }
          if (title) {
            title.textContent = file.name;
          }
          window.SkareAPI.showToast('Đã tải ảnh lên máy chủ !!!', 'success');
        } catch (error) {
          if (title) {
            title.textContent = 'Tải ảnh thất bại !!!';
          }
          window.SkareAPI.showToast(error.message || 'Không thể tải ảnh lên !!!', 'danger');
        }
      }
    });
  }

  async function initProductsPage() {
    bindGlobalEventsOnce();
    if (!isProductsPage()) return;
    try {
      await Promise.all([loadCategories(), loadBrands(), loadProducts()]);
    } catch (error) {
      window.SkareAPI.showToast(error.message || 'Không tải được dữ liệu sản phẩm !!!', 'danger');
    }
  }

  document.addEventListener('DOMContentLoaded', initProductsPage);
  document.addEventListener('skare:page-loaded', initProductsPage);
})(window, document);