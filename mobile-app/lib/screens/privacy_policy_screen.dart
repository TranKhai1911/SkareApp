import 'package:flutter/material.dart';
import '../constants/colors.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryTeal,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Chính Sách Bảo Mật Y Khoa',
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primarySubtle,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primaryTeal.withValues(alpha: 0.25)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.verified_user_rounded, color: AppColors.primaryTeal, size: 32),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cam Kết Bảo Mật Dữ Liệu Da Liễu Skare',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Cập nhật lần cuối: 02/12/2026 • Tuân thủ tiêu chuẩn bảo vệ dữ liệu y khoa cá nhân.',
                          style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _buildSectionCard(
              index: '1',
              title: 'Thu thập & Sử dụng hình ảnh Soi Da AI',
              content:
                  'Hình ảnh khuôn mặt bạn chụp hoặc tải lên trong tính năng Soi Da AI chỉ được sử dụng cho mục đích phân tích tình trạng da (loại da, cấp độ mụn, vùng nhạy cảm) bằng mô hình YOLOv8 và gợi ý phác đồ chăm sóc da phù hợp.',
            ),
            _buildSectionCard(
              index: '2',
              title: 'Mã hóa & Bảo vệ dữ liệu sinh trắc học',
              content:
                  'Mọi kết quả chẩn đoán và hình ảnh lưu trữ trong nhật ký da liễu được mã hóa bảo mật. Skare cam kết không bán, trao đổi hoặc chia sẻ hình ảnh khuôn mặt của bạn cho bất kỳ bên thứ ba nào cho mục đích quảng cáo.',
            ),
            _buildSectionCard(
              index: '3',
              title: 'Thông tin cá nhân & Địa chỉ giao hàng',
              content:
                  'Họ tên, số điện thoại, email và địa chỉ giao hàng chỉ được dùng để xác nhận đơn đặt hàng dược mỹ phẩm, giao hàng nhanh 2H và hỗ trợ tư vấn bởi dược sĩ Skare khi bạn yêu cầu.',
            ),
            _buildSectionCard(
              index: '4',
              title: 'Quyền kiểm soát của khách hàng',
              content:
                  'Bạn có toàn quyền xem, chỉnh sửa thông tin cá nhân, thay đổi ảnh đại diện, cập nhật địa chỉ giao hàng hoặc yêu cầu xóa lịch sử soi da và dữ liệu tài khoản bất kỳ lúc nào.',
            ),
            _buildSectionCard(
              index: '5',
              title: 'Liên hệ bộ phận Bảo Mật Y Khoa',
              content:
                  'Mọi thắc mắc liên quan đến quyền riêng tư hoặc bảo mật dữ liệu, vui lòng liên hệ Hotline 1800 6324 hoặc email: baomat@skare.vn.',
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryTeal,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text(
                  'Tôi đã đọc và hiểu chính sách',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String index,
    required String title,
    required String content,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.primaryTeal,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  index,
                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.textDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.5),
          ),
        ],
      ),
    );
  }
}
