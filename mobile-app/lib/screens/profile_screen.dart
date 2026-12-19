import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../services/api_service.dart';
import '../services/app_state.dart';
import 'change_password_screen.dart';
import 'edit_profile_screen.dart';
import 'order_history_screen.dart';
import 'privacy_policy_screen.dart';
import 'shipping_address_screen.dart';
import 'skin_history_screen.dart';

class ProfileScreen extends StatelessWidget {
  final VoidCallback onLogout;
  final VoidCallback? onGoToCart;
  final VoidCallback? onContinueShopping;

  const ProfileScreen({
    super.key,
    required this.onLogout,
    this.onGoToCart,
    this.onContinueShopping,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryTeal,
        title: const Text(
          'Hồ Sơ Cá Nhân',
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined, color: Colors.white),
            tooltip: 'Chỉnh sửa thông tin',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EditProfileScreen()),
              );
            },
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          return RefreshIndicator(
            color: AppColors.primaryTeal,
            onRefresh: () async {
              await Future.wait([
                state.refreshUserProfile(),
                state.fetchAddressesFromApi(),
              ]);
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                children: [
                  // USER INFO CARD
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                    width: double.infinity,
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                            );
                          },
                          child: Stack(
                            children: [
                              Container(
                                width: 76,
                                height: 76,
                                decoration: const BoxDecoration(
                                  color: AppColors.primaryTeal,
                                  shape: BoxShape.circle,
                                ),
                                child: ClipOval(
                                  child: _buildAvatarContent(state),
                                ),
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: AppColors.accentGold,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 1.5),
                                  ),
                                  child: const Icon(Icons.camera_alt, size: 13, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          state.fullName,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textDark),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          state.phone.trim().isNotEmpty
                              ? '${state.email} | ${state.phone}'
                              : state.email,
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                        ),
                        const SizedBox(height: 10),
                        Material(
                          color: const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const SkinHistoryScreen(),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Tình trạng: ${state.skinProfile}',
                                    style: const TextStyle(
                                      color: Color(0xFF0369A1),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.history_rounded,
                                    size: 13,
                                    color: Color(0xFF0369A1),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // SETTINGS OPTIONS
                  Container(
                    color: Colors.white,
                    child: Column(
                      children: [
                        _buildOptionTile(
                          Icons.location_on_outlined,
                          'Địa chỉ giao hàng',
                          () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ShippingAddressScreen(isFromCheckoutOrProfile: true),
                              ),
                            );
                          },
                          subtitle: state.fullAddressText.isNotEmpty ? state.fullAddressText : null,
                        ),
                        const Divider(height: 1, indent: 50),
                        _buildOptionTile(
                          Icons.history_rounded,
                          'Lịch sử soi da AI',
                          () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SkinHistoryScreen(),
                              ),
                            );
                          },
                          subtitle: 'Xem lại kết quả phân tích da mặt & mức độ mụn.',
                        ),
                        const Divider(height: 1, indent: 50),
                        _buildOptionTile(
                          Icons.inventory_2_outlined,
                          'Đơn hàng của tôi',
                          () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => OrderHistoryScreen(
                                  onGoToCart: onGoToCart,
                                  onContinueShopping: onContinueShopping,
                                ),
                              ),
                            );
                          },
                        ),
                        const Divider(height: 1, indent: 50),
                        _buildOptionTile(
                          Icons.lock_outline,
                          'Đổi mật khẩu',
                          () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
                            );
                          },
                        ),
                        const Divider(height: 1, indent: 50),
                        _buildOptionTile(
                          Icons.shield_outlined,
                          'Chính sách bảo mật y khoa',
                          () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
                            );
                          },
                        ),
                        const Divider(height: 1, indent: 50),
                        _buildOptionTile(
                          Icons.logout,
                          'Đăng xuất',
                          () {
                            showDialog(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text(
                                  'Đăng Xuất Tài Khoản',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                content: const Text(
                                  'Xác nhận đăng xuất khỏi tài khoản?',
                                  style: TextStyle(fontSize: 13.5),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text(
                                      'Hủy',
                                      style: TextStyle(color: AppColors.textMuted),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      onLogout();
                                    },
                                    child: const Text(
                                      'Đăng Xuất',
                                      style: TextStyle(
                                        color: AppColors.dangerRed,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                          isDestructive: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildInitialsFallback(AppState state) {
    return Center(
      child: Text(
        state.initials,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildAvatarContent(AppState state) {
    final raw = state.avatarPath?.trim() ?? '';
    if (raw.isEmpty) {
      return _buildInitialsFallback(state);
    }

    if (raw.startsWith('http://') ||
        raw.startsWith('https://') ||
        raw.startsWith('/uploads/') ||
        raw.startsWith('uploads/')) {
      final resolvedUrl = ApiService.resolveImageUrl(raw);
      return Image.network(
        resolvedUrl,
        width: 76,
        height: 76,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildInitialsFallback(state),
      );
    }

    if (!kIsWeb && File(raw).existsSync()) {
      return Image.file(
        File(raw),
        width: 76,
        height: 76,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildInitialsFallback(state),
      );
    }

    return _buildInitialsFallback(state);
  }

  Widget _buildOptionTile(
    IconData icon,
    String title,
    VoidCallback onTap, {
    String? subtitle,
    bool isDestructive = false,
  }) {
    return ListTile(
      leading: Icon(icon, color: isDestructive ? AppColors.dangerRed : AppColors.primaryTeal, size: 20),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isDestructive ? AppColors.dangerRed : AppColors.textDark,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            )
          : null,
      trailing: const Icon(Icons.chevron_right, size: 20, color: Colors.grey),
      onTap: onTap,
    );
  }
}
