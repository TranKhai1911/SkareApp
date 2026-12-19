import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../constants/colors.dart';
import '../services/api_service.dart';

class DailyCheckinScreen extends StatefulWidget {
  final Map<String, dynamic>? initialStateData;

  const DailyCheckinScreen({
    super.key,
    this.initialStateData,
  });

  @override
  State<DailyCheckinScreen> createState() => _DailyCheckinScreenState();
}

class _DailyCheckinScreenState extends State<DailyCheckinScreen> {
  final ImagePicker _picker = ImagePicker();

  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isUpdatingTask = false;
  bool _isUnauthorized = false;
  String? _errorMessage;

  Map<String, dynamic>? _challenge;
  List<Map<String, dynamic>> _days = [];
  int _currentDayNumber = 0;
  int _selectedDayNumber = 1;
  Map<String, dynamic> _stats = {};
  bool _isAfter19h = false;
  bool _isDemoLocked = false;

  DateTime? _deadline19hUtc;
  Duration _serverClockOffset = Duration.zero;
  Duration _remainingTo19h = Duration.zero;
  Timer? _countdownTimer;

  // Chế độ chụp điểm danh hôm nay: 'single' (1 góc) hoặc 'multiview' (3 góc)
  String _captureMode = 'single';
  String? _frontPath;
  String? _leftPath;
  String? _rightPath;

