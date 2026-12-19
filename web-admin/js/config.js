/**
 * CẤU HÌNH MÔI TRƯỜNG CHO SKARE ADMIN
 * Nguồn cấu hình cho cả Server Local (Dạng Live Server) và Hosting cPanel.
 */
(function (window) {
  const LOCAL_ORIGIN_URL = 'http://localhost:1911';
  const HOSTED_ORIGIN_URL = 'https://skareapp.noxgrade.com';

  const hostname = window.location.hostname;
  const IS_LOCAL =
    hostname === 'localhost' ||
    hostname === '127.0.0.1' ||
    hostname === '[::1]' ||
    hostname === '::1' ||
    hostname === '';

  const ORIGIN_URL = IS_LOCAL ? LOCAL_ORIGIN_URL : HOSTED_ORIGIN_URL;
  const BASE_URL = `${ORIGIN_URL}/api`;

  window.SkareConfig = {
    IS_LOCAL,
    DEV_MODE: IS_LOCAL,
    ASSET_VERSION: '2026.12.19.1',
    ORIGIN_URL,
    BASE_URL,
  };

  if (IS_LOCAL) {
    console.info(`[SkareConfig] Môi trường LOCAL -> API: ${BASE_URL}`);
  }
})(window);