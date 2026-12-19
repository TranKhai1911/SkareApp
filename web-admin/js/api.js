/**
 * SKARE ADMIN API CLIENT
 * Đọc địa chỉ API tự động từ window.SkareConfig (js/config.js)
 */
(function (window) {
  const config = window.SkareConfig;
  if (!config || !config.ORIGIN_URL || !config.BASE_URL) {
    console.warn('[SkareAPI] Chưa nạp js/config.js trước js/api.js — đang dùng window.location.origin.');
  }

  const ORIGIN_URL = config?.ORIGIN_URL || window.location.origin;
  const BASE_URL = config?.BASE_URL || `${ORIGIN_URL}/api`;
  const TOKEN_KEY = 'skare_admin_token';
  const USER_KEY = 'skare_admin_user';
  const FALLBACK_IMG =
    "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E%3Crect width='64' height='64' rx='10' fill='%23f0fdfa'/%3E%3Crect x='25' y='10' width='14' height='8' rx='2' fill='%230e7490'/%3E%3Crect x='20' y='20' width='24' height='32' rx='6' fill='%2306b6d4' opacity='0.22' stroke='%230e7490' stroke-width='2.5'/%3E%3C/svg%3E";

  function getToken() {
    return localStorage.getItem(TOKEN_KEY) || '';
  }

  function setToken(token) {
    if (token) {
      localStorage.setItem(TOKEN_KEY, token);
    } else {
      localStorage.removeItem(TOKEN_KEY);
    }
  }

  function getUser() {
    try {
      const raw = localStorage.getItem(USER_KEY);
      return raw ? JSON.parse(raw) : null;
    } catch {
      return null;
    }
  }

  function setUser(user) {
    if (user) {
      localStorage.setItem(USER_KEY, JSON.stringify(user));
    } else {
      localStorage.removeItem(USER_KEY);
    }
  }

  function clearAuth() {
    localStorage.removeItem(TOKEN_KEY);
    localStorage.removeItem(USER_KEY);
  }

  function getLoginUrl() {
    const inPages = window.location.pathname.includes('/pages/');
    const url = new URL(inPages ? '../login.html' : 'login.html', window.location.href);
    if (document.documentElement.getAttribute('data-theme') === 'dark') {
      url.searchParams.set('theme', 'dark');
    }
    return url.href;
  }

  async function request(endpoint, options = {}) {
    const token = getToken();
    const isFormData = options.body instanceof FormData;
    const headers = new Headers(options.headers || {});

    if (!isFormData && !headers.has('Content-Type')) {
      headers.set('Content-Type', 'application/json');
    }
    if (token && !headers.has('Authorization')) {
      headers.set('Authorization', `Bearer ${token}`);
    }

    const response = await fetch(`${BASE_URL}${endpoint}`, {
      ...options,
      headers,
    });

    let data = null;
    const contentType = response.headers.get('content-type') || '';
    if (contentType.includes('application/json')) {
      data = await response.json();
    } else {
      const text = await response.text();
      data = text ? { message: text } : null;
    }

    if (!response.ok) {
      const isLoginRequest = endpoint.includes('/auth/login');
      if ((response.status === 401 || response.status === 403) && !isLoginRequest) {
        clearAuth();
        if (!window.location.pathname.endsWith('/login.html') && !window.location.pathname.endsWith('login.html')) {
          window.location.href = getLoginUrl();
        }
      }
      const err = new Error(data?.message || `Lỗi kết nối (${response.status})`);
      err.status = response.status;
      err.data = data;
      throw err;
    }

    return data;
  }

  function formatCurrency(amount) {
    const num = Number(amount || 0);
    return `${num.toLocaleString('vi-VN')} đ`;
  }

  function resolveImageUrl(imageUrl) {
    const raw = String(imageUrl || '').trim();
    if (!raw || raw.startsWith('assets/') || raw.startsWith('/assets/')) {
      return FALLBACK_IMG;
    }
    if (
      raw.startsWith('http://') ||
      raw.startsWith('https://') ||
      raw.startsWith('data:') ||
      raw.startsWith('blob:')
    ) {
      return raw;
    }
    if (raw.startsWith('/')) {
      return `${ORIGIN_URL}${raw}`;
    }
    return `${ORIGIN_URL}/${raw}`;
  }

  function showToast(message, type = 'success') {
    let container = document.getElementById('skare-toast-container');
    if (!container) {
      container = document.createElement('div');
      container.id = 'skare-toast-container';
      container.style.cssText = 'position:fixed;top:20px;right:20px;z-index:1090;display:flex;flex-direction:column;gap:8px;max-width:360px;';
      document.body.appendChild(container);
    }

    const bgMap = {
      success: 'alert-success',
      danger: 'alert-danger',
      warning: 'alert-warning',
      info: 'alert-info',
    };
    const alertEl = document.createElement('div');
    alertEl.className = `alert ${bgMap[type] || 'alert-info'} shadow-sm mb-0 py-2 px-3`;
    alertEl.style.fontSize = '13px';
    alertEl.textContent = message;
    container.appendChild(alertEl);

    setTimeout(() => {
      alertEl.remove();
    }, 3200);
  }

  window.SkareAPI = {
    ORIGIN_URL,
    BASE_URL,
    FALLBACK_IMG,
    getToken,
    setToken,
    getUser,
    setUser,
    clearAuth,
    getLoginUrl,
    request,
    formatCurrency,
    resolveImageUrl,
    showToast,
  };
})(window);