  @override
  void initState() {
    super.initState();
    if (widget.initialStateData != null) {
      _applyServerState(widget.initialStateData!);
      _isLoading = false;
    } else {
      _loadCurrentState();
    }
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _tickCountdown();
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _applyServerState(Map<String, dynamic> data) {
    final challenge = data['challenge'] is Map
        ? Map<String, dynamic>.from(data['challenge'] as Map)
        : null;
    final rawDays = data['days'] is List ? data['days'] as List : const [];
    final days = rawDays
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final currentDay = int.tryParse('${data['current_day_number'] ?? 0}') ?? 0;
    final isAfter19 = data['is_after_19h'] == true;
    final isDemoLocked = data['is_demo_locked'] == true;
    final stats = data['stats'] is Map
        ? Map<String, dynamic>.from(data['stats'] as Map)
        : <String, dynamic>{};

    final serverTimeStr = data['server_time']?.toString();
    final deadlineStr = data['deadline_19h']?.toString();
    if (serverTimeStr != null && deadlineStr != null) {
      final serverDt = DateTime.tryParse(serverTimeStr)?.toUtc();
      final deadlineDt = DateTime.tryParse(deadlineStr)?.toUtc();
      if (serverDt != null && deadlineDt != null) {
        _serverClockOffset = serverDt.difference(DateTime.now().toUtc());
        _deadline19hUtc = deadlineDt;
      }
    }

    setState(() {
      _challenge = challenge;
      _days = days;
      _currentDayNumber = currentDay;
      if (_selectedDayNumber < 1 || _selectedDayNumber > 30) {
        _selectedDayNumber = currentDay > 0 ? currentDay : 1;
      } else if (_challenge == null || _selectedDayNumber == 1 && currentDay > 1 && widget.initialStateData == null) {
        _selectedDayNumber = currentDay > 0 ? currentDay : 1;
      }
      _isAfter19h = isAfter19;
      _isDemoLocked = isDemoLocked;
      _stats = stats;
      _isUnauthorized = false;
      _errorMessage = null;
    });
    _tickCountdown();
  }

  void _tickCountdown() {
    if (!mounted || _deadline19hUtc == null) return;
    if (_isAfter19h || _isDemoLocked) {
      if (_remainingTo19h != Duration.zero) {
        setState(() => _remainingTo19h = Duration.zero);
      }
      return;
    }

    final estimatedServerNow = DateTime.now().toUtc().add(_serverClockOffset);
    final diff = _deadline19hUtc!.difference(estimatedServerNow);
    if (diff.isNegative || diff.inSeconds <= 0) {
      setState(() {
        _remainingTo19h = Duration.zero;
        _isAfter19h = true;
      });
      _loadCurrentState(silent: true);
    } else {
      setState(() {
        _remainingTo19h = diff;
      });
    }
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours.toString().padLeft(2, '0');
    final mins = (d.inMinutes % 60).toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$mins:$secs';
  }

  Future<void> _loadCurrentState({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final res = await ApiService.getCurrentCheckin();
    if (!mounted) return;

    if (res['success'] == true && res['data'] is Map) {
      final data = Map<String, dynamic>.from(res['data'] as Map);
      _applyServerState(data);
      setState(() {
        _isLoading = false;
        if (_currentDayNumber > 0) {
          _selectedDayNumber = _currentDayNumber;
        }
      });
    } else {
      final statusCode = res['statusCode'];
      setState(() {
        _isLoading = false;
        _isUnauthorized = statusCode == 401;
        _errorMessage = (res['message'] ?? 'Không thể tải dữ liệu lộ trình 30 ngày').toString();
      });
    }
  }

  Future<void> _startDefaultChallenge() async {
    setState(() => _isSubmitting = true);
    final res = await ApiService.startCheckinChallenge(
      initialSkinType: 'Normal',
      initialAcneLevel: 'Level_0',
      createDay1: false,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res['success'] == true && res['data'] is Map) {
      _applyServerState(Map<String, dynamic>.from(res['data'] as Map));
      setState(() {
        _selectedDayNumber = _currentDayNumber > 0 ? _currentDayNumber : 1;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Đã khởi tạo lộ trình 30 ngày!').toString()),
          backgroundColor: AppColors.primaryTeal,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Không thể khởi tạo lộ trình').toString()),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  Future<void> _pickImageForAngle(String angle, ImageSource source) async {
    if (_isSubmitting || _isAfter19h) return;
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 88,
      );
      if (file == null || !mounted) return;
      setState(() {
        if (angle == 'front') _frontPath = file.path;
        if (angle == 'left') _leftPath = file.path;
        if (angle == 'right') _rightPath = file.path;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không mở được Camera/Thư viện. Bạn có thể dùng nút "Dùng ảnh mẫu" để kiểm thử!'),
          backgroundColor: AppColors.warningOrange,
        ),
      );
    }
  }

  Future<void> _useSampleImageForCheckin() async {
    try {
      final byteData = await rootBundle.load('assets/images/face_scan.jpg');
      final bytes = byteData.buffer.asUint8List();
      final frontFile = File('${Directory.systemTemp.path}/checkin_sample_front.jpg');
      await frontFile.writeAsBytes(bytes);

      if (_captureMode == 'multiview') {
        final leftFile = File('${Directory.systemTemp.path}/checkin_sample_left.jpg');
        final rightFile = File('${Directory.systemTemp.path}/checkin_sample_right.jpg');
        await leftFile.writeAsBytes(bytes);
        await rightFile.writeAsBytes(bytes);
        if (!mounted) return;
        setState(() {
          _frontPath = frontFile.path;
          _leftPath = leftFile.path;
          _rightPath = rightFile.path;
        });
      } else {
        if (!mounted) return;
        setState(() {
          _frontPath = frontFile.path;
        });
      }
    } catch (_) {}
  }

  Future<void> _submitDailyCheckin() async {
    if (_isSubmitting || _isAfter19h) return;

    if (_captureMode == 'single' && (_frontPath == null || _frontPath!.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chụp hoặc chọn ảnh chính diện để điểm danh hôm nay!'),
          backgroundColor: AppColors.warningOrange,
        ),
      );
      return;
    }

    if (_captureMode == 'multiview') {
      final count = [_frontPath, _leftPath, _rightPath].where((p) => p != null && p.isNotEmpty).length;
      if (_frontPath == null && count < 2) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chế độ 3 góc yêu cầu ít nhất ảnh Chính diện hoặc tối thiểu 2 góc ảnh!'),
            backgroundColor: AppColors.warningOrange,
          ),
        );
        return;
      }
    }

