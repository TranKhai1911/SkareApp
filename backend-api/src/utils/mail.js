const nodemailer = require('nodemailer');
const env = require('../config/env');

function createMailTransporter() {
  if (!env.SMTP_USER || !env.SMTP_PASS) {
    return null;
  }
  return nodemailer.createTransport({
    service: 'gmail',
    auth: {
      user: env.SMTP_USER,
      pass: env.SMTP_PASS,
    },
  });
}

/**
 * Gửi email mã OTP khôi phục mật khẩu (hoặc log ra terminal nếu chưa cấu hình SMTP).
 */
async function sendOtpEmail({ to, fullName, otp }) {
  const transporter = createMailTransporter();
  if (!transporter) {
    console.log('=========================================');
    console.log(`[DEV OTP] Email: ${to} | Mã OTP: ${otp}`);
    console.log('=========================================');
    return false;
  }

  await transporter.sendMail({
    from: `"SkareApp - Hệ Thống Bán Mỹ Phẩm Tích Hợp AI Phân Tích Da Mặt" <${env.SMTP_USER}>`,
    to,
    subject: 'Mã OTP Khôi Phục Mật Khẩu SkareApp',
    html: `
      <div style="font-family: Arial, sans-serif; max-width: 480px; margin: auto; padding: 20px; border: 1px solid #e2e8f0; border-radius: 10px;">
        <h2 style="color: #0F766E; margin-bottom: 8px;">Khôi phục mật khẩu SkareApp</h2>
        <p>Xin chào <strong>${fullName}</strong>,</p>
        <p>Mã xác nhận (OTP) để đặt lại mật khẩu của bạn là:</p>
        <div style="font-size: 28px; font-weight: bold; letter-spacing: 6px; color: #0F766E; background: #F0FDFA; padding: 14px; text-align: center; border-radius: 8px; margin: 16px 0;">
          ${otp}
        </div>
        <p style="font-size: 13px; color: #64748B;">Mã có hiệu lực trong vòng <strong>5 phút</strong>. Vui lòng không chia sẻ mã này cho bất kỳ ai.</p>
      </div>
    `,
  });

  return true;
}

module.exports = {
  createMailTransporter,
  sendOtpEmail,
};
