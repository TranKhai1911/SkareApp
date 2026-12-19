import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/app_state.dart';
import 'daily_checkin_screen.dart';
import 'product_detail_screen.dart';

class SkinAiScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onGoToCart;

  const SkinAiScreen({
    super.key,
    required this.onBack,
    required this.onGoToCart,
  });

  @override
  State<SkinAiScreen> createState() => _SkinAiScreenState();
}

class _SkinAiScreenState extends State<SkinAiScreen> with SingleTickerProviderStateMixin {
  final ImagePicker _picker = ImagePicker();
  final AppState _state = AppState.instance;

  static const String _defaultSkinType = 'Chưa phân tích (Bấm chụp hoặc tải ảnh lên)';
  static const String _defaultAcneLevel = 'Chưa phân tích';
  static const String _defaultSensitiveArea = 'Chưa phân tích';
  static const String _defaultConfidence = 'Sẵn sàng';
  static const List<String> _defaultProtocols = [
    'Chụp ảnh chính diện (hoặc quét chuyên sâu 3 góc) ở nơi đảm bảo đầy đủ ánh sáng.',
    'Hệ thống AI sẽ tự động cắt vùng mặt và phân tích loại da kèm mức độ mụn.',
    'Nhận gợi ý chăm sóc da mặt và gợi ý mỹ phẩm phù hợp ngay lập tức.',
  ];

  late final AnimationController _scanController;

  // Tab chế độ: 0 = Chụp nhanh (1 góc), 1 = Quét chuyên sâu (3 góc độ)
  int _selectedModeTab = 0;

  // Ảnh chế độ 1 góc
  String? _selectedImagePath;

  // Ảnh chế độ 3 góc độ
  String _activeMultiAngle = 'front'; // 'front' | 'left' | 'right'
  String? _frontMultiPath;
  String? _leftMultiPath;
  String? _rightMultiPath;

  bool isScanning = false;
  bool hasScannedOnce = false;
  bool _isSavingChallenge = false;

  String currentSkinType = _defaultSkinType;
  String currentAcneLevel = _defaultAcneLevel;
  String currentSensitiveArea = _defaultSensitiveArea;
  String currentConfidence = _defaultConfidence;
  List<String> currentProtocols = List<String>.from(_defaultProtocols);
  List<Product> _recommendedProducts = [];

  // Dữ liệu raw để hiển thị breakdown 3 góc & lưu sang lộ trình 30 ngày
  String _lastScanMode = 'single';
  String _rawSkinType = 'Normal';
  String _rawAcneLevel = 'Level_0';
  double _rawSkinConfidence = 0;
  double _rawAcneConfidence = 0;
  String? _serverFrontImageUrl;
  String? _serverLeftImageUrl;
  String? _serverRightImageUrl;
  Map<String, dynamic>? _angleBreakdown;

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void dispose() {
    _scanController.dispose();
    super.dispose();
  }

  void _resetAnalysisState() {
    setState(() {
      _selectedImagePath = null;
      _frontMultiPath = null;
      _leftMultiPath = null;
      _rightMultiPath = null;
      _activeMultiAngle = 'front';
      hasScannedOnce = false;
      currentSkinType = _defaultSkinType;
      currentAcneLevel = _defaultAcneLevel;
      currentSensitiveArea = _defaultSensitiveArea;
      currentConfidence = _defaultConfidence;
      currentProtocols = List<String>.from(_defaultProtocols);
      _recommendedProducts = [];
      _lastScanMode = 'single';
      _rawSkinType = 'Normal';
      _rawAcneLevel = 'Level_0';
      _rawSkinConfidence = 0;
      _rawAcneConfidence = 0;
      _serverFrontImageUrl = null;
      _serverLeftImageUrl = null;
      _serverRightImageUrl = null;
      _angleBreakdown = null;
    });
  }

