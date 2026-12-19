const express = require('express');
const cors = require('cors');
const env = require('./config/env');
const pool = require('./config/db');
const errorHandler = require('./middlewares/error.middleware');

const authRoutes = require('./modules/auth/auth.route');
const addressRoutes = require('./modules/address/address.route');
const productRoutes = require('./modules/product/product.route');
const orderRoutes = require('./modules/order/order.route');
const aiRoutes = require('./modules/ai/ai.route');
const checkinRoutes = require('./modules/checkin/checkin.route');
const uploadRoutes = require('./modules/upload/upload.route');
const userRoutes = require('./modules/user/user.route');
const voucherRoutes = require('./modules/voucher/voucher.route');
const cartRoutes = require('./modules/cart/cart.route');
const statsRoutes = require('./modules/stats/stats.route');
const reviewRoutes = require('./modules/review/review.route');

const app = express();

// Middlewares
app.use(cors());
app.use(express.json());
app.use('/uploads', express.static(env.UPLOADS_DIR));

// Kiểm tra trạng thái server & database
app.get('/', async (req, res) => {
  try {
    const dbCheck = await pool.query('SELECT NOW()');
    res.json({
      status: 'OK',
      message: 'SkareApp Backend API đang hoạt động tốt !!!',
      db_time: dbCheck.rows[0].now,
    });
  } catch (error) {
    res.status(500).json({
      status: 'ERROR',
      message: 'Không kết nối được đến Database, vui lòng kiểm tra lại hệ thống !!!',
    });
  }
});

app.use('/api/auth', authRoutes);
app.use('/api/addresses', addressRoutes);
app.use('/api/products', productRoutes);
app.use('/api/orders', orderRoutes);
app.use('/api/ai', aiRoutes);
app.use('/api/checkin', checkinRoutes);
app.use('/api/upload', uploadRoutes);
app.use('/api/users', userRoutes);
app.use('/api/vouchers', voucherRoutes);
app.use('/api/cart', cartRoutes);
app.use('/api/stats', statsRoutes);
app.use('/api/reviews', reviewRoutes);

// Global error handler
app.use(errorHandler);

module.exports = app;