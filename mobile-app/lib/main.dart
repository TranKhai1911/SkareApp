import 'package:flutter/material.dart';
import 'constants/colors.dart';
import 'screens/main_navigation_screen.dart';
import 'screens/login_screen.dart';
import 'services/api_service.dart';
import 'services/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SkareApp());
}

class SkareApp extends StatefulWidget {
  const SkareApp({super.key});

  @override
  State<SkareApp> createState() => _SkareAppState();
}

class _SkareAppState extends State<SkareApp> {
  bool _isCheckingSession = true;
  bool _isLoggedIn = false;
  final GlobalKey<ScaffoldMessengerState> _messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final hasValidSession = await ApiService.verifySavedSession();
    if (hasValidSession) {
      try {
        await AppState.instance.syncUserOnLogin();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _isLoggedIn = hasValidSession;
      _isCheckingSession = false;
    });
  }

  Widget _buildHome() {
    if (_isCheckingSession) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppColors.primaryTeal),
              SizedBox(height: 12),
              Text(
                'Đang kiểm tra phiên đăng nhập...',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    if (_isLoggedIn) {
      return MainNavigationScreen(
        onLogout: () async {
          await ApiService.logout();
          await AppState.instance.resetOnLogout();
          if (!mounted) return;
          setState(() {
            _isLoggedIn = false;
          });
          _messengerKey.currentState?.showSnackBar(
            const SnackBar(
              content: Text('Đăng xuất tài khoản thành công !!!'),
              duration: Duration(seconds: 2),
            ),
          );
        },
      );
    }

    return LoginScreen(
      onLoginSuccess: () async {
        await AppState.instance.syncUserOnLogin();
        if (!mounted) return;
        setState(() {
          _isLoggedIn = true;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: _messengerKey,
      title: 'Skare - Hệ Thống Bán Mỹ Phẩm Tích Hợp AI Phân Tích Da Mặt',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: AppColors.primaryTeal,
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: ColorScheme.fromSwatch().copyWith(
          primary: AppColors.primaryTeal,
          secondary: AppColors.accentGold,
        ),
        fontFamily: 'Roboto',
      ),
      home: _buildHome(),
    );
  }
}