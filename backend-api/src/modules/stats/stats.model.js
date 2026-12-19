const pool = require('../../config/db');

async function getDashboardSummary(db = pool) {
  const result = await db.query(`
    WITH params AS (
      SELECT (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date AS today_vn
    )
    SELECT
      TO_CHAR((SELECT today_vn FROM params), 'YYYY-MM') AS current_month_key,
      EXTRACT(MONTH FROM (SELECT today_vn FROM params))::int AS month_number,
      EXTRACT(YEAR FROM (SELECT today_vn FROM params))::int AS year_number,
      COALESCE((
        SELECT SUM(o.total_amount)
        FROM sales_management.orders o
        WHERE COALESCE(UPPER(o.status), '') <> 'CANCELLED'
          AND COALESCE(UPPER(o.payment_status), 'UNPAID') = 'PAID'
          AND TO_CHAR((o.created_at::timestamptz) AT TIME ZONE 'Asia/Ho_Chi_Minh', 'YYYY-MM')
              = TO_CHAR((SELECT today_vn FROM params), 'YYYY-MM')
      ), 0)::numeric AS month_revenue,
      COALESCE((
        SELECT COUNT(*)
        FROM sales_management.orders o
        WHERE COALESCE(UPPER(o.status), '') <> 'CANCELLED'
          AND COALESCE(UPPER(o.payment_status), 'UNPAID') = 'PAID'
          AND TO_CHAR((o.created_at::timestamptz) AT TIME ZONE 'Asia/Ho_Chi_Minh', 'YYYY-MM')
              = TO_CHAR((SELECT today_vn FROM params), 'YYYY-MM')
      ), 0)::int AS month_paid_orders,
      COALESCE((
        SELECT COUNT(*)
        FROM sales_management.orders o
        WHERE COALESCE(UPPER(o.status), '') = 'PENDING'
      ), 0)::int AS pending_only_count,
      COALESCE((
        SELECT COUNT(*)
        FROM sales_management.orders o
        WHERE COALESCE(UPPER(o.status), '') = 'PROCESSING'
      ), 0)::int AS processing_count,
      COALESCE((
        SELECT COUNT(*)
        FROM ai_analysis.skin_analysis_history
      ), 0)::int AS ai_scan_count,
      COALESCE((
        SELECT COUNT(*)
        FROM users_management.users
        WHERE COALESCE(UPPER(role), 'CUSTOMER') <> 'ADMIN'
      ), 0)::int AS customer_count,
      COALESCE((
        SELECT COUNT(*)
        FROM users_management.users
      ), 0)::int AS total_user_count
  `);

  return result.rows[0];
}

async function findRecentOrders(limit = 5, db = pool) {
  const safeLimit = Math.min(Math.max(Number.parseInt(limit, 10) || 5, 1), 20);
  const result = await db.query(
    `
    SELECT
      o.order_id,
      o.user_id,
      o.total_amount,
      o.voucher_code,
      COALESCE(o.discount_amount, 0) AS discount_amount,
      o.address,
      o.status,
      COALESCE(o.payment_method, 'COD') AS payment_method,
      COALESCE(o.payment_status, 'UNPAID') AS payment_status,
      o.created_at,
      u.full_name AS customer_name,
      u.phone AS customer_phone,
      COALESCE(
        json_agg(
          json_build_object(
            'order_item_id', oi.order_item_id,
            'product_id', oi.product_id,
            'product_name', COALESCE(p.name, 'Sản phẩm đã ngừng kinh doanh'),
            'quantity', oi.quantity,
            'unit_price', oi.unit_price
          )
        ) FILTER (WHERE oi.order_item_id IS NOT NULL),
        '[]'
      ) AS items
    FROM sales_management.orders o
    LEFT JOIN users_management.users u ON o.user_id = u.user_id
    LEFT JOIN sales_management.order_items oi ON o.order_id = oi.order_id
    LEFT JOIN product_catalog.products p ON oi.product_id = p.product_id
    GROUP BY o.order_id, u.full_name, u.phone
    ORDER BY o.created_at DESC, o.order_id DESC
    LIMIT $1
    `,
    [safeLimit]
  );

  return result.rows;
}

