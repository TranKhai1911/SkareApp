import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../services/api_service.dart';

class SkinHistoryScreen extends StatefulWidget {
  const SkinHistoryScreen({super.key});

  @override
  State<SkinHistoryScreen> createState() => _SkinHistoryScreenState();
}

class _SkinHistoryScreenState extends State<SkinHistoryScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  List<JsonMap> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final res = await ApiService.getAiHistory();
    if (!mounted) return;

    if (res['success'] == true) {
      final items = (res['data'] as List<JsonMap>?) ?? [];
      setState(() {
        _history = items;
        _isLoading = false;
      });
    } else {
      setState(() {
        _errorMessage =
            res['message']?.toString() ?? 'Không thể tải lịch sử soi da.';
        _isLoading = false;
      });
    }
  }

  String _formatDate(String? rawIso) {
    if (rawIso == null || rawIso.isEmpty) return 'Không rõ thời gian';
    final dt = DateTime.tryParse(rawIso)?.toLocal();
    if (dt == null) return rawIso;
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
        '• ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _formatSkinType(String? raw) {
    final t = (raw ?? '').trim();
    switch (t.toLowerCase()) {
      case 'oily':
        return 'Da Dầu / Hỗn Hợp Thiên Dầu';
      case 'dry':
        return 'Da Khô / Thiếu Ẩm Bề Mặt';
      case 'normal':
        return 'Da Thường / Da Cân Bằng';
      case 'combination':
        return 'Da Hỗn Hợp';
      case 'sensitive':
        return 'Da Nhạy Cảm';
      default:
        return t.isEmpty ? 'Chưa xác định' : t;
    }
  }

  String _formatAcneLevel(String? raw) {
    final a = (raw ?? '').trim();
    switch (a.toLowerCase()) {
      case 'level_0':
      case 'level 0':
      case '0':
        return 'Level 0 (Không mụn viêm)';
      case 'level_1':
      case 'level 1':
      case '1':
        return 'Level 1 (Mụn cám / đầu đen)';
      case 'level_2':
      case 'level 2':
      case '2':
        return 'Level 2 (Mụn viêm / mụn mủ)';
      case 'level_3':
      case 'level 3':
      case '3':
        return 'Level 3 (Mụn nặng)';
      default:
        return a.isEmpty ? 'Chưa xác định' : a;
    }
  }

  Color _acneAccentColor(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'level_0':
      case 'level 0':
      case '0':
        return AppColors.successGreen;
      case 'level_1':
      case 'level 1':
      case '1':
        return const Color(0xFFD97706);
      default:
        return AppColors.dangerRed;
    }
  }

  Color _acneSoftBg(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'level_0':
      case 'level 0':
      case '0':
        return const Color(0xFFF0FDF4);
      case 'level_1':
      case 'level 1':
      case '1':
        return const Color(0xFFFFFBEB);
      default:
        return const Color(0xFFFEF2F2);
    }
  }

  String? _extractConfidenceLabel(String adviceText) {
    final skinMatch =
        RegExp(r'Nhận diện loại da đạt\s*([\d.]+)%').firstMatch(adviceText);
    final acneMatch =
        RegExp(r'mức độ mụn đạt\s*([\d.]+)%').firstMatch(adviceText);

    final skinVal = double.tryParse(skinMatch?.group(1) ?? '');
    final acneVal = double.tryParse(acneMatch?.group(1) ?? '');

    if (skinVal != null && acneVal != null) {
      return '${((skinVal + acneVal) / 2).toStringAsFixed(1)}%';
    }
    if (skinVal != null) return '${skinVal.toStringAsFixed(1)}%';
    if (acneVal != null) return '${acneVal.toStringAsFixed(1)}%';
    return null;
  }

  List<String> _extractProtocolLines(String adviceText) {
    final lines = adviceText
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];

    final startIdx = lines.first.contains('|') ? 1 : 0;
    return lines
        .sublist(startIdx)
        .map((e) => e.startsWith('- ') ? e.substring(2).trim() : e)
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Widget _buildScanThumbnail(String? rawUrl, {double size = 62}) {
    final resolved = ApiService.resolveImageUrl(rawUrl);
    if (resolved.isEmpty ||
        (!resolved.startsWith('http://') && !resolved.startsWith('https://'))) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: const Icon(
          Icons.face_retouching_natural,
          color: AppColors.primaryTeal,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        resolved,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: const Icon(
            Icons.image_not_supported_outlined,
            size: 20,
            color: AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  void _showDetailSheet(JsonMap record) {
    final skinRaw = record['skin_type']?.toString();
    final acneRaw = record['acne_level']?.toString();
    final scanMode = record['scan_mode']?.toString() ?? 'single';
    final adviceText = record['advice_text']?.toString() ?? '';
    final protocols = _extractProtocolLines(adviceText);
    final accent = _acneAccentColor(acneRaw);

    final imageEntries = <MapEntry<String, String?>>[
      MapEntry(
        scanMode == 'multiview' ? 'Chính diện' : 'Ảnh soi da',
        record['image_url']?.toString(),
      ),
      if (record['left_image_url'] != null &&
          record['left_image_url'].toString().trim().isNotEmpty)
        MapEntry('Góc trái', record['left_image_url']?.toString()),
      if (record['right_image_url'] != null &&
          record['right_image_url'].toString().trim().isNotEmpty)
        MapEntry('Góc phải', record['right_image_url']?.toString()),
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.82,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.fact_check_outlined,
                      color: AppColors.primaryTeal,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Chi tiết kết quả soi da',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            _formatDate(record['analyzed_at']?.toString()),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: imageEntries.map((entry) {
                          return Column(
                            children: [
                              _buildScanThumbnail(entry.value, size: 88),
                              const SizedBox(height: 4),
                              Text(
                                entry.key,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _acneSoftBg(acneRaw),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Loại da: ${_formatSkinType(skinRaw)}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Cấp độ mụn: ${_formatAcneLevel(acneRaw)}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (protocols.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        const Text(
                          'Phác đồ & khuyến nghị chăm sóc',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...protocols.map((line) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 5),
                                  child: Icon(
                                    Icons.circle,
                                    size: 6,
                                    color: AppColors.primaryTeal,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    line,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      height: 1.4,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryTeal,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Lịch Sử Phân Tích Da Mặt & Mụn Bằng AI',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
      ),
      body: RefreshIndicator(
        color: AppColors.primaryTeal,
        onRefresh: _loadHistory,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 180),
          Center(child: CircularProgressIndicator(color: AppColors.primaryTeal)),
        ],
      );
    }

    if (_errorMessage != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.error_outline, size: 46, color: AppColors.dangerRed),
          const SizedBox(height: 10),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13.5, color: AppColors.textDark),
          ),
          const SizedBox(height: 14),
          Center(
            child: ElevatedButton.icon(
              onPressed: _loadHistory,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Thử lại'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryTeal,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ],
      );
    }

    if (_history.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: const [
          SizedBox(height: 110),
          Icon(Icons.face_retouching_natural, size: 54, color: Colors.grey),
          SizedBox(height: 12),
          Text(
            'Chưa có lịch sử soi da nào',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 6),
          Text(
            'Sau khi quét da bằng AI, kết quả và phác đồ chăm sóc sẽ tự động lưu tại đây để bạn theo dõi tiến triển.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(14),
      itemCount: _history.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final record = _history[index];
        final isLatest = index == 0;
        final scanMode = record['scan_mode']?.toString() ?? 'single';
        final skinRaw = record['skin_type']?.toString();
        final acneRaw = record['acne_level']?.toString();
        final adviceText = record['advice_text']?.toString() ?? '';
        final confidence = _extractConfidenceLabel(adviceText);
        final protocols = _extractProtocolLines(adviceText);
        final summaryNote = protocols.isNotEmpty
            ? protocols.first
            : 'Nhấn để xem chi tiết kết quả phân tích.';
        final accent = _acneAccentColor(acneRaw);

        // Dùng Material + clipBehavior thay vì đặt Border không đều cùng borderRadius trong BoxDecoration
        return Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppColors.borderSubtle),
          ),
          child: InkWell(
            onTap: () => _showDetailSheet(record),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: accent, width: 4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _formatDate(record['analyzed_at']?.toString()),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                                color: AppColors.primaryTeal,
                              ),
                            ),
                            if (isLatest)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE0F2FE),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'Mới nhất',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0369A1),
                                  ),
                                ),
                              ),
                            if (scanMode == 'multiview')
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEDE9FE),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  '3 góc',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF6D28D9),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (confidence != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF15803D),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Tin cậy $confidence',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildScanThumbnail(record['image_url']?.toString()),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Loại da: ${_formatSkinType(skinRaw)}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Cấp độ mụn: ${_formatAcneLevel(acneRaw)}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              summaryNote,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}