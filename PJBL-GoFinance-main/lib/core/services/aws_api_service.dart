import 'dart:convert';
import 'package:http/http.dart' as http;
import 'aws_auth_service.dart';

typedef StringHeaders = Map<String, String>;
typedef JsonMap = Map<String, dynamic>;

class AwsApiService {
  AwsApiService._();
  static final AwsApiService instance = AwsApiService._();

  Future<StringHeaders> _authHeaders() async {
    final token = await AwsAuthService.instance.getToken();
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<JsonMap> getMyProfile() async {
    final res = await http.get(
      Uri.parse('${AwsConfig.apiBaseUrl}/me'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 200) {
      return Map<String, dynamic>.from(jsonDecode(res.body));
    }
    throw Exception('Gagal memuat profil (${res.statusCode}): ${res.body}');
  }

  Future<List<dynamic>> getCategories() async {
    final res = await http.get(
      Uri.parse('${AwsConfig.apiBaseUrl}/categories'),
    );
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    throw Exception('Gagal memuat kategori: ${res.body}');
  }

  Future<List<dynamic>> getWallets() async {
    final res = await http.get(
      Uri.parse('${AwsConfig.apiBaseUrl}/wallets'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    throw Exception('Gagal memuat dompet (${res.statusCode}): ${res.body}');
  }

  Future<List<dynamic>> getTransactions() async {
    final res = await http.get(
      Uri.parse('${AwsConfig.apiBaseUrl}/transactions'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    throw Exception('Gagal memuat transaksi (${res.statusCode}): ${res.body}');
  }

  Future<void> createTransaction({
    required int walletId,
    required int categoryId,
    required String type,
    required double amount,
    required String note,
    required String transactionDate,
  }) async {
    final res = await http.post(
      Uri.parse('${AwsConfig.apiBaseUrl}/transactions'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'wallet_id': walletId,
        'category_id': categoryId,
        'type': type,
        'amount': amount,
        'note': note,
        'transaction_date': transactionDate,
      }),
    );
    if (res.statusCode != 201) {
      throw Exception('Gagal mencatat transaksi (${res.statusCode}): ${res.body}');
    }
  }

  Future<bool> deleteTransaction(String transactionId) async {
    try {
      final res = await http.delete(
        Uri.parse(
          '${AwsConfig.apiBaseUrl}/transactions/${Uri.encodeComponent(transactionId)}',
        ),
        headers: await _authHeaders(),
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  Future<List<dynamic>> getAdminUsers() async {
    final res = await http.get(
      Uri.parse('${AwsConfig.apiBaseUrl}/admin/users'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    throw Exception('Gagal memuat daftar user (${res.statusCode}): ${res.body}');
  }

  Future<void> adminUserAction({
    required String targetUserId,
    required String targetEmail,
    required String action,
  }) async {
    final res = await http.post(
      Uri.parse('${AwsConfig.apiBaseUrl}/admin/users/action'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'target_user_id': targetUserId,
        'target_email': targetEmail,
        'action': action,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Aksi gagal (${res.statusCode}): ${res.body}');
    }
  }

  // ==================== SOCIAL, CHAT, SHARED SAVINGS & LOANS ====================

  Future<List<dynamic>> searchUsers(String query) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    final uri = Uri.parse('${AwsConfig.apiBaseUrl}/users/search')
        .replace(queryParameters: {'q': cleanQuery});
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    if (res.statusCode == 404) {
      throw Exception(
        'Endpoint /users/search belum di-deploy di AWS API Gateway. '
        'Deploy Lambda social-api dan tambahkan route GET /users/search terlebih dahulu.',
      );
    }
    throw Exception(
      'Gagal mencari pengguna (${res.statusCode}): ${res.body}',
    );
  }

  Future<List<dynamic>> getFriends() async {
    final res = await http.get(
      Uri.parse('${AwsConfig.apiBaseUrl}/friends'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    throw Exception('Gagal memuat daftar teman (${res.statusCode}): ${res.body}');
  }

  Future<List<dynamic>> getFriendRequests() async {
    final res = await http.get(
      Uri.parse('${AwsConfig.apiBaseUrl}/friends/requests'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    throw Exception('Gagal memuat permintaan teman (${res.statusCode}): ${res.body}');
  }

  Future<void> sendFriendRequest(String targetUserId, {String? email}) async {
    final res = await http.post(
      Uri.parse('${AwsConfig.apiBaseUrl}/friends/request'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'receiver_user_id': targetUserId,
        'target_user_id': targetUserId,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      }),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('Gagal mengirim permintaan (${res.statusCode}): ${res.body}');
    }
  }

  Future<void> respondFriendRequest({
    required String requestId,
    required bool accept,
  }) async {
    final res = await http.post(
      Uri.parse('${AwsConfig.apiBaseUrl}/friends/respond'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'request_id': int.tryParse(requestId) ?? requestId,
        'action': accept ? 'accept' : 'decline',
        'accept': accept,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Gagal memproses permintaan (${res.statusCode}): ${res.body}');
    }
  }

  Future<void> removeFriend(String friendId) async {
    final res = await http
        .delete(
          Uri.parse(
              '${AwsConfig.apiBaseUrl}/friends/${Uri.encodeComponent(friendId)}'),
          headers: await _authHeaders(),
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 200 || res.statusCode == 204) {
      return;
    }
    if (res.statusCode == 404) {
      throw Exception('Teman tidak ditemukan atau endpoint unfriend belum aktif.');
    }
    throw Exception('Gagal menghapus teman (${res.statusCode}): ${res.body}');
  }

  Future<List<dynamic>> getChatMessages(
    String friendId, {
    int? afterId,
  }) async {
    var uri = Uri.parse(
        '${AwsConfig.apiBaseUrl}/chats/${Uri.encodeComponent(friendId)}');
    if (afterId != null && afterId > 0) {
      uri = uri.replace(queryParameters: {'after_id': afterId.toString()});
    }
    final res = await http
        .get(uri, headers: await _authHeaders())
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    if (res.statusCode == 404) {
      throw Exception('Endpoint chat belum terpasang di AWS API Gateway.');
    }
    throw Exception('Gagal memuat chat (${res.statusCode}): ${res.body}');
  }

  Future<JsonMap> sendChatMessage({
    required String friendId,
    required String message,
    String messageType = 'text',
    Map<String, dynamic>? metadata,
  }) async {
    final res = await http
        .post(
          Uri.parse(
              '${AwsConfig.apiBaseUrl}/chats/${Uri.encodeComponent(friendId)}'),
          headers: await _authHeaders(),
          body: jsonEncode({
            'message': message,
            'message_type': messageType,
            if (metadata != null) 'metadata': metadata,
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 404) {
      throw Exception('Endpoint chat belum terpasang di AWS API Gateway.');
    }
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('Gagal mengirim pesan (${res.statusCode}): ${res.body}');
    }
    try {
      return Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<List<dynamic>> getSharedSavings() async {
    final res = await http.get(
      Uri.parse('${AwsConfig.apiBaseUrl}/shared-savings'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    throw Exception('Gagal memuat tabungan bersama (${res.statusCode}): ${res.body}');
  }

  Future<void> createSharedSaving({
    required String title,
    required double targetAmount,
    required String targetDate,
    required String friendUserId,
  }) async {
    final res = await http
        .post(
          Uri.parse('${AwsConfig.apiBaseUrl}/shared-savings'),
          headers: await _authHeaders(),
          body: jsonEncode({
            'title': title,
            'target_amount': targetAmount,
            'target_date': targetDate,
            'friend_user_id': friendUserId,
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 404) {
      throw Exception(
        'Endpoint /shared-savings belum terpasang di AWS API Gateway & Lambda.',
      );
    }
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('Gagal membuat tabungan bersama (${res.statusCode}): ${res.body}');
    }
  }

  Future<void> contributeSharedSaving({
    required String savingId,
    required double amount,
    String? note,
  }) async {
    final res = await http.post(
      Uri.parse('${AwsConfig.apiBaseUrl}/shared-savings/$savingId/contribute'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'amount': amount,
        if (note != null) 'note': note,
      }),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Gagal setor tabungan bersama (${res.statusCode}): ${res.body}');
    }
  }

  Future<bool> withdrawSharedSaving({
    required String savingId,
    required double amount,
    String? note,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('${AwsConfig.apiBaseUrl}/shared-savings/$savingId/withdraw'),
        headers: await _authHeaders(),
        body: jsonEncode({
          'amount': amount,
          if (note != null) 'note': note,
        }),
      );
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  Future<List<dynamic>> getPeerLoans() async {
    final res = await http.get(
      Uri.parse('${AwsConfig.apiBaseUrl}/loans'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return List<dynamic>.from(decoded['data'] ?? []);
    }
    throw Exception('Gagal memuat pinjaman teman (${res.statusCode}): ${res.body}');
  }

  Future<JsonMap> createPeerLoan({
    required String borrowerUserId,
    required double amount,
    required int agreedDays,
    String note = '',
  }) async {
    final res = await http.post(
      Uri.parse('${AwsConfig.apiBaseUrl}/loans'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'borrower_user_id': borrowerUserId,
        'amount': amount,
        'agreed_days': agreedDays,
        'note': note,
      }),
    );
    if (res.statusCode == 201 || res.statusCode == 200) {
      return Map<String, dynamic>.from(jsonDecode(res.body));
    }
    throw Exception('Gagal membuat pinjaman (${res.statusCode}): ${res.body}');
  }

  Future<void> payPeerLoan({
    required String loanId,
    required String referralCode,
  }) async {
    final res = await http.post(
      Uri.parse('${AwsConfig.apiBaseUrl}/loans/$loanId/pay'),
      headers: await _authHeaders(),
      body: jsonEncode({'referral_code': referralCode.trim()}),
    );
    if (res.statusCode != 200) {
      throw Exception('Verifikasi kode referral gagal (${res.statusCode}): ${res.body}');
    }
  }

  Future<JsonMap> analyzeReceiptWithGeminiProxy({
    required String base64Image,
    required String mimeType,
    required String prompt,
    String? rawText,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final res = await http
        .post(
          Uri.parse('${AwsConfig.apiBaseUrl}/receipts/analyze'),
          headers: await _authHeaders(),
          body: jsonEncode({
            'image_base64': base64Image,
            'mime_type': mimeType,
            'prompt': prompt,
            if (rawText != null && rawText.trim().isNotEmpty)
              'raw_text': rawText.trim(),
          }),
        )
        .timeout(timeout);
    if (res.statusCode == 200) {
      return Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    }
    throw Exception('Proxy Gemini gagal (${res.statusCode}): ${res.body}');
  }
}