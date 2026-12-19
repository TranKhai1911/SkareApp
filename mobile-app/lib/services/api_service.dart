import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

typedef JsonMap = Map<String, dynamic>;
typedef HeaderMap = Map<String, String>;

class ApiService {
  static const String baseUrl = 'http://localhost:1911/api';

  static String get serverOrigin => baseUrl.replaceFirst(RegExp(r'/api/?$'), '');

  static String resolveImageUrl(String? rawUrl) {
    var url = (rawUrl ?? '').trim().replaceAll('\\', '/');
    if (url.isEmpty) return '';

    final uploadsIdx = url.toLowerCase().indexOf('/uploads/');
    if (uploadsIdx != -1 && !url.startsWith('http')) {
      url = url.substring(uploadsIdx);
    }

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url.replaceFirst('://localhost:', '://127.0.0.1:');
    }

    if (url.startsWith('assets/')) {
      return url;
    }

    final normalized = url.startsWith('/') ? url : '/$url';
    final origin = serverOrigin.replaceFirst('://localhost:', '://127.0.0.1:');
    return '$origin$normalized';
  }

  // Lưu token và thông tin người dùng sau khi đăng nhập thành công !!!
  static Future<void> saveAuthData(String token, JsonMap? user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jwt_token', token);
    if (user != null) {
      await prefs.setString('user_data', jsonEncode(user));
    }
  }

  // Lấy token người dùng hiện tại !!!
  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  // Lấy thông tin người dùng đang đăng nhập !!!
  static Future<JsonMap?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('user_data');
    if (raw == null) return null;
    return jsonDecode(raw) as JsonMap;
  }

  // Đồng bộ thông tin người dùng mới nhất từ máy chủ
  static Future<JsonMap?> fetchMe() async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) return null;

      final response = await http.get(
        Uri.parse('$baseUrl/auth/me'),
        headers: await getAuthHeaders(),
      );

      if (response.statusCode == 200) {
        final user = jsonDecode(response.body) as JsonMap;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_data', jsonEncode(user));
        return user;
      }
    } catch (_) {}
    return null;
  }

  // Xóa dữ liệu khi đăng xuất tài khoản !!!
  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
    await prefs.remove('user_data');
  }

  // Header chuẩn có đính kèm Bearer Token cho các API cần phải xác thực !!!
  static Future<HeaderMap> getAuthHeaders() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  // API chức năng đăng nhập !!!
  static Future<JsonMap> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'password': password,
      }),
    );

    final data = jsonDecode(response.body) as JsonMap;

    if (response.statusCode == 200 || response.statusCode == 201) {
      final payload = data['data'] is JsonMap ? data['data'] as JsonMap : data;
      final token = payload['token'] ?? payload['accessToken'] ?? '';
      final user = payload['user'] as JsonMap?;

      if (token.toString().isNotEmpty) {
        await saveAuthData(token.toString(), user);
      }
      return {'success': true, 'data': payload};
    } else {
      return {
        'success': false,
        'message': data['message'] ?? data['error'] ?? 'Đăng nhập thất bại (${response.statusCode}) !!!',
      };
    }
  }

  // API chức năng đăng nhập bằng tài khoản Google !!!
  static Future<JsonMap> loginWithGoogle(String idToken) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/google'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'id_token': idToken}),
    );

    final data = jsonDecode(response.body) as JsonMap;

    if (response.statusCode == 200 || response.statusCode == 201) {
      final payload = data['data'] is JsonMap ? data['data'] as JsonMap : data;
      final token = payload['token'] ?? payload['accessToken'] ?? '';
      final user = payload['user'] as JsonMap?;

      if (token.toString().isNotEmpty) {
        await saveAuthData(token.toString(), user);
      }
      return {'success': true, 'data': payload};
    } else {
      return {
        'success': false,
        'message': data['message'] ?? data['error'] ?? 'Đăng nhập Google thất bại (${response.statusCode}) !!!',
      };
    }
  }

  // API chức năng đăng ký !!!
  static Future<JsonMap> register({
    required String fullName,
    required String email,
    required String password,
    String? phone,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'full_name': fullName.trim(),
        'email': email.trim(),
        'password': password,
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      }),
    );

    final data = jsonDecode(response.body) as JsonMap;

    if (response.statusCode == 201 || response.statusCode == 200) {
      return {
        'success': true,
        'message': data['message'] ?? 'Đăng ký tài khoản thành công !!!',
        'data': data,
      };
    } else {
      return {
        'success': false,
        'message': data['message'] ?? data['error'] ?? 'Đăng ký thất bại (${response.statusCode}) !!!',
      };
    }
  }

  // API chức năng gửi mã OTP quên mật khẩu !!!
  static Future<JsonMap> forgotPassword(String email) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/forgot-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email.trim()}),
    );

    final data = jsonDecode(response.body) as JsonMap;

    if (response.statusCode == 200) {
      return {
        'success': true,
        'message': data['message'] ?? 'Đã gửi mã xác nhận tới email của quý khách !!!',
      };
    } else {
      return {
        'success': false,
        'message': data['message'] ?? 'Không thể gửi mã xác nhận (${response.statusCode}) !!!',
      };
    }
  }

  // API chức năng xác nhận OTP và đặt lại mật khẩu mới !!!
  static Future<JsonMap> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/reset-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'otp': otp.trim(),
        'new_password': newPassword,
      }),
    );

    final data = jsonDecode(response.body) as JsonMap;

    if (response.statusCode == 200) {
      return {
        'success': true,
        'message': data['message'] ?? 'Đặt lại mật khẩu thành công !!!',
      };
    } else {
      return {
        'success': false,
        'message': data['message'] ?? 'Đặt lại mật khẩu thất bại (${response.statusCode}) !!!',
      };
    }
  }

  // API chức năng lấy danh sách địa chỉ giao hàng của người dùng
  static Future<List<JsonMap>> getAddresses() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');
    if (token == null || token.isEmpty) return [];

    final response = await http.get(
      Uri.parse('$baseUrl/addresses'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [];
  }

  // API chức năng thêm địa chỉ giao hàng mới
  static Future<JsonMap> addAddress({
    required String province,
    required String district,
    required String ward,
    required String streetAddress,
    required String addressType,
    required bool isDefault,
    String? recipientName,
    String? recipientPhone,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');

    final response = await http.post(
      Uri.parse('$baseUrl/addresses'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${token ?? ''}',
      },
      body: jsonEncode({
        'recipient_name': recipientName,
        'recipient_phone': recipientPhone,
        'province': province,
        'district': district,
        'ward': ward,
        'street_address': streetAddress,
        'address_type': addressType,
        'is_default': isDefault,
      }),
    );

    final data = jsonDecode(response.body) as JsonMap;
    return {
      'success': response.statusCode == 201,
      'message': data['message'] ?? (response.statusCode == 201 ? 'Đã lưu địa chỉ !!!' : 'Lỗi lưu địa chỉ !!!'),
      'address': data['address'],
    };
  }

  // API chức năng đặt địa chỉ làm mặc định
  static Future<bool> setDefaultAddress(int addressId) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');

    final response = await http.put(
      Uri.parse('$baseUrl/addresses/$addressId/default'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${token ?? ''}',
      },
    );
    return response.statusCode == 200;
  }

  // API chức năng xóa địa chỉ giao hàng
  static Future<bool> deleteAddress(int addressId) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');

    final response = await http.delete(
      Uri.parse('$baseUrl/addresses/$addressId'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${token ?? ''}',
      },
    );
    return response.statusCode == 200;
  }

  // API chức năng gửi ảnh khuôn mặt lên Backend sau đó gửi sang Python YOLOv8 để bắt đầu phân tích da mặt
  static Future<JsonMap> analyzeSkin(String imagePath, {String angle = 'front'}) async {
    try {
      final token = await getToken();
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/ai/analyze'),
      );

      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      request.fields['angle'] = angle;
      request.files.add(
        await http.MultipartFile.fromPath('image', imagePath),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );
      final response = await http.Response.fromStream(streamedResponse);
      final data = jsonDecode(response.body) as JsonMap;

      if (response.statusCode == 200 && data['success'] == true) {
        return {
          'success': true,
          'message': data['message'] ?? 'AI đã hoàn thành phân tích ảnh chụp !!!',
          'data': data['data'],
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Không thể phân tích ảnh (${response.statusCode})',
        };
      }
    } on TimeoutException {
      return {
        'success': false,
        'message': 'Quá thời gian xử lý AI (Timeout). Vui lòng thử lại !!!',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối tới máy chủ AI: $e',
      };
    }
  }

  // API quét da chuyên sâu 3 góc độ (Chính diện - Góc Trái - Góc Phải)
  static Future<JsonMap> analyzeSkinMultiview({
    String? frontPath,
    String? leftPath,
    String? rightPath,
  }) async {
    try {
      final token = await getToken();
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/ai/analyze-multiview'),
      );

      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      if (frontPath != null && frontPath.isNotEmpty) {
        request.files.add(await http.MultipartFile.fromPath('front', frontPath));
      }
      if (leftPath != null && leftPath.isNotEmpty) {
        request.files.add(await http.MultipartFile.fromPath('left', leftPath));
      }
      if (rightPath != null && rightPath.isNotEmpty) {
        request.files.add(await http.MultipartFile.fromPath('right', rightPath));
      }

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 45),
      );
      final response = await http.Response.fromStream(streamedResponse);
      final data = jsonDecode(response.body) as JsonMap;

      if (response.statusCode == 200 && data['success'] == true) {
        return {
          'success': true,
          'message': data['message'] ?? 'AI đã hoàn tất phân tích 3 góc độ !!!',
          'data': data['data'],
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Không thể phân tích đa góc (${response.statusCode})',
        };
      }
    } on TimeoutException {
      return {
        'success': false,
        'message': 'Quá thời gian xử lý AI 3 góc (Timeout). Vui lòng thử lại !!!',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối tới máy chủ AI: $e',
      };
    }
  }

  // API lấy danh sách tất cả danh mục sản phẩm thật từ PostgreSQL
  static Future<List<JsonMap>> getCategories() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/products/categories/all'),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [];
  }

  // API chức năng lấy danh sách sản phẩm thật từ Database (có hỗ trợ lọc theo loại da, mức mụn, danh mục, từ khóa)
  static Future<List<Product>> getProducts({
    String? skinType,
    String? acneLevel,
    int? categoryId,
    String? search,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (skinType != null && skinType.isNotEmpty) queryParams['skin_type'] = skinType;
      if (acneLevel != null && acneLevel.isNotEmpty) queryParams['acne_level'] = acneLevel;
      if (categoryId != null) queryParams['category_id'] = categoryId.toString();
      if (search != null && search.isNotEmpty) queryParams['search'] = search;

      final uri = Uri.parse('$baseUrl/products').replace(
        queryParameters: queryParams.isEmpty ? null : queryParams,
      );

      final response = await http.get(
        uri,
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        return list
            .map((e) => Product.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  // API chức năng đổi mật khẩu khi người dùng đang trong phiên đăng nhập !!!
  static Future<JsonMap> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final headers = await getAuthHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/auth/change-password'),
        headers: headers,
        body: jsonEncode({
          'current_password': currentPassword,
          'new_password': newPassword,
        }),
      );

      final data = jsonDecode(response.body) as JsonMap;

      if (response.statusCode == 200) {
        return {
          'success': true,
          'message': data['message'] ?? 'Đổi mật khẩu thành công !!!',
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Đổi mật khẩu thất bại (${response.statusCode}) !!!',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối tới máy chủ: $e',
      };
    }
  }

  // API tải ảnh đại diện lên máy chủ
  static Future<JsonMap> uploadAvatar(XFile imageFile) async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) {
        return {
          'success': false,
          'message': 'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại !!!',
        };
      }

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/upload/avatar'),
      );
      request.headers['Authorization'] = 'Bearer $token';

      final bytes = await imageFile.readAsBytes();
      final filename = imageFile.name.isNotEmpty ? imageFile.name : 'avatar.jpg';
      request.files.add(
        http.MultipartFile.fromBytes('image', bytes, filename: filename),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );
      final response = await http.Response.fromStream(streamedResponse);
      final data = jsonDecode(response.body) as JsonMap;

      if (response.statusCode == 201 || response.statusCode == 200) {
        return {
          'success': true,
          'message': data['message'] ?? 'Tải ảnh đại diện lên thành công !!!',
          'image_url': data['image_url'],
        };
      }

      return {
        'success': false,
        'message': data['message'] ?? 'Tải ảnh đại diện thất bại (${response.statusCode}) !!!',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi tải ảnh đại diện lên máy chủ: $e',
      };
    }
  }

  // API chức năng cập nhật thông tin cá nhân (Họ tên, Số điện thoại, Avatar) !!!
  static Future<JsonMap> updateProfile({
    required String fullName,
    String? phone,
    String? avatar,
    bool updateAvatar = false,
  }) async {
    try {
      final headers = await getAuthHeaders();
      final bodyMap = <String, dynamic>{
        'full_name': fullName.trim(),
        'phone': (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null,
      };
      if (updateAvatar) {
        bodyMap['avatar'] =
            (avatar != null && avatar.trim().isNotEmpty) ? avatar.trim() : null;
      }

      final response = await http.put(
        Uri.parse('$baseUrl/auth/profile'),
        headers: headers,
        body: jsonEncode(bodyMap),
      );

      final data = jsonDecode(response.body) as JsonMap;

      if (response.statusCode == 200) {
        final updatedUser = data['user'] as JsonMap?;
        if (updatedUser != null) {
          final prefs = await SharedPreferences.getInstance();
          final existingRaw = prefs.getString('user_data');
          final mergedUser = <String, dynamic>{
            if (existingRaw != null) ...jsonDecode(existingRaw) as JsonMap,
            ...updatedUser,
          };
          await prefs.setString('user_data', jsonEncode(mergedUser));
        }
        return {
          'success': true,
          'message': data['message'] ?? 'Cập nhật thông tin cá nhân thành công !!!',
          'user': updatedUser,
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Cập nhật thất bại (${response.statusCode}) !!!',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối tới máy chủ: $e',
      };
    }
  }

  // API Lấy danh sách mã giảm giá khả dụng theo tạm tính
  static Future<List<JsonMap>> getAvailableVouchers({required int subtotal}) async {
    try {
      final headers = await getAuthHeaders();
      final uri = Uri.parse('$baseUrl/vouchers/available').replace(
        queryParameters: {'subtotal': subtotal.toString()},
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as JsonMap;
        final list = data['vouchers'] as List<dynamic>? ?? [];
        return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [];
  }

  // Kiểm tra & tính tiền giảm giá từ máy chủ
  static Future<JsonMap> validateVoucher({
    required String code,
    required List<JsonMap> items,
  }) async {
    try {
      final headers = await getAuthHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/vouchers/validate'),
            headers: headers,
            body: jsonEncode({
              'code': code.trim().toUpperCase(),
              'items': items,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as JsonMap;
      if (response.statusCode == 200 && data['success'] == true) {
        return {
          'success': true,
          'message': data['message'] ?? 'Áp dụng mã thành công!',
          'voucher': data['voucher'],
          'subtotal': data['subtotal'],
          'discount_amount': data['discount_amount'],
          'final_total': data['final_total'],
        };
      }
      return {
        'success': false,
        'message': data['message'] ?? 'Mã giảm giá không hợp lệ (${response.statusCode})',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối khi kiểm tra mã giảm giá: $e',
      };
    }
  }

  // API chức năng đặt hàng (máy chủ tự tính tiền & xác thực voucher)
  static Future<JsonMap> createOrder({
    required List<JsonMap> items,
    required String address,
    required String paymentMethod,
    String paymentStatus = 'UNPAID',
    String? voucherCode,
    String? note,
  }) async {
    final headers = await getAuthHeaders();
    final bodyMap = <String, dynamic>{
      'items': items,
      'address': address,
      'payment_method': paymentMethod,
      'payment_status': paymentStatus,
      if (voucherCode != null && voucherCode.trim().isNotEmpty)
        'voucher_code': voucherCode.trim().toUpperCase(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    };

    final response = await http.post(
      Uri.parse('$baseUrl/orders'),
      headers: headers,
      body: jsonEncode(bodyMap),
    );

    final data = jsonDecode(response.body) as JsonMap;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data;
    }
    throw Exception(data['message'] ?? 'Không thể tạo đơn hàng.');
  }

  // API chức năng lấy danh sách lịch sử đơn hàng của người dùng từ Database
  static Future<List<JsonMap>> getOrders() async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) return [];

      final response = await http.get(
        Uri.parse('$baseUrl/orders'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [];
  }

  // API chức năng hủy đơn hàng & hoàn trả tồn kho
  static Future<JsonMap> cancelOrder(int orderId, String cancelReason) async {
    try {
      final headers = await getAuthHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/orders/$orderId/cancel'),
        headers: headers,
        body: jsonEncode({'cancel_reason': cancelReason}),
      );
      final data = jsonDecode(response.body) as JsonMap;
      return {
        'success': response.statusCode == 200,
        'message': data['message'] ?? 'Lỗi hủy đơn hàng',
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi kết nối: $e'};
    }
  }

  // API lấy cấu hình ngân hàng SePay từ Backend
  static Future<JsonMap?> getSepayConfig() async {
    try {
      final headers = await getAuthHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/orders/sepay-config'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as JsonMap;
      }
    } catch (_) {}
    return null;
  }

  // API chức năng kiểm tra chi tiết trạng thái thanh toán VietQR/SePay của đơn hàng
  static Future<JsonMap?> getOrderPaymentDetail(int orderId) async {
    try {
      final headers = await getAuthHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/orders/$orderId/payment-status'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as JsonMap;
      }
    } catch (_) {}
    return null;
  }

  // API chức năng kiểm tra trạng thái thanh toán VietQR của đơn hàng
  static Future<String> checkOrderPaymentStatus(int orderId) async {
    final detail = await getOrderPaymentDetail(orderId);
    return detail?['payment_status']?.toString() ?? 'UNPAID';
  }

  // ==================== LỘ TRÌNH & ĐIỂM DANH 30 NGÀY ====================

  static Future<JsonMap> getCurrentCheckin() async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) {
        return {
          'success': false,
          'statusCode': 401,
          'message': 'Vui lòng đăng nhập để sử dụng lộ trình chăm sóc da 30 ngày !!!',
        };
      }
      final response = await http
          .get(
            Uri.parse('$baseUrl/checkin/current'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as JsonMap;
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'statusCode': response.statusCode,
        'message': data['message'] ?? '',
        'data': data['data'],
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Không thể tải dữ liệu lộ trình 30 ngày: $e',
      };
    }
  }

  static Future<JsonMap> startCheckinChallenge({
    String? title,
    required String initialSkinType,
    required String initialAcneLevel,
    String? initialFrontImage,
    String? initialLeftImage,
    String? initialRightImage,
    String scanMode = 'single',
    double skinConfidence = 0,
    double acneConfidence = 0,
    Map<String, dynamic>? angleBreakdown,
    String? sensitiveArea,
    bool createDay1 = true,
  }) async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) {
        return {
          'success': false,
          'statusCode': 401,
          'message': 'Vui lòng đăng nhập để lưu lộ trình 30 ngày !!!',
        };
      }
      final response = await http
          .post(
            Uri.parse('$baseUrl/checkin/start'),
            headers: await getAuthHeaders(),
            body: jsonEncode({
              if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
              'initial_skin_type': initialSkinType,
              'initial_acne_level': initialAcneLevel,
              'initial_front_image': initialFrontImage,
              'initial_left_image': initialLeftImage,
              'initial_right_image': initialRightImage,
              'scan_mode': scanMode,
              'skin_confidence': skinConfidence,
              'acne_confidence': acneConfidence,
              'angle_breakdown': angleBreakdown,
              'sensitive_area': sensitiveArea,
              'create_day1': createDay1,
            }),
          )
          .timeout(const Duration(seconds: 25));
      final data = jsonDecode(response.body) as JsonMap;
      return {
        'success': (response.statusCode == 201 || response.statusCode == 200) &&
            data['success'] == true,
        'statusCode': response.statusCode,
        'message': data['message'] ?? '',
        'data': data['data'],
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Không thể khởi tạo lộ trình 30 ngày: $e',
      };
    }
  }

  static Future<JsonMap> submitDailyCheckin({
    String? frontPath,
    String? leftPath,
    String? rightPath,
    String scanMode = 'single',
  }) async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) {
        return {
          'success': false,
          'statusCode': 401,
          'message': 'Vui lòng đăng nhập để điểm danh !!!',
        };
      }
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/checkin/daily'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      request.fields['scan_mode'] = scanMode;

      if (frontPath != null && frontPath.isNotEmpty) {
        request.files.add(await http.MultipartFile.fromPath('front', frontPath));
      }
      if (leftPath != null && leftPath.isNotEmpty) {
        request.files.add(await http.MultipartFile.fromPath('left', leftPath));
      }
      if (rightPath != null && rightPath.isNotEmpty) {
        request.files.add(await http.MultipartFile.fromPath('right', rightPath));
      }

      final streamed = await request.send().timeout(const Duration(seconds: 45));
      final response = await http.Response.fromStream(streamed);
      final data = jsonDecode(response.body) as JsonMap;

      return {
        'success': (response.statusCode == 201 || response.statusCode == 200) &&
            data['success'] == true,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Điểm danh thất bại (${response.statusCode})',
        'data': data['data'],
      };
    } on TimeoutException {
      return {
        'success': false,
        'message': 'Quá thời gian xử lý điểm danh AI. Vui lòng thử lại !!!',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối điểm danh: $e',
      };
    }
  }

  static Future<JsonMap> updateCheckinTask({
    required int checkinId,
    required String taskId,
    required bool done,
  }) async {
    try {
      final response = await http
          .patch(
            Uri.parse('$baseUrl/checkin/tasks/$checkinId'),
            headers: await getAuthHeaders(),
            body: jsonEncode({'task_id': taskId, 'done': done}),
          )
          .timeout(const Duration(seconds: 15));
      final data = jsonDecode(response.body) as JsonMap;
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể cập nhật nhiệm vụ',
        'data': data['data'],
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi cập nhật nhiệm vụ: $e',
      };
    }
  }

  static Future<JsonMap> getCheckinSummary({int? challengeId}) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/checkin/summary'),
            headers: await getAuthHeaders(),
            body: jsonEncode({
              'challenge_id': ?challengeId,
            }),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(response.body) as JsonMap;
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể tổng hợp báo cáo 30 ngày',
        'data': data['data'],
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi tổng hợp báo cáo 30 ngày: $e',
      };
    }
  }

  static Future<JsonMap> demoLock19h() async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/checkin/demo-lock-19h'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      final data = jsonDecode(response.body) as JsonMap;
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể giả lập chốt sổ 19:00',
        'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi demo chốt sổ 19:00: $e'};
    }
  }

  static Future<JsonMap> demoSeed30Days() async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/checkin/demo-seed-30days'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 25));
      final data = jsonDecode(response.body) as JsonMap;
      return {
        'success': (response.statusCode == 201 || response.statusCode == 200) &&
            data['success'] == true,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể nạp dữ liệu demo 30 ngày',
        'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi demo nạp 30 ngày: $e'};
    }
  }

  // Kiểm tra phiên đăng nhập đã lưu khi mở lại ứng dụng
  static Future<bool> verifySavedSession() async {
    final token = await getToken();
    if (token == null || token.isEmpty) return false;

    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/auth/me'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final user = jsonDecode(response.body) as JsonMap;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_data', jsonEncode(user));
        return true;
      }

      // Chỉ xóa phiên khi máy chủ xác nhận token hỏng/hết hạn hoặc tài khoản không tồn tại
      if (response.statusCode == 401 ||
          response.statusCode == 403 ||
          response.statusCode == 404) {
        await logout();
        return false;
      }

      // Lỗi server 5xx tạm thời -> giữ lại phiên đã lưu trên máy
      return true;
    } catch (_) {
      // Mất mạng hoặc server chưa kịp bật -> giữ phiên tạm, không văng ra Login oan
      return true;
    }
  }

  // API xác nhận khách hàng đã nhận được hàng
  static Future<JsonMap> confirmOrderReceived(int orderId) async {
    try {
      final headers = await getAuthHeaders();
      final response = await http
          .put(
            Uri.parse('$baseUrl/orders/$orderId/confirm-received'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 15));
      final data = jsonDecode(response.body) as JsonMap;
      return {
        'success': response.statusCode == 200,
        'message': data['message'] ?? 'Không thể xác nhận đã nhận hàng !!!',
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi kết nối: $e'};
    }
  }

  // API lấy lịch sử phân tích da AI của người dùng hiện tại
  static Future<JsonMap> getAiHistory() async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) {
        return {
          'success': false,
          'statusCode': 401,
          'message': 'Vui lòng đăng nhập để xem lịch sử phân tích da & mụn !!!',
          'data': <JsonMap>[],
        };
      }

      final response = await http
          .get(
            Uri.parse('$baseUrl/ai/history'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as JsonMap;
      if (response.statusCode == 200 && data['success'] == true) {
        final rawList = data['data'] as List<dynamic>? ?? [];
        return {
          'success': true,
          'statusCode': 200,
          'data': rawList
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList(),
        };
      }

      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể tải lịch sử phân tích da & mụn (${response.statusCode}) !!!',
        'data': <JsonMap>[],
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối khi tải lịch sử phân tích da & mụn: $e',
        'data': <JsonMap>[],
      };
    }
  }

  // Lấy giỏ hàng từ database
  static Future<JsonMap> getCart() async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) {
        return {'success': false, 'statusCode': 401, 'items': <JsonMap>[]};
      }

      final response = await http
          .get(
            Uri.parse('$baseUrl/cart'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as JsonMap;
      if (response.statusCode == 200 && data['success'] == true) {
        final rawItems = data['items'] as List<dynamic>? ?? [];
        return {
          'success': true,
          'statusCode': 200,
          'items': rawItems.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
          'total_quantity': data['total_quantity'] ?? 0,
          'subtotal': data['subtotal'] ?? 0,
        };
      }

      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể tải giỏ hàng (${response.statusCode}).',
        'items': <JsonMap>[],
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối khi tải giỏ hàng: $e',
        'items': <JsonMap>[],
      };
    }
  }

  // Thêm sản phẩm vào giỏ hàng trên database (cộng dồn số lượng)
  static Future<JsonMap> addCartItem({
    required int productId,
    required int quantity,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/cart/items'),
            headers: await getAuthHeaders(),
            body: jsonEncode({
              'product_id': productId,
              'quantity': quantity,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as JsonMap;
      if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
        final rawItems = data['items'] as List<dynamic>? ?? [];
        return {
          'success': true,
          'statusCode': response.statusCode,
          'message': data['message'] ?? 'Đã thêm sản phẩm vào giỏ hàng !!!',
          'items': rawItems.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        };
      }

      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể thêm vào giỏ hàng (${response.statusCode}) !!!',
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi kết nối khi thêm vào giỏ hàng: $e'};
    }
  }

  // Cập nhật số lượng tuyệt đối cho 1 sản phẩm trong giỏ
  static Future<JsonMap> updateCartItem({
    required int productId,
    required int quantity,
  }) async {
    try {
      final response = await http
          .put(
            Uri.parse('$baseUrl/cart/items/$productId'),
            headers: await getAuthHeaders(),
            body: jsonEncode({'quantity': quantity}),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as JsonMap;
      if (response.statusCode == 200 && data['success'] == true) {
        final rawItems = data['items'] as List<dynamic>? ?? [];
        return {
          'success': true,
          'statusCode': 200,
          'message': data['message'] ?? 'Đã cập nhật số lượng sản phẩm !!!',
          'items': rawItems.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        };
      }

      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể cập nhật số lượng (${response.statusCode}).',
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi kết nối khi cập nhật giỏ hàng: $e'};
    }
  }

  // Xóa 1 sản phẩm khỏi giỏ hàng
  static Future<JsonMap> removeCartItem({required int productId}) async {
    try {
      final response = await http
          .delete(
            Uri.parse('$baseUrl/cart/items/$productId'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as JsonMap;
      if (response.statusCode == 200 && data['success'] == true) {
        final rawItems = data['items'] as List<dynamic>? ?? [];
        return {
          'success': true,
          'statusCode': 200,
          'items': rawItems.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        };
      }

      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể xóa sản phẩm khỏi giỏ hàng !!!',
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi kết nối khi xóa sản phẩm: $e'};
    }
  }

  // Xóa toàn bộ giỏ hàng của user hiện tại
  static Future<JsonMap> clearCart() async {
    try {
      final response = await http
          .delete(
            Uri.parse('$baseUrl/cart'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as JsonMap;
      return {
        'success': response.statusCode == 200,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Đã làm trống giỏ hàng của quý khách !!!',
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi kết nối khi xóa giỏ hàng: $e'};
    }
  }


  // ==================== ĐÁNH GIÁ SẢN PHẨM ====================

  static JsonMap _safeDecodeJson(String body) {
    if (body.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  static Future<JsonMap> getProductReviews(int productId) async {
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/reviews/product/$productId'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 15));

      final data = _safeDecodeJson(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        return {
          ...data,
          'success': true,
          'statusCode': 200,
        };
      }
      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể tải các đánh giá sản phẩm !!!',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối khi tải đánh giá: $e',
      };
    }
  }

  static Future<JsonMap> getReviewEligibility(int productId) async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) {
        return {
          'success': false,
          'statusCode': 401,
          'message': 'Vui lòng đăng nhập để kiểm tra quyền đánh giá !!!',
        };
      }

      final response = await http
          .get(
            Uri.parse('$baseUrl/reviews/product/$productId/eligibility'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 15));

      final data = _safeDecodeJson(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        return {
          ...data,
          'success': true,
          'statusCode': 200,
        };
      }
      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể kiểm tra quyền đánh giá !!!',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối khi kiểm tra quyền đánh giá: $e',
      };
    }
  }

  static Future<JsonMap> createReview({
    required int productId,
    int? orderId,
    required int rating,
    required String comment,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/reviews'),
            headers: await getAuthHeaders(),
            body: jsonEncode({
              'product_id': productId,
              if (orderId != null) 'order_id': orderId,
              'rating': rating,
              'comment': comment.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));

      final data = _safeDecodeJson(response.body);
      if ((response.statusCode == 201 || response.statusCode == 200) &&
          data['success'] == true) {
        return {
          'success': true,
          'statusCode': response.statusCode,
          'message': data['message'] ?? 'Cảm ơn quý khách đã gửi đánh giá sản phẩm !!!',
          'review': data['review'],
        };
      }
      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể gửi đánh giá (${response.statusCode}) !!!',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối khi gửi đánh giá: $e',
      };
    }
  }

  static Future<JsonMap> updateReview({
    required int reviewId,
    required int rating,
    required String comment,
  }) async {
    try {
      final response = await http
          .put(
            Uri.parse('$baseUrl/reviews/$reviewId'),
            headers: await getAuthHeaders(),
            body: jsonEncode({
              'rating': rating,
              'comment': comment.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));

      final data = _safeDecodeJson(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        return {
          'success': true,
          'statusCode': 200,
          'message': data['message'] ?? 'Cập nhật đánh giá thành công !!!',
          'review': data['review'],
        };
      }
      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể cập nhật đánh giá (${response.statusCode}) !!!',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối khi cập nhật đánh giá: $e',
      };
    }
  }

  static Future<JsonMap> deleteReview(int reviewId) async {
    try {
      final response = await http
          .delete(
            Uri.parse('$baseUrl/reviews/$reviewId'),
            headers: await getAuthHeaders(),
          )
          .timeout(const Duration(seconds: 15));

      final data = _safeDecodeJson(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        return {
          'success': true,
          'statusCode': 200,
          'message': data['message'] ?? 'Xóa đánh giá thành công !!! ',
        };
      }
      return {
        'success': false,
        'statusCode': response.statusCode,
        'message': data['message'] ?? 'Không thể xóa đánh giá (${response.statusCode}) !!!',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối khi xóa đánh giá: $e',
      };
    }
  }

}