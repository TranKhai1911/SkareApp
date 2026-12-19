/**
 * SKARE UI INTERACTIONS (Pure UI/UX Only)
 * Xử lý nút đổi giao diện Sáng/Tối, hiệu ứng 3D tương tác và hiệu ứng UI thuần.
 */
document.addEventListener('DOMContentLoaded', () => {
  applyInitialThemeFromUrl();
  initThemeToggle();
  initPasswordEyeToggle();
  initSmoothLoginTransition();
  init3DTiltCards();
});

document.addEventListener('skare:layout-ready', () => {
  initThemeToggle();
  syncThemeButtonUI();
});

document.addEventListener('skare:page-loaded', () => {
  init3DTiltCards();
});

function applyInitialThemeFromUrl() {
  const params = new URLSearchParams(window.location.search);
  if (params.get('theme') === 'dark') {
    document.documentElement.setAttribute('data-theme', 'dark');
  }
  syncThemeButtonUI();
}

function syncThemeButtonUI() {
  const isDark = document.documentElement.getAttribute('data-theme') === 'dark';
  const icon = document.getElementById('theme-toggle-icon');
  const text = document.getElementById('theme-toggle-text');
  if (icon) {
    icon.className = isDark ? 'fa-solid fa-sun' : 'fa-solid fa-moon';
  }
  if (text) {
    text.textContent = isDark ? 'Chế độ Sáng' : 'Chế độ Tối';
  }
}

function initThemeToggle() {
  const toggleBtn = document.getElementById('btn-theme-toggle');
  if (!toggleBtn || toggleBtn.dataset.bound === '1') return;
  toggleBtn.dataset.bound = '1';

  toggleBtn.addEventListener('click', () => {
    const isDark = document.documentElement.getAttribute('data-theme') === 'dark';
    if (isDark) {
      document.documentElement.removeAttribute('data-theme');
    } else {
      document.documentElement.setAttribute('data-theme', 'dark');
    }
    syncThemeButtonUI();
  });

  syncThemeButtonUI();
}

function initPasswordEyeToggle() {
  const toggleBtn = document.getElementById('btn-toggle-pw');
  const passwordInput = document.getElementById('login-password');
  const eyeIcon = document.getElementById('pw-eye-icon');

  if (!toggleBtn || !passwordInput || !eyeIcon) return;

  toggleBtn.addEventListener('click', () => {
    const isPassword = passwordInput.type === 'password';
    passwordInput.type = isPassword ? 'text' : 'password';
    eyeIcon.className = isPassword ? 'fa-solid fa-eye-slash' : 'fa-solid fa-eye';
  });
}

function initSmoothLoginTransition() {
  if (window.SkareAPI) return;
  const loginForm = document.querySelector('.login-card form');
  if (!loginForm) return;

  loginForm.addEventListener('submit', (e) => {
    e.preventDefault();
    const rawAction = loginForm.getAttribute('action') || 'index.html';
    const targetUrl = new URL(rawAction, window.location.href);
    if (document.documentElement.getAttribute('data-theme') === 'dark') {
      targetUrl.searchParams.set('theme', 'dark');
    }
    document.body.classList.add('is-leaving');
    setTimeout(() => {
      window.location.href = targetUrl.href;
    }, 170);
  });
}

function init3DTiltCards() {
  const canHover = window.matchMedia('(hover: hover) and (pointer: fine)').matches;
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (!canHover || reducedMotion) return;

  document.querySelectorAll('.tilt-3d').forEach((card) => {
    if (card.dataset.tiltBound === '1') return;
    card.dataset.tiltBound = '1';

    const maxTilt = card.classList.contains('login-card') ? 8 : 12;

    card.addEventListener('mousemove', (e) => {
      const rect = card.getBoundingClientRect();
      const x = e.clientX - rect.left;
      const y = e.clientY - rect.top;
      const percentX = (x / rect.width) * 100;
      const percentY = (y / rect.height) * 100;

      const rotateY = ((x / rect.width) - 0.5) * (maxTilt * 2);
      const rotateX = ((0.5 - (y / rect.height))) * (maxTilt * 2);

      card.style.setProperty('--glare-x', `${percentX.toFixed(1)}%`);
      card.style.setProperty('--glare-y', `${percentY.toFixed(1)}%`);
      card.style.transform = `perspective(900px) rotateX(${rotateX.toFixed(2)}deg) rotateY(${rotateY.toFixed(2)}deg) translateY(-5px) scale(1.02)`;
    });

    card.addEventListener('mouseleave', () => {
      card.style.transform = card.classList.contains('metric-card')
        ? 'perspective(900px) rotateX(2deg) rotateY(0deg) translateY(0)'
        : 'perspective(900px) rotateX(0deg) rotateY(0deg) translateY(0)';
    });
  });
}
