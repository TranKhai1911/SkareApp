import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../constants/colors.dart';
import '../services/api_service.dart';
import '../services/app_state.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final AppState _state = AppState.instance;
  final ImagePicker _picker = ImagePicker();

  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;

  String? _pendingAvatarPath;
  XFile? _pendingAvatarFile;
  Uint8List? _pendingAvatarBytes;
  bool _clearAvatar = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _state.fullName);
    _emailController = TextEditingController(text: _state.email);
    _phoneController = TextEditingController(text: _state.phone);
    _pendingAvatarPath = _state.avatarPath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        final bytes = await picked.readAsBytes();
        if (!mounted) return;
        setState(() {
          _pendingAvatarFile = picked;
          _pendingAvatarBytes = bytes;
          _pendingAvatarPath = picked.path;
          _clearAvatar = false;
        });
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể truy cập ${source == ImageSource.camera ? "camera" : "thư viện ảnh"}: ${e.message ?? e.code}'),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Thiết bị hiện không hỗ trợ chọn ảnh này.'),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  void _showAvatarPickerSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Thay đổi ảnh đại diện',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textDark),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: AppColors.primaryTeal),
              title: const Text('Chụp ảnh mới bằng Camera'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAvatar(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: AppColors.primaryTeal),
              title: const Text('Chọn ảnh từ thư viện'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAvatar(ImageSource.gallery);
              },
            ),
            if (_pendingAvatarFile != null ||
                (_pendingAvatarPath != null && _pendingAvatarPath!.trim().isNotEmpty))
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.dangerRed),
                title: const Text('Xóa ảnh đại diện', style: TextStyle(color: AppColors.dangerRed)),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _pendingAvatarFile = null;
                    _pendingAvatarBytes = null;
                    _pendingAvatarPath = null;
                    _clearAvatar = true;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveProfile() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập Họ và tên !!!'),
          backgroundColor: AppColors.dangerRed,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    String? uploadedAvatarUrl;
    if (_pendingAvatarFile != null) {
      final uploadRes = await ApiService.uploadAvatar(_pendingAvatarFile!);
      if (!mounted) return;
      if (uploadRes['success'] != true || uploadRes['image_url'] == null) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(uploadRes['message'] ?? 'Tải ảnh đại diện thất bại!'),
            backgroundColor: AppColors.dangerRed,
          ),
        );
        return;
      }
      uploadedAvatarUrl = uploadRes['image_url'].toString();
    }

    final bool shouldUpdateAvatar = _clearAvatar || uploadedAvatarUrl != null;
    final result = await ApiService.updateProfile(
      fullName: name,
      phone: phone,
      avatar: _clearAvatar ? null : uploadedAvatarUrl,
      updateAvatar: shouldUpdateAvatar,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      final updatedUser = result['user'] as Map<String, dynamic>?;
      final savedAvatar = _clearAvatar
          ? null
          : (updatedUser?['avatar']?.toString() ?? uploadedAvatarUrl ?? _pendingAvatarPath);

      await _state.updateProfile(
        fullName: name,
        email: _state.email,
        phone: phone,
        skinProfile: _state.skinProfile,
        avatarPath: savedAvatar,
        clearAvatar: _clearAvatar,
      );

      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? 'Đã cập nhật thông tin cá nhân thành công!'),
          backgroundColor: AppColors.primaryTeal,
        ),
      );
      Navigator.pop(context, true);
    } else {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? 'Cập nhật thất bại!'),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  Widget _buildInitialsFallback() {
    return Center(
      child: Text(
        _state.initials,
        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildAvatarPreview() {
    if (_pendingAvatarBytes != null) {
      return Image.memory(
        _pendingAvatarBytes!,
        width: 90,
        height: 90,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildInitialsFallback(),
      );
    }

    final raw = _pendingAvatarPath?.trim() ?? '';
    if (raw.isEmpty) {
      return _buildInitialsFallback();
    }

    if (raw.startsWith('http://') ||
        raw.startsWith('https://') ||
        raw.startsWith('/uploads/') ||
        raw.startsWith('uploads/')) {
      return Image.network(
        ApiService.resolveImageUrl(raw),
        width: 90,
        height: 90,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildInitialsFallback(),
      );
    }

    if (!kIsWeb && File(raw).existsSync()) {
      return Image.file(
        File(raw),
        width: 90,
        height: 90,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildInitialsFallback(),
      );
    }

    return _buildInitialsFallback();
  }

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
          'Chỉnh Sửa Thông Tin',
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // AVATAR PICKER HEADER
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _showAvatarPickerSheet,
                    child: Stack(
                      children: [
                        Container(
                          width: 90,
                          height: 90,
                          decoration: BoxDecoration(
                            color: AppColors.primaryTeal,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4), width: 3),
                          ),
                          child: ClipOval(
                            child: _buildAvatarPreview(),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: AppColors.accentGold,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _showAvatarPickerSheet,
                    icon: const Icon(Icons.edit_outlined, size: 16, color: AppColors.primaryTeal),
                    label: const Text(
                      'Đổi ảnh đại diện',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primaryTeal),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // EDITABLE FORM FIELDS
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Họ và tên',
                      prefixIcon: const Icon(Icons.person_outline, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _emailController,
                    readOnly: true,
                    style: const TextStyle(color: AppColors.textMuted),
                    decoration: InputDecoration(
                      labelText: 'Email đăng nhập (Không thể thay đổi)',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      prefixIcon: const Icon(Icons.email_outlined, size: 20, color: AppColors.textMuted),
                      suffixIcon: const Icon(Icons.lock_outline, size: 18, color: Colors.grey),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Số điện thoại',
                      hintText: 'Nhập số điện thoại liên hệ',
                      prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.face_retouching_natural, color: Color(0xFF0369A1), size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2),
                              Text(
                                _state.skinProfile,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textDark,
                                ),
                              ),
                              const Divider(
                                color: Colors.blueAccent,
                                thickness: 1, // độ dày đường kẻ (tùy chọn)
                                height: 16,    // tổng chiều cao vùng chứa (tùy chọn)
                              ),
                              const Text(
                                '* Tình trạng da mặt & mức độ mụn hiện tại của quý khách (Hệ Thống Tự Động Cập Nhật Sau Khi Đã Phân Tích).',
                                style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveProfile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryTeal,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                      )
                    : const Text('CẬP NHẬT THÔNG TIN', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}