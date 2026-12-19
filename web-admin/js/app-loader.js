(function () {
  const host = window.location.hostname;
  const isLocal =
    host === 'localhost' ||
    host === '127.0.0.1' ||
    host === '[::1]' ||
    host === '::1' ||
    host === '';

  // Local tự động chống cache mỗi lần F5; hosting dùng ASSET_VERSION cố định để tải nhanh
  // const DEV_MODE = isLocal;
  const DEV_MODE = false;
  const ASSET_VERSION = '2026.12.19.5';

  const v = DEV_MODE ? Date.now() : ASSET_VERSION;
  const basePath = window.location.pathname.includes('/pages/') ? '..' : '.';

  // Danh sách CSS dùng chung cho toàn bộ hệ thống
  const styles = [
    'https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css',
    'https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.4.0/css/all.min.css',
    `${basePath}/css/base.css?v=${v}`,
    `${basePath}/css/layout.css?v=${v}`,
    `${basePath}/css/components.css?v=${v}`,
  ];

  styles.forEach((href) => {
    const link = document.createElement('link');
    link.rel = 'stylesheet';
    link.href = href;
    document.head.appendChild(link);
  });

  // Danh sách JS dùng chung (tải tuần tự đúng thứ tự phụ thuộc)
  const scripts = [
    'https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js',
    `${basePath}/js/config.js?v=${v}`,
    `${basePath}/js/api.js?v=${v}`,
    `${basePath}/js/admin-auth.js?v=${v}`,
    `${basePath}/js/admin-dashboard.js?v=${v}`,
    `${basePath}/js/admin-products.js?v=${v}`,
    `${basePath}/js/admin-pos.js?v=${v}`,
    `${basePath}/js/admin-orders.js?v=${v}`,
    `${basePath}/js/admin-vouchers.js?v=${v}`,
    `${basePath}/js/admin-statistics.js?v=${v}`,
    `${basePath}/js/admin-ai-history.js?v=${v}`,
    `${basePath}/js/admin-customers.js?v=${v}`,
    `${basePath}/js/layout.js?v=${v}`,
    `${basePath}/js/ui.js?v=${v}`,
  ];

  let loadedCount = 0;
  scripts.forEach((src) => {
    const script = document.createElement('script');
    script.src = src;
    script.async = false; // Đảm bảo chạy đúng thứ tự từ trên xuống dưới

    const onFinish = () => {
      loadedCount++;
      // Nếu DOM đã tải xong trước khi script cuối chạy xong thì kích hoạt lại DOMContentLoaded
      if (loadedCount === scripts.length && document.readyState !== 'loading') {
        document.dispatchEvent(new Event('DOMContentLoaded'));
      }
    };

    script.onload = onFinish;
    script.onerror = onFinish;
    document.head.appendChild(script);
  });
})();