import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../services/api_service.dart';
import '../services/app_state.dart';

class ShippingAddressScreen extends StatefulWidget {
  final bool isFromCheckoutOrProfile;

  const ShippingAddressScreen({
    super.key,
    this.isFromCheckoutOrProfile = false,
  });

  @override
  State<ShippingAddressScreen> createState() => _ShippingAddressScreenState();
}

class _ShippingAddressScreenState extends State<ShippingAddressScreen> {
  final AppState _state = AppState.instance;
  final TextEditingController _provinceController = TextEditingController();
  final TextEditingController _districtController = TextEditingController();
  final TextEditingController _wardController = TextEditingController();
  final TextEditingController _streetController = TextEditingController();

  String _selectedType = 'Nhà riêng';
  bool _isDefaultSwitch = true;
  bool _isSaving = false;
  bool _isLoadingList = true;

  final Map<String, List<String>> _provinceDistrictMap = const {
    'Thành phố Hồ Chí Minh': [
      'Quận 1',
      'Quận 3',
      'Quận 4',
      'Quận 5',
      'Quận 6',
      'Quận 7',
      'Quận 8',
      'Quận 9',
      'Quận 10',
      'Quận Bình Thạnh',
      'Quận Phú Nhuận',
      'Quận Tân Bình',
      'Quận Tân Phú',
      'Quận Gò Vấp',
      'Huyện Hóc Môn',
      'Huyện Bình Chánh',
    ],
    'Đồng Tháp': [
      'Thành phố Cao Lãnh',
      'Thành phố Sa Đéc',
      'Thành phố Hồng Ngự',
      'Huyện Cao Lãnh',
      'Huyện Lấp Vò',
      'Huyện Lai Vung',
    ],
    'Hà Nội': [
      'Quận Hoàn Kiếm',
      'Quận Ba Đình',
      'Quận Đống Đa',
      'Quận Cầu Giấy',
      'Quận Hai Bà Trưng',
      'Quận Thanh Xuân',
      'Quận Nam Từ Liêm',
    ],
    'Thành phố Cần Thơ': [
      'Quận Ninh Kiều',
      'Quận Bình Thủy',
      'Quận Cái Răng',
      'Quận Ô Môn',
    ],
    'Thành phố Đà Nẵng': [
      'Quận Hải Châu',
      'Quận Thanh Khê',
      'Quận Sơn Trà',
      'Quận Ngũ Hành Sơn',
    ],
  };

  @override
  void initState() {
    super.initState();
    _loadAddresses();
  }

  Future<void> _loadAddresses() async {
    setState(() => _isLoadingList = true);
    await _state.fetchAddressesFromApi();
    if (mounted) {
      setState(() {
        _isLoadingList = false;
        // Nếu chưa có địa chỉ nào trong DB thì mặc định bật sẵn nút "Đặt làm mặc định"
        _isDefaultSwitch = _state.savedAddresses.isEmpty;
      });
    }
  }

