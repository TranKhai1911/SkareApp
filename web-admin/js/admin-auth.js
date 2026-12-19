/**
 * SKARE ADMIN AUTHENTICATION CONTROLLER
 * Xử lý đăng nhập, kiểm tra quyền ADMIN, bảo vệ trang và đăng xuất.
 */
(function (window, document) {
  function isLoginPage() {
    const path = window.location.pathname.toLowerCase();
    return path.endsWith('/login.html') || path.endsWith('login.html');
  }

  function showLoginError(message) {
    const errBox = document.getElementById('login-error');
    if (!errBox) {
      alert(message);
      return;
    }
    errBox.textContent = message;
    errBox.classList.remove('d-none');
  }

  function hideLoginError() {
    const errBox = document.getElementById('login-error');
    if (errBox) {
      errBox.textContent = '';
      errBox.classList.add('d-none');
    }
  }

  function redirectAfterLogin() {
    const targetUrl = new URL('index.html', window.location.href);
    if (document.documentElement.getAttribute('data-theme') === 'dark') {
      targetUrl.searchParams.set('theme', 'dark');
    }
    document.body.classList.add('is-leaving');
    setTimeout(() => {
      window.location.href = targetUrl.href;
    }, 170);
  }

  function initLoginPage() {
    const token = window.SkareAPI.getToken();
    const user = window.SkareAPI.getUser();
    if (token && user && user.role?.toUpperCase() === 'ADMIN') {
      redirectAfterLogin();
      return;
    }

    const form = document.getElementById('login-form') || document.querySelector('.login-card form');
    if (!form || form.dataset.authBound === '1') return;
    form.dataset.authBound = '1';

    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      hideLoginError();

      const email = document.getElementById('login-username')?.value.trim() || '';
      const password = document.getElementById('login-password')?.value || '';
      const submitBtn = document.getElementById('btn-login-submit') || form.querySelector('button[type="submit"]');

      if (!email || !password) {
        showLoginError('Vui lòng nhập đầy đủ email và mật khẩu.');
        return;
      }

      const originalHtml = submitBtn ? submitBtn.innerHTML : '';
      if (submitBtn) {
        submitBtn.disabled = true;
        submitBtn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Đang xác thực...';
      }

      try {
        const data = await window.SkareAPI.request('/auth/login', {
          method: 'POST',
          body: JSON.stringify({ email, password }),
        });

        if (!data?.token || !data?.user) {
          throw new Error('Phản hồi đăng nhập không hợp lệ.');
        }

        if (data.user.role?.toUpperCase() !== 'ADMIN') {
          window.SkareAPI.clearAuth();
          showLoginError('Tài khoản này không có quyền ADMIN để truy cập trang quản trị.');
          return;
        }

        window.SkareAPI.setToken(data.token);
        window.SkareAPI.setUser(data.user);
        redirectAfterLogin();
      } catch (error) {
        showLoginError(error.message || 'Đăng nhập thất bại. Vui lòng kiểm tra lại thông tin.');
      } finally {
        if (submitBtn) {
          submitBtn.disabled = false;
          submitBtn.innerHTML = originalHtml;
        }
      }
    });
  }

  function updateHeaderUserInfo(user) {
    const label = document.querySelector('.admin-profile-label');
    if (label && user) {
      label.textContent = `Admin: ${user.full_name || user.email}`;
    }
  }

  function bindLogoutActions() {
    document.addEventListener('click', (e) => {
      const logoutLink = e.target.closest('#modalLogout a[data-route="login.html"]');
      if (logoutLink) {
        window.SkareAPI.clearAuth();
      }
    });
  }

  async function guardAdminSession() {
    const token = window.SkareAPI.getToken();
    const user = window.SkareAPI.getUser();

    if (!token || !user || user.role?.toUpperCase() !== 'ADMIN') {
      window.SkareAPI.clearAuth();
      window.location.href = window.SkareAPI.getLoginUrl();
      return;
    }

    updateHeaderUserInfo(user);

    try {
      const me = await window.SkareAPI.request('/auth/me');
      const currentUser = me?.user || me;
      if (!currentUser || currentUser.role?.toUpperCase() !== 'ADMIN') {
        throw new Error('Không đủ quyền ADMIN');
      }
      window.SkareAPI.setUser(currentUser);
      updateHeaderUserInfo(currentUser);
    } catch {
      // Nếu lỗi xác thực 401/403, api.js đã tự động chuyển về login.html
    }
  }

  document.addEventListener('DOMContentLoaded', () => {
    if (isLoginPage()) {
      initLoginPage();
    } else {
      bindLogoutActions();
      guardAdminSession();
    }
  });

  document.addEventListener('skare:layout-ready', () => {
    if (!isLoginPage()) {
      updateHeaderUserInfo(window.SkareAPI.getUser());
    }
  });
})(window, document);
