import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/colors.dart';
import '../services/app_state.dart';
import 'home_screen.dart';
import 'category_screen.dart';
import 'skin_ai_screen.dart';
import 'cart_screen.dart';
import 'profile_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  final VoidCallback? onLogout;

  const MainNavigationScreen({super.key, this.onLogout});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver { 
  final AppState _state = AppState.instance;
  int _currentIndex = 0;
  String? _selectedCategory;
  DateTime? _lastBackPressed;
  DateTime? _lastBackEventAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); 
    _state.init();
  }

  @override
  void dispose() { 
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) { 
    if (state == AppLifecycleState.resumed && _currentIndex == 4) {
      _state.refreshUserProfile();
    }
  }

  void _onSelectTab(int index) {
    _lastBackPressed = null;
    setState(() {
      _currentIndex = index;
    });
    if (index == 4) {
      _state.refreshUserProfile();
    }
  }

  void _onSelectCategory(String category) {
    _lastBackPressed = null;
    setState(() {
      _selectedCategory = category;
      _currentIndex = 1;
    });
  }

  void _handleBackPress(bool didPop, Object? result) {
    if (didPop) return;

    final now = DateTime.now();
    // Bỏ qua nếu cùng 1 cú vuốt/bấm bị bắn lặp trong vòng 400ms
    if (_lastBackEventAt != null &&
        now.difference(_lastBackEventAt!) < const Duration(milliseconds: 400)) {
      debugPrint('BACK_IGNORED_DOUBLE_FIRE (tab=$_currentIndex)');
      return;
    }
    _lastBackEventAt = now;

    // Đang ở tab phụ -> quay về Trang chủ
    if (_currentIndex != 0) {
      _lastBackPressed = null;
      debugPrint('BACK_TO_HOME (from tab=$_currentIndex)');
      setState(() {
        _currentIndex = 0;
      });
      return;
    }

    // Hiển thị thông báo thoát ứng dụng nếu người dùng lỡ tay vuốt hoặc bấm thoát 1 lần
    if (_lastBackPressed == null ||
        now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
      _lastBackPressed = now;
      debugPrint('BACK_HOME_FIRST_PRESS -> show snackbar');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Vuốt hoặc bấm 1 lần nữa để thoát khỏi ứng dụng !!!'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }

    // Nếu người dùng bấm hoặc vuốt thêm lần nữa thì yêu cầu hợp lệ -> thoát ứng dụng
    debugPrint('BACK_HOME_EXIT');
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = [
      HomeScreen(
        onNavigateTab: _onSelectTab,
        onSelectCategory: _onSelectCategory,
      ),
      CategoryScreen(
        initialCategory: _selectedCategory,
        onGoToCart: () => _onSelectTab(3),
        onAddToCart: (product) {
          _state.addToCart(product);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Đã thêm "${product.name}" vào Giỏ hàng !!!'),
              backgroundColor: AppColors.primaryTeal,
            ),
          );
        },
      ),
      SkinAiScreen(
        onBack: () => _onSelectTab(0),
        onGoToCart: () => _onSelectTab(3),
      ),
      CartScreen(
        onCheckoutSuccess: () => _onSelectTab(4),
      ),
      ProfileScreen(
        onLogout: () {
          widget.onLogout?.call();
        },
        onGoToCart: () => _onSelectTab(3),
        onContinueShopping: () => _onSelectTab(1),
      ),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handleBackPress,
      child: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: screens,
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: const Border(
              top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: SafeArea(
            child: SizedBox(
              height: 60,
              child: ListenableBuilder(
                listenable: _state,
                builder: (context, _) {
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildNavItem(0, Icons.home_rounded, 'Trang chủ'),
                      _buildNavItem(1, Icons.grid_view_rounded, 'Danh mục'),

                      // HIGHLIGHTED CENTER AI BUTTON
                      GestureDetector(
                        onTap: () => _onSelectTab(2),
                        child: Container(
                          width: 48,
                          height: 48,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFF0E7490), Color(0xFF06B6D4)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF06B6D4).withValues(alpha: 0.4),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
                        ),
                      ),

                      _buildNavItem(
                        3,
                        Icons.shopping_cart_outlined,
                        'Giỏ hàng',
                        badgeCount: _state.totalCartQuantity,
                      ),
                      _buildNavItem(4, Icons.person_outline_rounded, 'Tài khoản'),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label, {int badgeCount = 0}) {
    final isSelected = _currentIndex == index;
    return GestureDetector(
      onTap: () => _onSelectTab(index),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 60,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: isSelected ? AppColors.primaryTeal : const Color(0xFF64748B),
                ),
                if (badgeCount > 0)
                  Positioned(
                    right: -7,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: const BoxDecoration(
                        color: AppColors.accentRose,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$badgeCount',
                        style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? AppColors.primaryTeal : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}