  @override
  void dispose() {
    _provinceController.dispose();
    _districtController.dispose();
    _wardController.dispose();
    _streetController.dispose();
    super.dispose();
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.dangerRed : AppColors.primaryTeal,
      ),
    );
  }

  Future<void> _saveNewAddress() async {
    final province = _provinceController.text.trim();
    final district = _districtController.text.trim();
    final ward = _wardController.text.trim();
    final street = _streetController.text.trim();

    if (province.isEmpty || district.isEmpty || ward.isEmpty || street.isEmpty) {
      _showSnack(
        'Vui lòng nhập đầy đủ Tỉnh/TP, Quận/Huyện, Phường/Xã và Số nhà/Tên đường.',
        isError: true,
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final res = await ApiService.addAddress(
        province: province,
        district: district,
        ward: ward,
        streetAddress: street,
        addressType: _selectedType,
        isDefault: _isDefaultSwitch,
        recipientName: _state.fullName,
        recipientPhone: _state.phone,
      );

      if (res['success'] == true) {
        await _state.fetchAddressesFromApi();

        // Nếu địa chỉ mới không đặt mặc định nhưng user chọn lưu để dùng luôn
        if (!_isDefaultSwitch) {
          await _state.updateShippingAddress(
            province: province,
            district: district,
            ward: ward,
            streetAddress: street,
            addressType: _selectedType,
          );
        }

        // Reset form để user có thể nhập thêm địa chỉ khác (Nhà riêng / Công ty)
        _provinceController.clear();
        _districtController.clear();
        _wardController.clear();
        _streetController.clear();
        setState(() {
          _selectedType = 'Nhà riêng';
          _isDefaultSwitch = false;
        });

        _showSnack(res['message'] ?? 'Đã lưu địa chỉ giao hàng mới!');
      } else {
        _showSnack(res['message'] ?? 'Không thể lưu địa chỉ!', isError: true);
      }
    } catch (e) {
      _showSnack('Lỗi kết nối tới máy chủ!', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _selectSavedAddress(Map<String, dynamic> addr) async {
    await _state.updateShippingAddress(
      province: addr['province']?.toString() ?? '',
      district: addr['district']?.toString() ?? '',
      ward: addr['ward']?.toString() ?? '',
      streetAddress: addr['street_address']?.toString() ?? '',
      addressType: addr['address_type']?.toString() ?? 'Nhà riêng',
    );
    _showSnack('Đã chọn giao tới: ${_state.fullAddressText}');
    if (widget.isFromCheckoutOrProfile && mounted) {
      Navigator.pop(context, true);
    } else {
      setState(() {});
    }
  }

  Future<void> _setAsDefault(int addressId) async {
    final ok = await ApiService.setDefaultAddress(addressId);
    if (ok) {
      await _state.fetchAddressesFromApi();
      _showSnack('Đã đặt làm địa chỉ mặc định!');
      setState(() {});
    } else {
      _showSnack('Không thể cập nhật địa chỉ mặc định!', isError: true);
    }
  }

  Future<void> _deleteSavedAddress(int addressId) async {
    final ok = await ApiService.deleteAddress(addressId);
    if (ok) {
      await _state.fetchAddressesFromApi();
      _showSnack('Đã xóa địa chỉ!');
      setState(() {});
    } else {
      _showSnack('Không thể xóa địa chỉ!', isError: true);
    }
  }

  void _openProvincePicker() {
    final provinces = _provinceDistrictMap.keys.toList();
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Chọn Tỉnh/Thành phố',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textDark),
                ),
              ),
              const Divider(height: 1),
              ...provinces.map(
                (p) => ListTile(
                  title: Text(p, style: const TextStyle(fontSize: 14)),
                  trailing: _provinceController.text.trim() == p
                      ? const Icon(Icons.check, color: AppColors.primaryTeal)
                      : null,
                  onTap: () {
                    setState(() {
                      if (_provinceController.text.trim() != p) {
                        _districtController.clear();
                      }
                      _provinceController.text = p;
                    });
                    Navigator.pop(ctx);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openDistrictPicker() {
    final currentProvince = _provinceController.text.trim();
    final districts = _provinceDistrictMap[currentProvince] ?? [];

    if (districts.isEmpty) {
      _showSnack('Bạn có thể nhập trực tiếp tên Quận/Huyện vào ô bên trái!');
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Chọn Quận/Huyện ($currentProvince)',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textDark),
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: districts.length,
                    itemBuilder: (_, index) {
                      final d = districts[index];
                      return ListTile(
                        title: Text(d, style: const TextStyle(fontSize: 14)),
                        trailing: _districtController.text.trim() == d
                            ? const Icon(Icons.check, color: AppColors.primaryTeal)
                            : null,
                        onTap: () {
                          setState(() {
                            _districtController.text = d;
                          });
                          Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAddressTypeChip(String label, IconData icon) {
    final isSelected = _selectedType == label;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedType = label),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFF0FDFA) : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? AppColors.primaryTeal : AppColors.borderSubtle,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: isSelected ? AppColors.primaryTeal : AppColors.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? AppColors.primaryTeal : AppColors.textDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: AppColors.primaryTeal,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.isFromCheckoutOrProfile ? 'Địa chỉ giao hàng' : 'Chọn khu vực của bạn',
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: ListenableBuilder(
        listenable: _state,
        builder: (context, _) {
          final addresses = _state.savedAddresses;

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. KHU VỰC ĐANG CHỌN HIỆN TẠI
                Container(
                  width: double.infinity,
                  color: const Color(0xFFF8FAFC),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Địa chỉ giao hàng đang chọn',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.textDark),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _state.addressType,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0369A1),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.location_on, size: 17, color: AppColors.primaryTeal),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _state.fullAddressText.isNotEmpty
                                  ? _state.fullAddressText
                                  : 'Chưa có địa chỉ giao hàng. Vui lòng thêm địa chỉ bên dưới.',
                              style: const TextStyle(fontSize: 13, color: AppColors.textDark, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // 2. FORM THÊM ĐỊA CHỈ MỚI
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'THÊM ĐỊA CHỈ MỚI',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Tỉnh / Thành phố
                      TextField(
                        controller: _provinceController,
                        decoration: InputDecoration(
                          label: RichText(
                            text: const TextSpan(
                              text: 'Tỉnh/Thành phố ',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                              children: [TextSpan(text: '*', style: TextStyle(color: Colors.red))],
                            ),
                          ),
                          hintText: 'Chọn hoặc nhập Tỉnh/Thành phố',
                          hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.textMuted),
                            onPressed: _openProvincePicker,
                          ),
                          enabledBorder: const UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.borderSubtle),
                          ),
                          focusedBorder: const UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.primaryTeal, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Quận / Huyện (MỚI BỔ SUNG)
                      TextField(
                        controller: _districtController,
                        decoration: InputDecoration(
                          label: RichText(
                            text: const TextSpan(
                              text: 'Quận/Huyện ',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                              children: [TextSpan(text: '*', style: TextStyle(color: Colors.red))],
                            ),
                          ),
                          hintText: 'Ví dụ: Quận 1, TP. Thủ Đức...',
                          hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.textMuted),
                            onPressed: _openDistrictPicker,
                          ),
                          enabledBorder: const UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.borderSubtle),
                          ),
                          focusedBorder: const UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.primaryTeal, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Phường / Xã
                      TextField(
                        controller: _wardController,
                        decoration: InputDecoration(
                          label: RichText(
                            text: const TextSpan(
                              text: 'Phường/Xã ',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                              children: [TextSpan(text: '*', style: TextStyle(color: Colors.red))],
                            ),
                          ),
                          hintText: 'Ví dụ: Phường Bến Nghé',
                          hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                          enabledBorder: const UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.borderSubtle),
                          ),
                          focusedBorder: const UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.primaryTeal, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Số nhà, tên đường
                      TextField(
                        controller: _streetController,
                        decoration: InputDecoration(
                          label: RichText(
                            text: const TextSpan(
                              text: 'Số nhà, tên đường ',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                              children: [TextSpan(text: '*', style: TextStyle(color: Colors.red))],
                            ),
                          ),
                          hintText: 'Ví dụ: 81 Hồ Tùng Mậu',
                          hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                          enabledBorder: const UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.borderSubtle),
                          ),
                          focusedBorder: const UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.primaryTeal, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Loại địa chỉ: Nhà riêng / Công ty
                      const Text(
                        'Loại địa chỉ',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildAddressTypeChip('Nhà riêng', Icons.home_outlined),
                          const SizedBox(width: 12),
                          _buildAddressTypeChip('Công ty', Icons.business_outlined),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Công tắc đặt làm địa chỉ mặc định
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: SwitchListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                          title: const Text(
                            'Đặt địa chỉ này làm địa chỉ mặc định?',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark),
                          ),
                          activeColor: AppColors.primaryTeal,
                          value: _isDefaultSwitch,
                          onChanged: (val) => setState(() => _isDefaultSwitch = val),
                        ),
                      ),
                      const SizedBox(height: 18),

                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton(
                          onPressed: _isSaving ? null : _saveNewAddress,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryTeal,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Text(
                                  'LƯU ĐỊA CHỈ MỚI',
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, letterSpacing: 0.5),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),

                const Divider(thickness: 6, color: Color(0xFFF1F5F9)),

                // 3. DANH SÁCH ĐỊA CHỈ ĐÃ LƯU (THAY THẾ CHI NHÁNH GẦN BẠN)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'ĐỊA CHỈ ĐÃ LƯU CỦA BẠN',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                              letterSpacing: 0.4,
                            ),
                          ),
                          Text(
                            '${addresses.length} địa chỉ',
                            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (_isLoadingList)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: CircularProgressIndicator(color: AppColors.primaryTeal),
                          ),
                        )
                      else if (addresses.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: const Column(
                            children: [
                              Icon(Icons.add_location_alt_outlined, size: 34, color: AppColors.textMuted),
                              SizedBox(height: 8),
                              Text(
                                'Bạn chưa lưu địa chỉ nào.\nHãy điền biểu mẫu phía trên để thêm Nhà riêng hoặc Công ty.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.4),
                              ),
                            ],
                          ),
                        )
                      else
                        ...addresses.map((addr) {
                          final int id = addr['address_id'] as int;
                          final String type = addr['address_type']?.toString() ?? 'Nhà riêng';
                          final bool isDefault = addr['is_default'] == true;
                          final String fullLine =
                              '${addr['street_address']}, ${addr['ward']}, ${addr['district']}, ${addr['province']}';
                          final bool isCurrentSelected = _state.fullAddressText == fullLine;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: isCurrentSelected ? const Color(0xFFF0FDFA) : Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isCurrentSelected ? AppColors.primaryTeal : const Color(0xFFE2E8F0),
                                width: isCurrentSelected ? 1.5 : 1,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => _selectSavedAddress(addr),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          type == 'Công ty' ? Icons.business : Icons.home,
                                          size: 16,
                                          color: AppColors.primaryTeal,
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: type == 'Công ty'
                                                ? const Color(0xFFFEF3C7)
                                                : const Color(0xFFE0F2FE),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            type,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: type == 'Công ty'
                                                  ? const Color(0xFFB45309)
                                                  : const Color(0xFF0369A1),
                                            ),
                                          ),
                                        ),
                                        if (isDefault) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryTeal,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text(
                                              'Mặc định',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                        const Spacer(),
                                        if (isCurrentSelected)
                                          const Icon(Icons.check_circle, size: 18, color: AppColors.primaryTeal),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      fullLine,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: AppColors.textDark,
                                        fontWeight: FontWeight.w500,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (!isDefault)
                                          TextButton(
                                            onPressed: () => _setAsDefault(id),
                                            style: TextButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(horizontal: 8),
                                              minimumSize: const Size(0, 30),
                                            ),
                                            child: const Text(
                                              'Đặt mặc định',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: AppColors.primaryTeal,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        TextButton(
                                          onPressed: () => _deleteSavedAddress(id),
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(horizontal: 8),
                                            minimumSize: const Size(0, 30),
                                          ),
                                          child: const Text(
                                            'Xóa',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: AppColors.dangerRed,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}