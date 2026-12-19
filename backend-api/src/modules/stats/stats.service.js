const AppError = require('../../utils/appError');
const statsModel = require('./stats.model');

const ALLOWED_PERIOD_DAYS = [7, 30];

function parseDaysParam(rawDays) {
  if (rawDays === undefined || rawDays === null || String(rawDays).trim() === '') {
    return 7;
  }
  const parsed = Number.parseInt(String(rawDays).trim(), 10);
  if (!ALLOWED_PERIOD_DAYS.includes(parsed)) {
    throw new AppError('Tham số days chỉ chấp nhận 7 hoặc 30 !!!', 400);
  }
  return parsed;
}

async function getDashboard() {
  const [summary, recentOrders] = await Promise.all([
    statsModel.getDashboardSummary(),
    statsModel.findRecentOrders(5),
  ]);

  const pendingOnlyCount = Number(summary.pending_only_count || 0);
  const processingCount = Number(summary.processing_count || 0);

  return {
    kpi: {
      current_month_key: summary.current_month_key,
      month_number: Number(summary.month_number || 0),
      year_number: Number(summary.year_number || 0),
      month_label: `Tháng ${summary.month_number}/${summary.year_number}`,
      month_revenue: Number(summary.month_revenue || 0),
      month_paid_orders: Number(summary.month_paid_orders || 0),
      pending_order_count: pendingOnlyCount + processingCount,
      pending_only_count: pendingOnlyCount,
      processing_count: processingCount,
      ai_scan_count: Number(summary.ai_scan_count || 0),
      customer_count: Number(summary.customer_count || 0),
      total_user_count: Number(summary.total_user_count || 0),
    },
    recent_orders: recentOrders.map((order) => ({
      ...order,
      total_amount: Number(order.total_amount || 0),
      discount_amount: Number(order.discount_amount || 0),
    })),
    revenue_rule: 'PAID_AND_NOT_CANCELLED',
    timezone: 'Asia/Ho_Chi_Minh',
  };
}

async function getRevenueStats(rawDays) {
  const days = parseDaysParam(rawDays);

  const [seriesRows, previousRow, topProductRows] = await Promise.all([
    statsModel.getRevenueSeries(days),
    statsModel.getPreviousPeriodSummary(days),
    statsModel.getTopProducts(days, 5),
  ]);

  const series = seriesRows.map((row) => ({
    date: row.date,
    revenue: Number(row.revenue || 0),
    order_count: Number(row.order_count || 0),
  }));

  const totalRevenue = series.reduce((sum, item) => sum + item.revenue, 0);
  const totalOrders = series.reduce((sum, item) => sum + item.order_count, 0);
  const avgOrderValue = totalOrders > 0 ? Math.round(totalRevenue / totalOrders) : 0;

  const previousRevenue = Number(previousRow?.revenue || 0);
  const previousOrders = Number(previousRow?.order_count || 0);

  let growthPercent = null;
  if (previousRevenue > 0) {
    growthPercent = Number(
      (((totalRevenue - previousRevenue) / previousRevenue) * 100).toFixed(1)
    );
  } else if (totalRevenue === 0) {
    growthPercent = 0;
  }

  return {
    days,
    timezone: 'Asia/Ho_Chi_Minh',
    revenue_rule: 'PAID_AND_NOT_CANCELLED',
    summary: {
      total_revenue: totalRevenue,
      total_orders: totalOrders,
      avg_order_value: avgOrderValue,
      previous_revenue: previousRevenue,
      previous_orders: previousOrders,
      growth_percent: growthPercent,
    },
    series,
    top_products: topProductRows.map((row) => ({
      product_id: row.product_id,
      product_name: row.product_name,
      image_url: row.image_url,
      brand_name: row.brand_name,
      sold_quantity: Number(row.sold_quantity || 0),
      gross_revenue: Number(row.gross_revenue || 0),
    })),
  };
}

module.exports = {
  getDashboard,
  getRevenueStats,
};