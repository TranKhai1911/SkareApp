/**
 * SKARE UI LAYOUT & SMOOTH TRANSITION CONTROLLER (Pure UI/UX Only)
 * Giữ nguyên Header/Sidebar/Footer khi chuyển trang để không bị giật khung hình.
 */
let isNavigating = false;
const pageHtmlCache = new Map();

document.addEventListener('DOMContentLoaded', () => {
  initSharedLayout();
});

function getBasePathFromUrl(pathname) {
  return pathname.includes('/pages/') ? '..' : '.';
}

async function initSharedLayout() {
  const basePath = getBasePathFromUrl(window.location.pathname);
  const currentPage = document.body.dataset.page || 'index';

  await Promise.all([
    loadLayoutPart('layout-header', `${basePath}/layout/header.html`),
    loadLayoutPart('layout-sidebar', `${basePath}/layout/sidebar.html`),
    loadLayoutPart('layout-footer', `${basePath}/layout/footer.html`)
  ]);
  
    async function updateSidebarOrderCount() {
      const badge = document.getElementById('sidebar-order-count');
      if (!badge || !window.SkareAPI || !window.SkareAPI.getToken()) return;
    
      try {
        const data = await window.SkareAPI.request('/orders');
        badge.textContent = Array.isArray(data) ? data.length : 0;
      } catch (err) {
        // Giữ nguyên số hiện tại nếu mất kết nối tạm thời
      }
    }
    
    window.updateSidebarOrderCount = updateSidebarOrderCount;
    
    resolveLayoutRoutes(document, basePath);
    highlightActiveSidebar(currentPage);
    updateSidebarOrderCount();
    bindSidebarDrawer();
    bindSmoothNavigation();

    document.dispatchEvent(new CustomEvent('skare:layout-ready'));
    document.dispatchEvent(new CustomEvent('skare:page-loaded'));
}

async function loadLayoutPart(targetId, url) {
  const container = document.getElementById(targetId);
  if (!container) return;

  try {
    const response = await fetch(url);
    if (!response.ok) return;
    container.innerHTML = await response.text();
  } catch (err) {
    // Bỏ qua nếu mở trực tiếp không qua máy chủ HTTP
  }
}

function resolveLayoutRoutes(scope, basePath) {
  scope.querySelectorAll('[data-route]').forEach((el) => {
    const route = el.getAttribute('data-route');
    if (route) {
      el.setAttribute('href', `${basePath}/${route}`);
    }
  });
}

function highlightActiveSidebar(currentPage) {
  document.querySelectorAll('.sidebar-link[data-page]').forEach((link) => {
    link.classList.toggle('active', link.getAttribute('data-page') === currentPage);
  });
}

function closeSidebarDrawer() {
  const sidebar = document.getElementById('app-sidebar');
  const backdrop = document.getElementById('sidebar-backdrop');
  if (sidebar) sidebar.classList.remove('is-open');
  if (backdrop) backdrop.classList.remove('is-open');
}

function bindSidebarDrawer() {
  const toggleBtn = document.getElementById('btn-sidebar-toggle');
  const sidebar = document.getElementById('app-sidebar');
  const backdrop = document.getElementById('sidebar-backdrop');

  if (!toggleBtn || !sidebar || !backdrop) return;

  toggleBtn.addEventListener('click', () => {
    sidebar.classList.toggle('is-open');
    backdrop.classList.toggle('is-open');
  });

  backdrop.addEventListener('click', closeSidebarDrawer);
}

function buildUrlWithTheme(targetHref) {
  const targetUrl = new URL(targetHref, window.location.href);
  if (document.documentElement.getAttribute('data-theme') === 'dark') {
    targetUrl.searchParams.set('theme', 'dark');
  } else {
    targetUrl.searchParams.delete('theme');
  }
  return targetUrl.href;
}