    setState(() => _isSubmitting = true);
    final res = await ApiService.submitDailyCheckin(
      frontPath: _frontPath,
      leftPath: _captureMode == 'multiview' ? _leftPath : null,
      rightPath: _captureMode == 'multiview' ? _rightPath : null,
      scanMode: _captureMode,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res['success'] == true && res['data'] is Map) {
      _applyServerState(Map<String, dynamic>.from(res['data'] as Map));
      setState(() {
        _frontPath = null;
        _leftPath = null;
        _rightPath = null;
        _selectedDayNumber = _currentDayNumber;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Điểm danh hôm nay thành công!').toString()),
          backgroundColor: AppColors.successGreen,
        ),
      );
    } else {
      if (res['statusCode'] == 403) {
        _loadCurrentState(silent: true);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Không thể điểm danh hôm nay').toString()),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  Future<void> _toggleTask(int checkinId, String taskId, bool nextDone) async {
    if (_isUpdatingTask) return;
    setState(() => _isUpdatingTask = true);

    final res = await ApiService.updateCheckinTask(
      checkinId: checkinId,
      taskId: taskId,
      done: nextDone,
    );
    if (!mounted) return;
    setState(() => _isUpdatingTask = false);

    if (res['success'] == true && res['data'] is Map) {
      _applyServerState(Map<String, dynamic>.from(res['data'] as Map));
    } else {
      if (res['statusCode'] == 403) {
        _loadCurrentState(silent: true);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Không thể cập nhật nhiệm vụ').toString()),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  Future<void> _openSummaryScreen() async {
    setState(() => _isSubmitting = true);
    final res = await ApiService.getCheckinSummary(
      challengeId: int.tryParse('${_challenge?['challenge_id'] ?? ''}'),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res['success'] == true && res['data'] is Map) {
      final payload = Map<String, dynamic>.from(res['data'] as Map);
      final summary = payload['summary'] is Map
          ? Map<String, dynamic>.from(payload['summary'] as Map)
          : <String, dynamic>{};
      final challenge = payload['challenge'] is Map
          ? Map<String, dynamic>.from(payload['challenge'] as Map)
          : (_challenge ?? <String, dynamic>{});

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChallengeSummaryScreen(
            challenge: challenge,
            summary: summary,
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Không thể tạo báo cáo tổng kết').toString()),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  Future<void> _handleDemoMenu(String action) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    if (action == 'demo_lock_19h') {
      final res = await ApiService.demoLock19h();
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      if (res['success'] == true && res['data'] is Map) {
        _applyServerState(Map<String, dynamic>.from(res['data'] as Map));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((res['message'] ?? 'Đã giả lập chốt sổ 19:00!').toString()),
            backgroundColor: AppColors.warningOrange,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((res['message'] ?? 'Không thể giả lập chốt sổ 19:00').toString()),
            backgroundColor: AppColors.dangerRed,
          ),
        );
      }
    } else if (action == 'demo_seed_30days') {
      final res = await ApiService.demoSeed30Days();
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      if (res['success'] == true && res['data'] is Map) {
        _applyServerState(Map<String, dynamic>.from(res['data'] as Map));
        setState(() {
          _selectedDayNumber = 30;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((res['message'] ?? 'Đã nạp dữ liệu mẫu 30 ngày!').toString()),
            backgroundColor: AppColors.successGreen,
          ),
        );
        await _openSummaryScreen();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((res['message'] ?? 'Không thể nạp dữ liệu mẫu 30 ngày').toString()),
            backgroundColor: AppColors.dangerRed,
          ),
        );
      }
    }
  }

  Map<String, dynamic>? _findDayEntry(int dayNumber) {
    for (final d in _days) {
      if (int.tryParse('${d['day_number']}') == dayNumber) {
        return d;
      }
    }
    return null;
  }