  Future<void> _captureAndScan({required ImageSource source}) async {
    if (isScanning) return;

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
        _selectedImagePath = file.path;
      });
      await _runAiScanAnalysis(
        sourceLabel: source == ImageSource.camera ? 'Camera' : 'Thư viện',
        imagePath: file.path,
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      _showCameraUnavailableDialog(
        reason: e.message ?? 'Thiết bị không hỗ trợ hoặc chưa cấp quyền cho máy ảnh !!!',
      );
    } catch (_) {
      if (!mounted) return;
      _showCameraUnavailableDialog(
        reason: 'Không thể mở ${source == ImageSource.camera ? "Camera" : "Thư viện ảnh"} trên thiết bị này !!!',
      );
    }
  }

  Future<void> _pickMultiAngleImage({
    required String angle,
    required ImageSource source,
  }) async {
    if (isScanning) return;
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
        _activeMultiAngle = angle;
        if (angle == 'front') _frontMultiPath = file.path;
        if (angle == 'left') _leftMultiPath = file.path;
        if (angle == 'right') _rightMultiPath = file.path;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Không thể mở ${source == ImageSource.camera ? "Camera" : "Thư viện"} cho góc này. Bạn có thể bấm "Quét thử 3 góc mẫu" để demo!',
          ),
          backgroundColor: AppColors.warningOrange,
        ),
      );
    }
  }

  Future<String?> _prepareSampleAssetFile({String filename = 'skare_sample_face.jpg'}) async {
    try {
      final byteData = await rootBundle.load('assets/images/face_scan.jpg');
      final tempFile = File('${Directory.systemTemp.path}/$filename');
      await tempFile.writeAsBytes(byteData.buffer.asUint8List());
      return tempFile.path;
    } catch (_) {
      return null;
    }
  }

  Future<void> _runDemo3Angles() async {
    if (isScanning) return;
    final front = await _prepareSampleAssetFile(filename: 'skare_demo_front.jpg');
    final left = await _prepareSampleAssetFile(filename: 'skare_demo_left.jpg');
    final right = await _prepareSampleAssetFile(filename: 'skare_demo_right.jpg');
    if (front == null || left == null || right == null || !mounted) return;

    setState(() {
      _frontMultiPath = front;
      _leftMultiPath = left;
      _rightMultiPath = right;
      _activeMultiAngle = 'front';
    });

    await _runMultiviewAnalysis(sourceLabel: '3 góc mẫu');
  }

  void _showCameraUnavailableDialog({required String reason}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thông báo Camera AI', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Text(
          '$reason\n\nBạn có muốn chọn ảnh từ thư viện hoặc quét thử với ảnh mẫu hiện tại không?',
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _captureAndScan(source: ImageSource.gallery);
            },
            child: const Text('Chọn từ thư viện'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final samplePath = _selectedImagePath ?? await _prepareSampleAssetFile();
              if (samplePath != null) {
                await _runAiScanAnalysis(sourceLabel: 'Ảnh mẫu', imagePath: samplePath);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryTeal, foregroundColor: Colors.white),
            child: const Text('Quét thử AI'),
          ),
        ],
      ),
    );
  }

  String? _extractSkinTag(String rawSkin) {
    final s = rawSkin.toLowerCase();
    if (s.contains('oily') || s.contains('dầu')) return 'da dầu';
    if (s.contains('dry') || s.contains('khô')) return 'da khô';
    if (s.contains('normal') || s.contains('thường')) return 'da thường';
    return null;
  }

  String? _extractAcneTag(String rawAcne) {
    final match = RegExp(r'level[\s_]*(\d+)', caseSensitive: false).firstMatch(rawAcne);
    if (match != null) {
      return 'level ${match.group(1)}';
    }
    return null;
  }

  List<Product> _findMatchingProducts({
    required String keyword,
    required String skinTypeText,
    required String acneLevelText,
    int maxItems = 4,
  }) {
    if (_state.products.isEmpty) return [];

    final kw = keyword.toLowerCase().trim();
    final targetSkin = _extractSkinTag(skinTypeText);
    final targetAcne = _extractAcneTag(acneLevelText);

    final List<({Product product, int score})> scored = [];

    for (final p in _state.products) {
      if (p.stock <= 0) continue;

      int score = 0;

      // 1. Khớp cấp độ mụn (Level 0, Level 1, Level 2...)
      final prodAcneTags = p.suitableSkinTypes
          .map((t) => t.toLowerCase().trim())
          .where((t) => t.startsWith('level'))
          .toList();

      if (targetAcne != null) {
        if (prodAcneTags.isNotEmpty) {
          if (prodAcneTags.contains(targetAcne)) {
            score += 400;
          } else {
            score -= 350;
          }
        } else {
          score += 100;
        }
      }

      // 2. Khớp loại da (Da Dầu / Da Khô / Da Thường / Mọi Loại Da)
      final prodSkinTag = p.suitableSkinTypes.isNotEmpty
          ? p.suitableSkinTypes.first.toLowerCase().trim()
          : '';
      final fullText = '${p.name} ${p.description} ${p.category}'.toLowerCase();

      if (targetSkin != null) {
        if (prodSkinTag == targetSkin) {
          score += 250;
        } else if (prodSkinTag == 'mọi loại da') {
          score += 120;
          if (fullText.contains(targetSkin)) {
            score += 80;
          }
        } else {
          score -= 220;
        }
      }

      // 3. Cộng điểm nếu khớp từ khóa hoạt chất / công dụng từ AI
      if (kw.isNotEmpty && fullText.contains(kw)) {
        score += 70;
      }

      scored.add((product: p, score: score));
    }

    if (scored.isEmpty) return [];

    // Ưu tiên nhóm sản phẩm có điểm tương thích dương (>= 0)
    final validPool = scored.where((item) => item.score >= 0).toList();
    final candidates = validPool.isNotEmpty ? validPool : scored;

    candidates.sort((a, b) => b.score.compareTo(a.score));

    // Chọn tối đa [maxItems] sản phẩm, ưu tiên đa dạng danh mục để tạo thành chu trình chăm sóc hợp lý
    final List<Product> selected = [];
    final Set<String> usedCategories = {};

    for (final item in candidates) {
      if (selected.length >= maxItems) break;
      final catKey = item.product.category.trim().toLowerCase();
      if (!usedCategories.contains(catKey)) {
        selected.add(item.product);
        usedCategories.add(catKey);
      }
    }

    if (selected.length < maxItems) {
      for (final item in candidates) {
        if (selected.length >= maxItems) break;
        if (!selected.any((p) => p.id == item.product.id)) {
          selected.add(item.product);
        }
      }
    }

    return selected;
  }

  void _applyAnalysisResult(Map<String, dynamic> data, String sourceLabel) {
    final display = Map<String, dynamic>.from(data['display'] as Map? ?? {});
    final raw = Map<String, dynamic>.from(data['raw'] as Map? ?? {});
    final keyword = (display['product_keyword'] ?? 'dịu nhẹ').toString();
    final detectedSkin = (display['skin_type'] ?? '').toString();
    final detectedAcne = (display['acne_level'] ?? '').toString();

    final breakdown = data['angle_breakdown'] is Map
        ? Map<String, dynamic>.from(data['angle_breakdown'] as Map)
        : null;

    setState(() {
      isScanning = false;
      hasScannedOnce = true;
      currentSkinType = detectedSkin;
      currentAcneLevel = detectedAcne;
      currentSensitiveArea = (display['sensitive_area'] ?? '').toString();
      currentConfidence = (display['confidence'] ?? '95.0%').toString();
      currentProtocols = List<String>.from(display['protocols'] as List? ?? []);
      _recommendedProducts = _findMatchingProducts(
        keyword: keyword,
        skinTypeText: detectedSkin,
        acneLevelText: detectedAcne,
      );
      _lastScanMode = (data['scan_mode'] ?? 'single').toString();
      _rawSkinType = (raw['skin_type'] ?? 'Normal').toString();
      _rawAcneLevel = (raw['acne_level'] ?? 'Level_0').toString();
      _rawSkinConfidence = double.tryParse('${raw['skin_confidence'] ?? 0}') ?? 0;
      _rawAcneConfidence = double.tryParse('${raw['acne_confidence'] ?? 0}') ?? 0;
      _serverFrontImageUrl = (data['front_image_url'] ?? data['image_url'])?.toString();
      _serverLeftImageUrl = data['left_image_url']?.toString();
      _serverRightImageUrl = data['right_image_url']?.toString();
      _angleBreakdown = breakdown;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('AI ($sourceLabel): Hoàn thành phân tích và đề xuất ${_recommendedProducts.length} sản phẩm phù hợp!'),
        backgroundColor: AppColors.primaryTeal,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showErrorDialog(String errMsg) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chưa nhận diện được khuôn mặt', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Text(errMsg, style: const TextStyle(fontSize: 13, height: 1.4)),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryTeal, foregroundColor: Colors.white),
            child: const Text('Chụp / Chọn lại'),
          ),
        ],
      ),
    );
  }

  Future<void> _runAiScanAnalysis({required String sourceLabel, required String imagePath}) async {
    setState(() => isScanning = true);
    _scanController.repeat(reverse: true);

    final result = await ApiService.analyzeSkin(imagePath);

    if (!mounted) return;
    _scanController.stop();
    _scanController.reset();

    if (result['success'] == true && result['data'] != null) {
      _applyAnalysisResult(Map<String, dynamic>.from(result['data'] as Map), sourceLabel);
    } else {
      setState(() => isScanning = false);
      _showErrorDialog((result['message'] ?? 'Không thể nhận diện được khuôn mặt.').toString());
    }
  }

  Future<void> _runMultiviewAnalysis({String sourceLabel = '3 góc độ'}) async {
    final count = [_frontMultiPath, _leftMultiPath, _rightMultiPath]
        .where((p) => p != null && p.isNotEmpty)
        .length;
    if (_frontMultiPath == null && count < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chọn ít nhất ảnh Chính diện hoặc tối thiểu 2 góc ảnh!'),
          backgroundColor: AppColors.warningOrange,
        ),
      );
      return;
    }

    setState(() => isScanning = true);
    _scanController.repeat(reverse: true);

    final result = await ApiService.analyzeSkinMultiview(
      frontPath: _frontMultiPath,
      leftPath: _leftMultiPath,
      rightPath: _rightMultiPath,
    );

    if (!mounted) return;
    _scanController.stop();
    _scanController.reset();

    if (result['success'] == true && result['data'] != null) {
      _applyAnalysisResult(Map<String, dynamic>.from(result['data'] as Map), sourceLabel);
    } else {
      setState(() => isScanning = false);
      _showErrorDialog((result['message'] ?? 'Không thể phân tích đa góc.').toString());
    }
  }

  Future<void> _saveAndOpen30DayChallenge() async {
    if (_isSavingChallenge) return;
    final token = await ApiService.getToken();
    if (!mounted) return;

    if (token == null || token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng đăng nhập tài khoản để lưu và theo dõi lộ trình 30 ngày!'),
          backgroundColor: AppColors.warningOrange,
        ),
      );
      return;
    }

    setState(() => _isSavingChallenge = true);

    final res = await ApiService.startCheckinChallenge(
      initialSkinType: _rawSkinType,
      initialAcneLevel: _rawAcneLevel,
      initialFrontImage: _serverFrontImageUrl,
      initialLeftImage: _serverLeftImageUrl,
      initialRightImage: _serverRightImageUrl,
      scanMode: _lastScanMode,
      skinConfidence: _rawSkinConfidence,
      acneConfidence: _rawAcneConfidence,
      angleBreakdown: _angleBreakdown,
      sensitiveArea: currentSensitiveArea,
      createDay1: true,
    );

    if (!mounted) return;
    setState(() => _isSavingChallenge = false);

    if (res['success'] == true && res['data'] is Map) {
      final stateData = Map<String, dynamic>.from(res['data'] as Map);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Đã lưu kết quả vào lộ trình 30 ngày!').toString()),
          backgroundColor: AppColors.successGreen,
        ),
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DailyCheckinScreen(initialStateData: stateData),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] ?? 'Không thể tạo lộ trình 30 ngày').toString()),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  Widget _buildRecommendedImage(String rawUrl) {
    final resolved = ApiService.resolveImageUrl(rawUrl);
    if (resolved.isEmpty) {
      return const Icon(Icons.sanitizer, color: AppColors.primaryTeal);
    }
    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return Image.network(
        resolved,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Icon(Icons.sanitizer, color: AppColors.primaryTeal),
      );
    }
    return Image.asset(
      resolved,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const Icon(Icons.sanitizer, color: AppColors.primaryTeal),
    );
  }

  Widget _buildRecommendedProductCard(Product product, int stepNumber) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProductDetailScreen(
              product: product,
              onGoToCart: widget.onGoToCart,
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: 48,
                height: 48,
                padding: const EdgeInsets.all(3),
                color: Colors.white,
                child: _buildRecommendedImage(product.imageUrl),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: AppColors.primarySubtle,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Bước $stepNumber • ${product.category}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textDark,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${product.formattedPrice} • ${product.skinSummary}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton(
                  onPressed: product.stock > 0
                      ? () {
                          _state.addToCart(product);
                          widget.onGoToCart();
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryTeal,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade300,
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    minimumSize: const Size(62, 26),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                  ),
                  child: Text(
                    product.stock > 0 ? 'Mua Ngay' : 'Hết hàng',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 4),
                InkWell(
                  onTap: product.stock > 0
                      ? () {
                          _state.addToCart(product);
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Đã thêm "${product.name}" vào giỏ hàng!'),
                              backgroundColor: AppColors.primaryTeal,
                              duration: const Duration(seconds: 1),
                            ),
                          );
                        }
                      : null,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text(
                      '+ Thêm giỏ',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryTeal,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? get _currentPreviewPath {
    if (_selectedModeTab == 0) return _selectedImagePath;
    if (_activeMultiAngle == 'left') return _leftMultiPath;
    if (_activeMultiAngle == 'right') return _rightMultiPath;
    return _frontMultiPath;
  }

  String get _ovalGuidanceText {
    if (_selectedModeTab == 0) {
      return 'Giữ khuôn mặt thẳng trong khung oval';
    }
    switch (_activeMultiAngle) {
      case 'left':
        return 'Xoay mặt nhẹ sang TRÁI (~45°) để soi má trái';
      case 'right':
        return 'Xoay mặt nhẹ sang PHẢI (~45°) để soi má phải';
      default:
        return 'Nhìn THẲNG chính diện vào khung oval';
    }
  }

  @override
  Widget build(BuildContext context) {
    final previewPath = _currentPreviewPath;
    final bool hasCustomImage = previewPath != null && File(previewPath).existsSync();
    final bool hasAnyMulti = _frontMultiPath != null || _leftMultiPath != null || _rightMultiPath != null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryTeal,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: widget.onBack,
        ),
        title: const Text(
          'Kiểm tra da mặt & mức độ mụn với AI',
          style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined, color: Colors.white),
            tooltip: 'Mở Điểm danh 30 ngày',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DailyCheckinScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.play_circle_outline, color: Colors.white),
            tooltip: _selectedModeTab == 0
                ? 'Quét thử bằng ảnh mẫu hiện tại'
                : 'Quét thử 3 góc mẫu',
            onPressed: isScanning
                ? null
                : () async {
                    if (_selectedModeTab == 0) {
                      final targetPath = _selectedImagePath ?? await _prepareSampleAssetFile();
                      if (targetPath != null) {
                        await _runAiScanAnalysis(sourceLabel: 'Ảnh mẫu', imagePath: targetPath);
                      }
                    } else {
                      await _runDemo3Angles();
                    }
                  },
          ),
          if (hasCustomImage || hasAnyMulti || hasScannedOnce)
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              tooltip: 'Đặt lại kết quả quét',
              onPressed: isScanning ? null : _resetAnalysisState,
            ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // 2 TAB CHẾ ĐỘ SOI DA
            Container(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildModeTabButton(
                      index: 0,
                      icon: Icons.camera_front_rounded,
                      label: 'Chụp nhanh (1 góc)',
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _buildModeTabButton(
                      index: 1,
                      icon: Icons.view_in_ar_rounded,
                      label: 'Quét chuyên sâu (3 góc)',
                    ),
                  ),
                ],
              ),
            ),

            // CAMERA / CAPTURED PHOTO PREVIEW WITH YOLOv8 OVAL
            Container(
              margin: const EdgeInsets.all(12),
              height: 315,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 10, offset: const Offset(0, 4)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (hasCustomImage)
                      Positioned.fill(
                        child: Opacity(
                          opacity: 0.25,
                          child: Image.file(File(previewPath), fit: BoxFit.cover),
                        ),
                      ),
                    if (hasCustomImage)
                      Image.file(
                        File(previewPath),
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.contain,
                      )
                    else
                      Image.asset(
                        'assets/images/face_scan.jpg',
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(Icons.face, size: 100, color: Colors.white30),
                      ),

                    // YOLOv8 FACE TRACKING OVAL + HƯỚNG DẪN GÓC QUAY MẶT
                    Container(
                      width: 195,
                      height: 245,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(130),
                        border: Border.all(
                          color: isScanning ? AppColors.accentGold : AppColors.successGreen,
                          width: 2.2,
                        ),
                      ),
                      child: _selectedModeTab == 1
                          ? Stack(
                              alignment: Alignment.center,
                              children: [
                                if (_activeMultiAngle == 'left')
                                  const Positioned(
                                    left: 10,
                                    child: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.accentCyan, size: 28),
                                  ),
                                if (_activeMultiAngle == 'right')
                                  const Positioned(
                                    right: 10,
                                    child: Icon(Icons.arrow_forward_ios_rounded, color: AppColors.accentCyan, size: 28),
                                  ),
                              ],
                            )
                          : null,
                    ),

                    // ANIMATED SCANNING LASER LINE
                    if (isScanning)
                      AnimatedBuilder(
                        animation: _scanController,
                        builder: (context, _) {
                          final yOffset = (_scanController.value * 215) - 107;
                          return Transform.translate(
                            offset: Offset(0, yOffset),
                            child: Container(
                              width: 185,
                              height: 3,
                              decoration: BoxDecoration(
                                color: AppColors.accentCyan,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.accentCyan.withValues(alpha: 0.8),
                                    blurRadius: 8,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),

                    // TRACKING BADGE
                    Positioned(
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isScanning ? const Color(0xFFB45309) : const Color(0xFF15803D),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: isScanning ? AppColors.accentGold : const Color(0xFF4ADE80),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isScanning
                                  ? (_selectedModeTab == 1
                                      ? 'AI đang tiến hành xử lý & phân tích...'
                                      : 'AI đang tiến hành xử lý & phân tích...')
                                  : hasScannedOnce
                                      ? 'AI Đã Phân Tích Xong'
                                      : (_selectedModeTab == 1
                                          ? 'Chế độ Quét 3 góc độ'
                                          : 'AI Phân Tích Da Mặt & Mụn'),
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // HƯỚNG DẪN GÓC QUAY MẶT TRÊN OVAL
                    Positioned(
                      bottom: 10,
                      left: 16,
                      right: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _ovalGuidanceText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // KHU VỰC CHỤP THEO TỪNG TAB
            if (_selectedModeTab == 0)
              _buildSingleModeActions()
            else
              _buildMultiviewModeSection(),

            const SizedBox(height: 14),

            // DIAGNOSIS RESULT CARD
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: const Border(
                  left: BorderSide(color: AppColors.successGreen, width: 4),
                ),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.bar_chart_rounded, color: AppColors.primaryTeal, size: 18),
                          SizedBox(width: 6),
                          Text(
                            'Kết Quả Chẩn Đoán Của AI',
                            style: TextStyle(color: AppColors.primaryTeal, fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF15803D),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          hasScannedOnce ? 'Tin cậy $currentConfidence' : currentConfidence,
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildDiagRow('Loại da:', currentSkinType, isRed: hasScannedOnce),
                  _buildDiagRow('Cấp độ mụn:', currentAcneLevel),
                  _buildDiagRow('Vùng nhạy cảm:', currentSensitiveArea),

                  // BREAKDOWN TỪNG GÓC KHI QUÉT 3 GÓC
                  if (hasScannedOnce && _angleBreakdown != null && _angleBreakdown!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Divider(height: 1, color: AppColors.borderSubtle),
                    const SizedBox(height: 10),
                    const Text(
                      'Chi tiết phân tích từng góc chụp:',
                      style: TextStyle(color: AppColors.primaryTeal, fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    _buildAngleBreakdownGrid(),
                  ],

                  const SizedBox(height: 10),
                  const Divider(height: 1, color: AppColors.borderSubtle),
                  const SizedBox(height: 10),
                  const Text(
                    'Gợi ý chăm sóc đề xuất:',
                    style: TextStyle(color: AppColors.primaryTeal, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: currentProtocols.map((step) {
                      final colonIdx = step.indexOf(':');
                      final hasPrefix = colonIdx > 0 && colonIdx < 35;
                      final prefix = hasPrefix ? step.substring(0, colonIdx + 1) : '';
                      final body = hasPrefix ? step.substring(colonIdx + 1) : step;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '• ',
                              style: TextStyle(
                                color: AppColors.primaryTeal,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF475569),
                                    height: 1.38,
                                  ),
                                  children: [
                                    if (hasPrefix)
                                      TextSpan(
                                        text: prefix,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textDark,
                                        ),
                                      ),
                                    TextSpan(text: body),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),

                  // NÚT LƯU & THEO DÕI LỘ TRÌNH 30 NGÀY
                  if (hasScannedOnce) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isSavingChallenge ? null : _saveAndOpen30DayChallenge,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryDark,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: _isSavingChallenge
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.calendar_today_rounded, size: 17),
                        label: Text(
                          _isSavingChallenge
                              ? 'Đang khởi tạo lộ trình 30 ngày...'
                              : 'Lưu & Theo dõi lộ trình 30 ngày',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        hasScannedOnce && _recommendedProducts.isNotEmpty
                            ? 'Gợi ý chu trình phù hợp (${_recommendedProducts.length} sản phẩm):'
                            : 'Gợi ý sản phẩm phù hợp:',
                        style: const TextStyle(color: AppColors.primaryTeal, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                      if (hasScannedOnce && _recommendedProducts.length > 1)
                        GestureDetector(
                          onTap: () {
                            for (final p in _recommendedProducts) {
                              if (p.stock > 0) _state.addToCart(p);
                            }
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Đã thêm trọn bộ ${_recommendedProducts.length} sản phẩm vào giỏ hàng!'),
                                backgroundColor: AppColors.primaryTeal,
                                action: SnackBarAction(
                                  label: 'Xem giỏ',
                                  textColor: Colors.white,
                                  onPressed: widget.onGoToCart,
                                ),
                              ),
                            );
                          },
                          child: const Text(
                            'Thêm cả bộ',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFF97316),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!hasScannedOnce || _recommendedProducts.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.auto_awesome_outlined, size: 18, color: AppColors.textMuted),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Vui lòng chụp ảnh hoặc tải ảnh khuôn mặt lên để AI đề xuất sản phẩm phù hợp.',
                              style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Column(
                      children: List.generate(
                        _recommendedProducts.length,
                        (index) => _buildRecommendedProductCard(_recommendedProducts[index], index + 1),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildModeTabButton({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final isSelected = _selectedModeTab == index;
    return GestureDetector(
      onTap: isScanning ? null : () => setState(() => _selectedModeTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryTeal : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? Colors.white : AppColors.textMuted,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: isSelected ? Colors.white : AppColors.textDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSingleModeActions() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: isScanning ? null : () => _captureAndScan(source: ImageSource.camera),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentGold,
                foregroundColor: const Color(0xFF1E293B),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.camera_alt, size: 18),
              label: Text(
                isScanning ? 'Đang quét...' : 'Chụp & Quét AI',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: isScanning ? null : () => _captureAndScan(source: ImageSource.gallery),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1E293B),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.file_upload_outlined, size: 18),
              label: const Text(
                'Tải ảnh từ máy',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiviewModeSection() {
    final readyCount = [_frontMultiPath, _leftMultiPath, _rightMultiPath]
        .where((p) => p != null && p.isNotEmpty)
        .length;
    final canAnalyze = _frontMultiPath != null || readyCount >= 2;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildMultiAngleTile(
                  angle: 'front',
                  title: '1. Chính diện',
                  subtitle: 'Vùng chữ T',
                  path: _frontMultiPath,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMultiAngleTile(
                  angle: 'left',
                  title: '2. Góc Trái',
                  subtitle: 'Má trái',
                  path: _leftMultiPath,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMultiAngleTile(
                  angle: 'right',
                  title: '3. Góc Phải',
                  subtitle: 'Má phải',
                  path: _rightMultiPath,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: ElevatedButton.icon(
                  onPressed: (isScanning || !canAnalyze)
                      ? null
                      : () => _runMultiviewAnalysis(sourceLabel: '3 góc độ'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryTeal,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade300,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.auto_awesome, size: 17),
                  label: Text(
                    isScanning ? 'Đang quét 3 góc...' : 'Phân tích ($readyCount/3 góc)',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: isScanning ? null : _runDemo3Angles,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primaryDark,
                    side: const BorderSide(color: AppColors.primaryTeal),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                  label: const Text(
                    'Quét thử 3 góc mẫu',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMultiAngleTile({
    required String angle,
    required String title,
    required String subtitle,
    required String? path,
  }) {
    final isSelected = _activeMultiAngle == angle;
    final hasFile = path != null && File(path).existsSync();

    return GestureDetector(
      onTap: () => setState(() => _activeMultiAngle = angle),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? AppColors.primaryTeal
                : hasFile
                    ? AppColors.successGreen
                    : AppColors.borderSubtle,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: isSelected ? AppColors.primaryTeal : AppColors.textDark,
              ),
            ),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Container(
                height: 62,
                width: double.infinity,
                color: const Color(0xFFF1F5F9),
                child: hasFile
                    ? Image.file(File(path), fit: BoxFit.cover)
                    : Icon(
                        Icons.face_retouching_natural_outlined,
                        color: isSelected ? AppColors.primaryTeal : AppColors.textMuted,
                        size: 24,
                      ),
              ),
            ),
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                InkWell(
                  onTap: isScanning
                      ? null
                      : () => _pickMultiAngleImage(angle: angle, source: ImageSource.camera),
                  child: const Padding(
                    padding: EdgeInsets.all(3),
                    child: Icon(Icons.camera_alt_outlined, size: 16, color: AppColors.accentGold),
                  ),
                ),
                InkWell(
                  onTap: isScanning
                      ? null
                      : () => _pickMultiAngleImage(angle: angle, source: ImageSource.gallery),
                  child: const Padding(
                    padding: EdgeInsets.all(3),
                    child: Icon(Icons.photo_library_outlined, size: 16, color: AppColors.primaryTeal),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAngleBreakdownGrid() {
    final entries = <Widget>[];
    for (final ang in ['front', 'left', 'right']) {
      final rawItem = _angleBreakdown?[ang];
      if (rawItem is! Map) continue;
      final item = Map<String, dynamic>.from(rawItem);
      final angVi = (item['angle_vi'] ?? ang).toString();
      final skin = item['skin_type'] is Map ? Map<String, dynamic>.from(item['skin_type'] as Map) : {};
      final acne = item['acne_level'] is Map ? Map<String, dynamic>.from(item['acne_level'] as Map) : {};
      final cropMethod = (item['crop_method'] ?? '').toString();

      entries.add(
        Expanded(
          child: Container(
            margin: EdgeInsets.only(right: ang == 'right' ? 0 : 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  angVi,
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                ),
                const SizedBox(height: 3),
                Text(
                  '${skin['label'] ?? '-'} (${skin['confidence'] ?? 0}%)',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textDark),
                ),
                Text(
                  '${acne['label'] ?? '-'} (${acne['confidence'] ?? 0}%)',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFFDC2626)),
                ),
                if (cropMethod == 'center_crop_75')
                  const Text(
                    'Center Crop 75%',
                    style: TextStyle(fontSize: 8.5, color: AppColors.textMuted),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(children: entries);
  }

  Widget _buildDiagRow(String label, String value, {bool isRed = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isRed ? const Color(0xFFDC2626) : AppColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