function bindSmoothNavigation() {
  document.addEventListener('click', (e) => {
    const link = e.target.closest('a[href]');
    if (!link) return;
    if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || e.button !== 0) return;

    const rawHref = link.getAttribute('href') || '';
    if (!rawHref || rawHref.startsWith('#') || rawHref.startsWith('javascript:')) return;

    // Hiệu ứng mờ dần khi rời sang trang đăng nhập
    if (link.classList.contains('js-smooth-leave')) {
      e.preventDefault();
      const targetUrl = buildUrlWithTheme(link.href);
      const openModalEl = document.querySelector('.modal.show');
      if (openModalEl && window.bootstrap) {
        const modalInstance = window.bootstrap.Modal.getInstance(openModalEl);
        if (modalInstance) modalInstance.hide();
      }
      document.body.classList.add('is-leaving');
      setTimeout(() => {
        window.location.href = targetUrl;
      }, 170);
      return;
    }

    let url;
    try {
      url = new URL(link.href, window.location.href);
    } catch {
      return;
    }

    if (url.origin !== window.location.origin) return;
    const isAdminRoute =
      url.pathname.endsWith('/index.html') ||
      url.pathname === '/' ||
      url.pathname.includes('/pages/');

    if (!isAdminRoute) return;

    e.preventDefault();
    if (url.pathname === window.location.pathname) {
      closeSidebarDrawer();
      window.scrollTo({ top: 0, behavior: 'smooth' });
      return;
    }

    const pageName = link.getAttribute('data-page');
    navigateSmoothly(url.href, true, pageName);
  });

  window.addEventListener('popstate', () => {
    navigateSmoothly(window.location.href, false);
  });
}

async function fetchPageHtml(url) {
  const cleanUrl = url.split('?')[0];
  if (pageHtmlCache.has(cleanUrl)) {
    return pageHtmlCache.get(cleanUrl);
  }
  const response = await fetch(cleanUrl);
  if (!response.ok) {
    throw new Error('Failed to load page');
  }
  const html = await response.text();
  pageHtmlCache.set(cleanUrl, html);
  return html;
}

async function navigateSmoothly(targetUrl, pushState, hintedPageName) {
  if (isNavigating) return;
  const currentMain = document.querySelector('main.admin-container');
  if (!currentMain) {
    window.location.href = targetUrl;
    return;
  }

  isNavigating = true;
  closeSidebarDrawer();

  if (hintedPageName) {
    highlightActiveSidebar(hintedPageName);
  }

  currentMain.classList.remove('is-transitioning-in');
  currentMain.classList.add('is-transitioning-out');

  try {
    const [htmlText] = await Promise.all([
      fetchPageHtml(targetUrl),
      new Promise((resolve) => setTimeout(resolve, 140))
    ]);

    const doc = new DOMParser().parseFromString(htmlText, 'text/html');
    const nextMain = doc.querySelector('main.admin-container');
    if (!nextMain) {
      window.location.href = targetUrl;
      return;
    }

    if (pushState) {
      window.history.pushState({}, '', buildUrlWithTheme(targetUrl));
    }

    const parsedUrl = new URL(targetUrl, window.location.href);
    const nextBasePath = getBasePathFromUrl(parsedUrl.pathname);
    const nextPage = doc.body.dataset.page || hintedPageName || 'index';

    document.title = doc.title;
    document.body.dataset.page = nextPage;

    currentMain.innerHTML = nextMain.innerHTML;

    const nextModals = doc.getElementById('page-modals');
    let currentModals = document.getElementById('page-modals');
    if (!currentModals) {
      currentModals = document.createElement('div');
      currentModals.id = 'page-modals';
      document.body.appendChild(currentModals);
    }
    currentModals.innerHTML = nextModals ? nextModals.innerHTML : '';

    resolveLayoutRoutes(document, nextBasePath);
    highlightActiveSidebar(nextPage);

    window.scrollTo({ top: 0, behavior: 'instant' });

    currentMain.classList.remove('is-transitioning-out');
    void currentMain.offsetWidth;
    currentMain.classList.add('is-transitioning-in');

    document.dispatchEvent(new CustomEvent('skare:page-loaded'));
  } catch (err) {
    window.location.href = targetUrl;
  } finally {
    isNavigating = false;
  }
}