  Widget _buildNetworkOrAssetImage(String? rawUrl, {double size = 64}) {
    final resolved = ApiService.resolveImageUrl(rawUrl);
    if (resolved.isEmpty) {
      return Container(
        width: size,
        height: size,
        color: const Color(0xFFF1F5F9),
        child: const Icon(Icons.face_retouching_natural, color: AppColors.textMuted),
      );
    }
    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return Image.network(
        resolved,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          color: const Color(0xFFF1F5F9),
          child: const Icon(Icons.broken_image_outlined, color: AppColors.textMuted),
        ),
      );
    }
    return Image.asset(
      resolved,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        width: size,
        height: size,
        color: const Color(0xFFF1F5F9),
        child: const Icon(Icons.face, color: AppColors.textMuted),
      ),
    );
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
          'Điểm Danh Da 30 Ngày',
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: 'Làm mới dữ liệu',
            onPressed: _isLoading || _isSubmitting ? null : () => _loadCurrentState(),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            tooltip: 'Tùy chọn Demo bảo vệ đồ án',
            onSelected: _handleDemoMenu,
            itemBuilder: (ctx) => const [
              PopupMenuItem(
                value: 'demo_lock_19h',
                child: Row(
                  children: [
                    Icon(Icons.lock_clock, size: 18, color: AppColors.warningOrange),
                    SizedBox(width: 8),
                    Text('Demo: Giả lập chốt sổ 19:00', style: TextStyle(fontSize: 13)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'demo_seed_30days',
                child: Row(
                  children: [
                    Icon(Icons.auto_graph_rounded, size: 18, color: AppColors.primaryTeal),
                    SizedBox(width: 8),
                    Text('Demo: Tổng kết đủ 30 ngày', style: TextStyle(fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primaryTeal),
      );
    }

    if (_isUnauthorized) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_person_outlined, size: 54, color: AppColors.primaryTeal),
              const SizedBox(height: 12),
              const Text(
                'Vui lòng đăng nhập để theo dõi lộ trình 30 ngày',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textDark),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage ?? 'Hệ thống cần lưu nhật ký soi da và tiến độ điểm danh theo tài khoản của bạn.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    if (_challenge == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: AppColors.primarySubtle,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.calendar_month_rounded, size: 34, color: AppColors.primaryTeal),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Chưa có lộ trình chăm sóc da 30 ngày',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Điểm danh mỗi ngày trước 19:00, AI sẽ theo dõi tiến triển da mặt, so sánh với ngày hôm trước và đưa ra checklist nhiệm vụ cụ thể.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.4),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _startDefaultChallenge,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryTeal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      _isSubmitting ? 'Đang khởi tạo...' : 'Bắt đầu lộ trình 30 ngày ngay',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final selectedEntry = _findDayEntry(_selectedDayNumber);
    final selectedCheckin = selectedEntry?['checkin'] is Map
        ? Map<String, dynamic>.from(selectedEntry!['checkin'] as Map)
        : null;
    final todayEntry = _findDayEntry(_currentDayNumber);
    final todayHasCheckin = todayEntry?['checkin'] != null;
    final isViewingToday = _selectedDayNumber == _currentDayNumber;

    return RefreshIndicator(
      color: AppColors.primaryTeal,
      onRefresh: () => _loadCurrentState(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildChallengeHeaderCard(),
            const SizedBox(height: 12),
            _buildCountdown19hCard(),
            const SizedBox(height: 12),
            _build30DayProgressGrid(),
            const SizedBox(height: 12),
            if (isViewingToday && !todayHasCheckin) ...[
              _buildTodayCaptureSection(),
              const SizedBox(height: 12),
            ],
            if (selectedCheckin != null)
              _buildDayDetailAndTasksCard(selectedCheckin, selectedEntry!)
            else
              _buildSelectedEmptyDayCard(selectedEntry),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _openSummaryScreen,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryDark,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.analytics_outlined),
                label: const Text(
                  'Xem Báo Cáo Tổng Kết 30 Ngày',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildChallengeHeaderCard() {
    final title = (_challenge?['title'] ?? 'Lộ trình cải thiện làn da 30 ngày').toString();
    final checkedIn = _stats['checked_in_days'] ?? 0;
    final taskPct = _stats['task_completion_rate'] ?? 0;
    final startDate = (_challenge?['start_date'] ?? '').toString();
    final endDate = (_challenge?['end_date'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryTeal, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.spa_rounded, color: AppColors.accentCyan, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Ngày $_currentDayNumber/30',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Thời gian: $startDate → $endDate',
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildMiniStat('Điểm danh', '$checkedIn/30 ngày'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMiniStat('Hoàn thành NV', '$taskPct%'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMiniStat('Mục tiêu gốc', '${_challenge?['initial_acne_level'] ?? 'Level_0'}'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _buildCountdown19hCard() {
    final isLocked = _isAfter19h || _isDemoLocked;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isLocked ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDFA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isLocked ? AppColors.dangerRed.withValues(alpha: 0.35) : AppColors.primaryTeal.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isLocked ? AppColors.dangerRed : AppColors.primaryTeal,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isLocked ? Icons.lock_clock : Icons.timer_outlined,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isLocked
                      ? 'Đã chốt sổ chu kỳ hôm nay (sau 19:00)'
                      : 'Đếm ngược chốt sổ hôm nay (19:00 GMT+7)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: isLocked ? AppColors.dangerRed : AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isLocked
                      ? 'Nút chụp ảnh & checkbox hôm nay đã khóa cứng. Chu kỳ mới mở lại lúc 00:00.'
                      : 'Hoàn tất chụp ảnh & tick nhiệm vụ trước khi đồng hồ về 00:00:00.',
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isLocked ? AppColors.dangerRed : AppColors.darkSlate,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              isLocked ? 'ĐÃ KHÓA' : _formatDuration(_remainingTo19h),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _build30DayProgressGrid() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.grid_view_rounded, color: AppColors.primaryTeal, size: 18),
              SizedBox(width: 6),
              Text(
                'Lưới Tiến Độ 30 Ngày (Bấm từng ngày để xem)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 30,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 6,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
              childAspectRatio: 1.05,
            ),
            itemBuilder: (context, idx) {
              final dayNumber = idx + 1;
              final entry = _findDayEntry(dayNumber);
              final status = (entry?['status'] ?? 'upcoming').toString();
              final isSelected = _selectedDayNumber == dayNumber;

              Color bgColor;
              Color textColor;
              Color borderColor;
              IconData? miniIcon;

              switch (status) {
                case 'completed_full':
                  bgColor = AppColors.successGreen;
                  textColor = Colors.white;
                  borderColor = AppColors.successGreen;
                  miniIcon = Icons.check_circle;
                  break;
                case 'completed_partial':
                case 'in_progress':
                  bgColor = const Color(0xFFFEF3C7);
                  textColor = const Color(0xFF92400E);
                  borderColor = AppColors.warningOrange;
                  miniIcon = status == 'in_progress' ? Icons.timelapse : Icons.incomplete_circle;
                  break;
                case 'missed':
                  bgColor = const Color(0xFFFEE2E2);
                  textColor = AppColors.dangerRed;
                  borderColor = AppColors.dangerRed.withValues(alpha: 0.45);
                  miniIcon = Icons.close;
                  break;
                case 'today_pending':
                  bgColor = AppColors.primarySubtle;
                  textColor = AppColors.primaryTeal;
                  borderColor = AppColors.primaryTeal;
                  miniIcon = Icons.camera_alt_outlined;
                  break;
                default:
                  bgColor = const Color(0xFFF8FAFC);
                  textColor = AppColors.textMuted;
                  borderColor = AppColors.borderSubtle;
              }

              return GestureDetector(
                onTap: () => setState(() => _selectedDayNumber = dayNumber),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected ? AppColors.darkSlate : borderColor,
                      width: isSelected ? 2.2 : 1.1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNumber',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),
                      if (miniIcon != null) ...[
                        const SizedBox(height: 1),
                        Icon(miniIcon, size: 10, color: textColor),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              _buildLegendChip(AppColors.successGreen, 'Đủ 100%'),
              _buildLegendChip(AppColors.warningOrange, 'Một phần / Đang làm'),
              _buildLegendChip(AppColors.dangerRed, 'Bỏ lỡ (0%)'),
              _buildLegendChip(AppColors.primaryTeal, 'Hôm nay'),
              _buildLegendChip(AppColors.textMuted, 'Sắp tới'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegendChip(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
      ],
    );
  }

  Widget _buildTodayCaptureSection() {
    final isLocked = _isAfter19h || _isDemoLocked;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Điểm danh Ngày $_currentDayNumber (Trước 19:00)',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
              ),
              TextButton.icon(
                onPressed: isLocked || _isSubmitting ? null : _useSampleImageForCheckin,
                icon: const Icon(Icons.auto_fix_high, size: 15),
                label: const Text('Dùng ảnh mẫu', style: TextStyle(fontSize: 11)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('1 góc Chính diện')),
                  selected: _captureMode == 'single',
                  onSelected: isLocked ? null : (_) => setState(() => _captureMode = 'single'),
                  selectedColor: AppColors.primaryTeal,
                  labelStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _captureMode == 'single' ? Colors.white : AppColors.textDark,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('3 góc (Trái - Giữa - Phải)')),
                  selected: _captureMode == 'multiview',
                  onSelected: isLocked ? null : (_) => setState(() => _captureMode = 'multiview'),
                  selectedColor: AppColors.primaryTeal,
                  labelStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _captureMode == 'multiview' ? Colors.white : AppColors.textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_captureMode == 'single')
            _buildAngleSlotCard('front', 'Ảnh Chính diện', _frontPath, isLocked)
          else
            Row(
              children: [
                Expanded(child: _buildAngleSlotCard('front', '1. Chính diện', _frontPath, isLocked)),
                const SizedBox(width: 6),
                Expanded(child: _buildAngleSlotCard('left', '2. Góc Trái', _leftPath, isLocked)),
                const SizedBox(width: 6),
                Expanded(child: _buildAngleSlotCard('right', '3. Góc Phải', _rightPath, isLocked)),
              ],
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: (isLocked || _isSubmitting) ? null : _submitDailyCheckin,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryTeal,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Icon(isLocked ? Icons.lock : Icons.fact_check_outlined),
              label: Text(
                isLocked
                    ? 'Đã chốt sổ sau 19:00 — Không thể điểm danh'
                    : _isSubmitting
                        ? 'AI đang phân tích & đối chiếu ngày trước...'
                        : 'Gửi ảnh điểm danh & Nhận nhiệm vụ hôm nay',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAngleSlotCard(String angle, String label, String? localPath, bool isLocked) {
    final hasFile = localPath != null && File(localPath).existsSync();
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: hasFile ? AppColors.successGreen : AppColors.borderSubtle,
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textDark),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 76,
              width: double.infinity,
              color: Colors.white,
              child: hasFile
                  ? Image.file(File(localPath), fit: BoxFit.cover)
                  : const Icon(Icons.add_a_photo_outlined, color: AppColors.textMuted, size: 26),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              InkWell(
                onTap: isLocked ? null : () => _pickImageForAngle(angle, ImageSource.camera),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Icon(
                    Icons.camera_alt_outlined,
                    size: 17,
                    color: isLocked ? Colors.grey : AppColors.primaryTeal,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: isLocked ? null : () => _pickImageForAngle(angle, ImageSource.gallery),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Icon(
                    Icons.photo_library_outlined,
                    size: 17,
                    color: isLocked ? Colors.grey : AppColors.secondaryBlue,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDayDetailAndTasksCard(Map<String, dynamic> checkin, Map<String, dynamic> dayEntry) {
    final dayNum = int.tryParse('${checkin['day_number']}') ?? _selectedDayNumber;
    final checkinId = int.tryParse('${checkin['checkin_id']}') ?? 0;
    final isRowLocked = checkin['is_locked'] == true ||
        (dayNum == _currentDayNumber && (_isAfter19h || _isDemoLocked)) ||
        dayNum < _currentDayNumber;
    final tasks = (checkin['tasks_json'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final doneCount = int.tryParse('${checkin['completed_tasks_count'] ?? 0}') ?? 0;
    final totalCount = int.tryParse('${checkin['total_tasks_count'] ?? tasks.length}') ?? tasks.length;

    final frontUrl = checkin['front_image_url']?.toString();
    final leftUrl = checkin['left_image_url']?.toString();
    final rightUrl = checkin['right_image_url']?.toString();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Nhật ký Ngày $dayNum (${dayEntry['date'] ?? ''})',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isRowLocked ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isRowLocked ? Icons.lock : Icons.lock_open,
                      size: 12,
                      color: isRowLocked ? AppColors.dangerRed : AppColors.successGreen,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isRowLocked ? 'Đã chốt sổ' : 'Đang mở',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: isRowLocked ? AppColors.dangerRed : const Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Ảnh đã chụp trong ngày
          Row(
            children: [
              if (frontUrl != null && frontUrl.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: _buildNetworkOrAssetImage(frontUrl, size: 58),
                  ),
                ),
              if (leftUrl != null && leftUrl.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: _buildNetworkOrAssetImage(leftUrl, size: 58),
                  ),
                ),
              if (rightUrl != null && rightUrl.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: _buildNetworkOrAssetImage(rightUrl, size: 58),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Loại da: ${checkin['skin_type']}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textDark),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Mức mụn: ${checkin['acne_level']}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.dangerRed),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Chế độ: ${checkin['scan_mode'] == 'multiview' ? '3 góc độ' : '1 góc'} • $doneCount/$totalCount NV',
                      style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Nhận xét kế thừa từ AI
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primarySubtle,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.primaryTeal.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 15, color: AppColors.primaryTeal),
                    SizedBox(width: 5),
                    Text(
                      'Nhận xét tiến triển của AI (Đối chiếu ngày trước)',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  (checkin['ai_daily_evaluation'] ?? '').toString(),
                  style: const TextStyle(fontSize: 12, color: AppColors.textDark, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Danh sách nhiệm vụ có Checkbox
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Nhiệm vụ chăm sóc hôm nay',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
              ),
              Text(
                '$doneCount / $totalCount hoàn thành',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.primaryTeal),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...tasks.map((task) {
            final taskId = (task['id'] ?? '').toString();
            final title = (task['title'] ?? '').toString();
            final detail = (task['detail'] ?? '').toString();
            final isDone = task['done'] == true;

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: isDone ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDone ? AppColors.successGreen.withValues(alpha: 0.4) : AppColors.borderSubtle,
                ),
              ),
              child: CheckboxListTile(
                value: isDone,
                onChanged: isRowLocked
                    ? null
                    : (val) {
                        if (val != null && checkinId > 0) {
                          _toggleTask(checkinId, taskId, val);
                        }
                      },
                activeColor: AppColors.successGreen,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                title: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isRowLocked && !isDone ? AppColors.textMuted : AppColors.textDark,
                    decoration: isDone ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: detail.isNotEmpty
                    ? Text(
                        detail,
                        style: const TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.3),
                      )
                    : null,
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSelectedEmptyDayCard(Map<String, dynamic>? dayEntry) {
    final status = (dayEntry?['status'] ?? 'upcoming').toString();
    final dateStr = (dayEntry?['date'] ?? '').toString();
    final isMissed = status == 'missed';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isMissed ? AppColors.dangerRed.withValues(alpha: 0.4) : AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(
            isMissed ? Icons.event_busy : Icons.event_note,
            color: isMissed ? AppColors.dangerRed : AppColors.textMuted,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ngày $_selectedDayNumber ($dateStr)',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.textDark),
                ),
                const SizedBox(height: 3),
                Text(
                  isMissed
                      ? 'Ngày này đã bị bỏ lỡ (không điểm danh trước 19:00) — Tỷ lệ hoàn thành: 0%.'
                      : status == 'today_pending'
                          ? 'Hôm nay chưa điểm danh. Hãy chụp ảnh ở khung bên trên trước 19:00!'
                          : 'Ngày sắp tới trong lộ trình 30 ngày của bạn.',
                  style: TextStyle(
                    fontSize: 12,
                    color: isMissed ? AppColors.dangerRed : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ChallengeSummaryScreen extends StatelessWidget {
  final Map<String, dynamic> challenge;
  final Map<String, dynamic> summary;

  const ChallengeSummaryScreen({
    super.key,
    required this.challenge,
    required this.summary,
  });

  Widget _buildComparisonPhoto(String? rawUrl) {
    final resolved = ApiService.resolveImageUrl(rawUrl);
    if (resolved.isEmpty) {
      return const Center(
        child: Icon(Icons.face_outlined, size: 36, color: AppColors.textMuted),
      );
    }
    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return Image.network(
        resolved,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const Center(
          child: Icon(Icons.broken_image_outlined, size: 32, color: AppColors.textMuted),
        ),
      );
    }
    return Image.asset(
      resolved,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const Center(
        child: Icon(Icons.face_outlined, size: 36, color: AppColors.textMuted),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final checkedInDays = int.tryParse('${summary['checked_in_days'] ?? 0}') ?? 0;
    final attendanceRate = int.tryParse('${summary['attendance_rate'] ?? 0}') ?? 0;
    final taskRate = int.tryParse('${summary['task_completion_rate'] ?? 0}') ?? 0;
    final completedTasks = int.tryParse('${summary['completed_tasks'] ?? 0}') ?? 0;
    final totalTasks = int.tryParse('${summary['total_tasks'] ?? 0}') ?? 0;

    final comparison = summary['comparison'] is Map
        ? Map<String, dynamic>.from(summary['comparison'] as Map)
        : <String, dynamic>{};
    final day1 = comparison['day1'] is Map
        ? Map<String, dynamic>.from(comparison['day1'] as Map)
        : <String, dynamic>{};
    final latest = comparison['latest'] is Map
        ? Map<String, dynamic>.from(comparison['latest'] as Map)
        : <String, dynamic>{};
    final deltaText = (comparison['acne_delta_text'] ?? '').toString();

    final evaluation = (summary['ai_final_evaluation'] ?? '').toString();
    final maintenance = (summary['maintenance_routine'] as List? ?? [])
        .map((e) => e.toString())
        .toList();
    final timeline = (summary['timeline'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryTeal,
        elevation: 0,
        title: const Text(
          'Tổng Kết Lộ Trình 30 Ngày',
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thẻ chỉ số tuân thủ
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (challenge['title'] ?? 'Báo cáo tuân thủ 30 ngày').toString(),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                  ),
                  const SizedBox(height: 12),
                  _buildProgressBarRow(
                    'Tỷ lệ điểm danh ($checkedInDays/30 ngày)',
                    attendanceRate,
                    AppColors.primaryTeal,
                  ),
                  const SizedBox(height: 10),
                  _buildProgressBarRow(
                    'Tỷ lệ hoàn thành nhiệm vụ AI ($completedTasks/$totalTasks bước)',
                    taskRate,
                    AppColors.successGreen,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // So sánh Ngày 1 vs Ngày 30
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'So Sánh Ngày 1 vs Ngày Cuối Kỳ',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                  ),
                  if (deltaText.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primarySubtle,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        deltaText,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primaryTeal),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _buildCompareColumn('Ngày ${day1['day_number'] ?? 1}', day1, isAfter: false)),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(Icons.arrow_forward_rounded, color: AppColors.primaryTeal),
                      ),
                      Expanded(child: _buildCompareColumn('Ngày ${latest['day_number'] ?? 30}', latest, isAfter: true)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Biểu đồ thanh tiến độ theo ngày
            if (timeline.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Biểu Đồ Tiến Triển Mức Mụn & Tuân Thủ',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 92,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: timeline.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (context, idx) {
                          final item = timeline[idx];
                          final day = item['day_number'] ?? 0;
                          final acne = (item['acne_level'] ?? 'Level_0').toString();
                          final done = int.tryParse('${item['completed_tasks_count'] ?? 0}') ?? 0;
                          final total = int.tryParse('${item['total_tasks_count'] ?? 1}') ?? 1;
                          final ratio = total > 0 ? (done / total).clamp(0.15, 1.0) : 0.2;

                          Color barColor = AppColors.successGreen;
                          if (acne == 'Level_2') barColor = AppColors.dangerRed;
                          if (acne == 'Level_1') barColor = AppColors.warningOrange;

                          return Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                acne.replaceAll('Level_', 'L'),
                                style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: barColor),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                width: 18,
                                height: 52 * ratio,
                                decoration: BoxDecoration(
                                  color: barColor,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text('N$day', style: const TextStyle(fontSize: 9, color: AppColors.textMuted)),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),

            // Nhận xét tổng kết từ AI
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: const Border(left: BorderSide(color: AppColors.primaryTeal, width: 4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome, color: AppColors.primaryTeal, size: 18),
                      SizedBox(width: 6),
                      Text(
                        'Đánh Giá Sau Cùng Của AI',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    evaluation,
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textDark, height: 1.45),
                  ),
                  if (maintenance.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Khuyến nghị chu trình duy trì tiếp theo:',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.primaryTeal),
                    ),
                    const SizedBox(height: 6),
                    ...maintenance.map(
                      (step) => Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('• ', style: TextStyle(color: AppColors.primaryTeal, fontWeight: FontWeight.bold)),
                            Expanded(
                              child: Text(
                                step,
                                style: const TextStyle(fontSize: 12, color: AppColors.textDark, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBarRow(String label, int percent, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textDark)),
            ),
            Text('$percent%', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: (percent.clamp(0, 100)) / 100.0,
            minHeight: 8,
            backgroundColor: const Color(0xFFE2E8F0),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }

  Widget _buildCompareColumn(String title, Map<String, dynamic> info, {required bool isAfter}) {
    final frontUrl = info['front_image_url']?.toString();
    final skin = (info['skin_type'] ?? 'Normal').toString();
    final acne = (info['acne_level'] ?? 'Level_0').toString();

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isAfter ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isAfter ? AppColors.successGreen.withValues(alpha: 0.4) : AppColors.borderSubtle,
        ),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: isAfter ? const Color(0xFF15803D) : AppColors.textDark,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 92,
              width: double.infinity,
              child: _buildComparisonPhoto(frontUrl),
            ),
          ),
          const SizedBox(height: 6),
          Text('Loại da: $skin', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          Text(
            acne,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: isAfter ? AppColors.successGreen : AppColors.dangerRed,
            ),
          ),
        ],
      ),
    );
  }
}