async function getRevenueSeries(days = 7, db = pool) {
  const result = await db.query(
    `
    WITH params AS (
      SELECT (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date AS today_vn
    ),
    days AS (
      SELECT generate_series(
        (SELECT today_vn - ($1::int - 1) FROM params),
        (SELECT today_vn FROM params),
        INTERVAL '1 day'
      )::date AS day
    ),
    daily_sales AS (
      SELECT
        ((o.created_at::timestamptz) AT TIME ZONE 'Asia/Ho_Chi_Minh')::date AS day,
        COALESCE(SUM(o.total_amount), 0)::numeric AS revenue,
        COUNT(*)::int AS order_count
      FROM sales_management.orders o
      WHERE COALESCE(UPPER(o.status), '') <> 'CANCELLED'
        AND COALESCE(UPPER(o.payment_status), 'UNPAID') = 'PAID'
        AND ((o.created_at::timestamptz) AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
            BETWEEN (SELECT today_vn - ($1::int - 1) FROM params)
                AND (SELECT today_vn FROM params)
      GROUP BY 1
    )
    SELECT
      TO_CHAR(d.day, 'YYYY-MM-DD') AS date,
      COALESCE(s.revenue, 0)::numeric AS revenue,
      COALESCE(s.order_count, 0)::int AS order_count
    FROM days d
    LEFT JOIN daily_sales s ON d.day = s.day
    ORDER BY d.day ASC
    `,
    [days]
  );

  return result.rows;
}

async function getPreviousPeriodSummary(days = 7, db = pool) {
  const result = await db.query(
    `
    WITH params AS (
      SELECT (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date AS today_vn
    )
    SELECT
      COALESCE(SUM(o.total_amount), 0)::numeric AS revenue,
      COUNT(*)::int AS order_count
    FROM sales_management.orders o
    WHERE COALESCE(UPPER(o.status), '') <> 'CANCELLED'
      AND COALESCE(UPPER(o.payment_status), 'UNPAID') = 'PAID'
      AND ((o.created_at::timestamptz) AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
          BETWEEN (SELECT today_vn - ($1::int * 2 - 1) FROM params)
              AND (SELECT today_vn - $1::int FROM params)
    `,
    [days]
  );

  return result.rows[0];
}

async function getTopProducts(days = 7, limit = 5, db = pool) {
  const result = await db.query(
    `
    WITH params AS (
      SELECT (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date AS today_vn
    )
    SELECT
      oi.product_id,
      COALESCE(p.name, 'Sản phẩm đã ngừng kinh doanh') AS product_name,
      COALESCE(p.image_url, '') AS image_url,
      COALESCE(b.name, '') AS brand_name,
      SUM(oi.quantity)::int AS sold_quantity,
      SUM(oi.quantity * oi.unit_price)::numeric AS gross_revenue
    FROM sales_management.order_items oi
    JOIN sales_management.orders o ON oi.order_id = o.order_id
    LEFT JOIN product_catalog.products p ON oi.product_id = p.product_id
    LEFT JOIN product_catalog.brands b ON p.brand_id = b.brand_id
    WHERE COALESCE(UPPER(o.status), '') <> 'CANCELLED'
      AND COALESCE(UPPER(o.payment_status), 'UNPAID') = 'PAID'
      AND ((o.created_at::timestamptz) AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
          BETWEEN (SELECT today_vn - ($1::int - 1) FROM params)
              AND (SELECT today_vn FROM params)
    GROUP BY oi.product_id, p.name, p.image_url, b.name
    ORDER BY sold_quantity DESC, gross_revenue DESC
    LIMIT $2
    `,
    [days, limit]
  );

  return result.rows;
}

module.exports = {
  getDashboardSummary,
  findRecentOrders,
  getRevenueSeries,
  getPreviousPeriodSummary,
  getTopProducts,
};