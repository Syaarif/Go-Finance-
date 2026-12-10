import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'aws_auth_service.dart';

typedef StringHeaders = Map<String, String>;
typedef JsonMap = Map<String, dynamic>;

class AwsApiService {
  AwsApiService._();
  static final AwsApiService instance = AwsApiService._();

  /// Konstruktor khusus pengujian agar provider dapat memakai API palsu.
  @visibleForTesting
  AwsApiService.forTesting();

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

  // ==================== HELPER REQUEST GENERIK ====================

  Uri _uri(String path) => Uri.parse('${AwsConfig.apiBaseUrl}$path');

  JsonMap _decodeMap(http.Response res) {
    if (res.body.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(res.body);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return <String, dynamic>{'data': decoded};
  }

  Future<JsonMap> _request(
    String method,
    String path, {
    Object? body,
    required String errorLabel,
  }) async {
    final headers = await _authHeaders();
    final uri = _uri(path);
    final encoded = body == null ? null : jsonEncode(body);
    late http.Response res;
    switch (method) {
      case 'GET':
        res = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 15));
        break;
      case 'PUT':
        res = await http
            .put(uri, headers: headers, body: encoded)
            .timeout(const Duration(seconds: 15));
        break;
      default:
        res = await http
            .post(uri, headers: headers, body: encoded)
            .timeout(const Duration(seconds: 15));
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return _decodeMap(res);
    }
    throw Exception(describeHttpError(errorLabel, res.statusCode, res.body));
  }

  /// Ubah respons error HTTP menjadi pesan yang dapat dipahami pengguna.
  /// 404 dari API Gateway (`{"message":"Not Found"}`) berarti route belum
  /// didaftarkan di server, bukan kesalahan input pengguna.
  @visibleForTesting
  static String describeHttpError(String label, int status, String body) {
    String detail = body.isEmpty ? 'HTTP $status' : body;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        final msg = decoded['error'] ?? decoded['message'] ?? decoded['detail'];
        if (msg != null && msg.toString().trim().isNotEmpty) {
          detail = msg.toString();
        }
      }
    } catch (_) {}
    if (status == 404 &&
        (detail == 'Not Found' || detail.startsWith('Route tidak ditemukan'))) {
      return '$label: layanan ini belum aktif di server (404). '
          'Hubungi admin Go Finance.';
    }
    if (status == 401) {
      return '$label: sesi kamu berakhir, silakan login ulang.';
    }
    if (status >= 500) {
      return '$label: server sedang bermasalah ($status). Coba lagi sebentar.';
    }
    return '$label: $detail';
  }

  List<dynamic> _dataList(JsonMap map) {
    final data = map['data'];
    if (data is List) return List<dynamic>.from(data);
    return const [];
  }

  // ==================== UPLOAD MEDIA S3 ====================

  /// Meminta presigned URL S3. Folder: expenses|orgs|disputes|cancellations|cs.
  Future<JsonMap> getPresignedUploadUrl({
    required String folder,
    String contentType = 'image/jpeg',
  }) {
    return _request(
      'POST',
      '/uploads/presigned-url',
      body: {'folder': folder, 'content_type': contentType},
      errorLabel: 'Gagal menyiapkan upload',
    );
  }

  /// Upload bytes gambar ke S3 lalu kembalikan `s3_key` untuk endpoint bisnis.
  Future<String> uploadProofImage({
    required Uint8List bytes,
    required String folder,
    String contentType = 'image/jpeg',
  }) async {
    final presigned =
        await getPresignedUploadUrl(folder: folder, contentType: contentType);
    final uploadUrl = presigned['upload_url']?.toString() ?? '';
    final s3Key = presigned['s3_key']?.toString() ?? '';
    if (uploadUrl.isEmpty || s3Key.isEmpty) {
      throw Exception('Presigned URL tidak valid dari server.');
    }
    final res = await http
        .put(
          Uri.parse(uploadUrl),
          headers: {'Content-Type': contentType},
          body: bytes,
        )
        .timeout(const Duration(seconds: 60));
    if (res.statusCode != 200 && res.statusCode != 204) {
      throw Exception(
          'Upload foto gagal (${res.statusCode}). Periksa koneksi lalu coba lagi.');
    }
    return s3Key;
  }

  // ==================== ORGANISASI, KAS & PENGELUARAN ====================

  Future<List<dynamic>> getOrganizations() async => _dataList(await _request(
      'GET', '/organizations',
      errorLabel: 'Gagal memuat grup organisasi'));

  Future<JsonMap> createOrganization({
    required String name,
    required String orgType,
    required String description,
    String? proofS3Key,
  }) {
    return _request(
      'POST',
      '/organizations',
      body: {
        'name': name,
        'org_type': orgType,
        'description': description,
        if (proofS3Key != null && proofS3Key.isNotEmpty)
          'proof_s3_key': proofS3Key,
      },
      errorLabel: 'Gagal mengajukan grup organisasi',
    );
  }

  Future<JsonMap> getOrganizationDetail(String orgId) => _request(
      'GET', '/organizations/${Uri.encodeComponent(orgId)}',
      errorLabel: 'Gagal memuat detail organisasi');

  Future<JsonMap> addOrganizationMember({
    required String orgId,
    required String userId,
  }) =>
      _request('POST', '/organizations/${Uri.encodeComponent(orgId)}/members',
          body: {'user_id': userId}, errorLabel: 'Gagal menambah anggota');

  Future<JsonMap> depositTreasury({
    required String orgId,
    required double amount,
    String note = '',
  }) =>
      _request(
        'POST',
        '/organizations/${Uri.encodeComponent(orgId)}/treasury/deposit',
        body: {'amount': amount, 'note': note},
        errorLabel: 'Gagal mengisi saldo kas',
      );

  Future<List<dynamic>> getOrganizationExpenses(String orgId) async =>
      _dataList(await _request(
          'GET', '/organizations/${Uri.encodeComponent(orgId)}/expenses',
          errorLabel: 'Gagal memuat pengeluaran'));

  Future<JsonMap> requestOrganizationExpense({
    required String orgId,
    required double amount,
    required String category,
    required String description,
    required String proofS3Key,
  }) =>
      _request(
        'POST',
        '/organizations/${Uri.encodeComponent(orgId)}/expenses/request',
        body: {
          'amount': amount,
          'category': category,
          'description': description,
          'proof_s3_key': proofS3Key,
        },
        errorLabel: 'Gagal mengajukan pengeluaran',
      );

  Future<JsonMap> respondOrganizationExpense({
    required String orgId,
    required String expenseId,
    required String action,
    String reviewNote = '',
  }) =>
      _request(
        'POST',
        '/organizations/${Uri.encodeComponent(orgId)}/expenses/${Uri.encodeComponent(expenseId)}/respond',
        body: {'action': action, 'review_note': reviewNote},
        errorLabel: 'Gagal memproses pengeluaran',
      );

  Future<JsonMap> requestExpenseUndo({
    required String orgId,
    required String expenseId,
    required String undoReason,
  }) =>
      _request(
        'POST',
        '/organizations/${Uri.encodeComponent(orgId)}/expenses/${Uri.encodeComponent(expenseId)}/undo-request',
        body: {'undo_reason': undoReason},
        errorLabel: 'Gagal mengajukan undo',
      );

  Future<JsonMap> respondExpenseUndo({
    required String orgId,
    required String expenseId,
    required String action,
  }) =>
      _request(
        'POST',
        '/organizations/${Uri.encodeComponent(orgId)}/expenses/${Uri.encodeComponent(expenseId)}/undo-respond',
        body: {'action': action},
        errorLabel: 'Gagal memproses undo',
      );

  // ==================== RAB KEGIATAN ====================

  Future<List<dynamic>> getRabs(String orgId) async => _dataList(await _request(
      'GET', '/organizations/${Uri.encodeComponent(orgId)}/rabs',
      errorLabel: 'Gagal memuat RAB'));

  Future<JsonMap> createRab({
    required String orgId,
    required String eventName,
    required String eventDate,
    String description = '',
  }) =>
      _request(
        'POST',
        '/organizations/${Uri.encodeComponent(orgId)}/rabs',
        body: {
          'event_name': eventName,
          'event_date': eventDate,
          'description': description,
        },
        errorLabel: 'Gagal membuat RAB',
      );

  /// `editing: true` sekaligus mengirim heartbeat "sedang mengedit".
  Future<JsonMap> getRabDetail({
    required String orgId,
    required String rabId,
    bool editing = false,
  }) =>
      _request(
        'GET',
        '/organizations/${Uri.encodeComponent(orgId)}/rabs/${Uri.encodeComponent(rabId)}${editing ? '?editing=1' : ''}',
        errorLabel: 'Gagal memuat detail RAB',
      );

  Future<JsonMap> requestRabEdit({
    required String orgId,
    required String rabId,
    required String reason,
  }) =>
      _request(
        'POST',
        '/organizations/${Uri.encodeComponent(orgId)}/rabs/${Uri.encodeComponent(rabId)}/edit-request',
        body: {'reason': reason},
        errorLabel: 'Gagal meminta izin edit',
      );

  Future<JsonMap> respondRabEdit({
    required String orgId,
    required String rabId,
    required int requestId,
    required String action,
  }) =>
      _request(
        'POST',
        '/organizations/${Uri.encodeComponent(orgId)}/rabs/${Uri.encodeComponent(rabId)}/edit-respond',
        body: {'request_id': requestId, 'action': action},
        errorLabel: 'Gagal memproses izin edit',
      );

  String _rabPath(String orgId, String rabId) =>
      '/organizations/${Uri.encodeComponent(orgId)}/rabs/${Uri.encodeComponent(rabId)}';

  /// Simpan satu baris RAB secara live (buat baru bila `itemId` null).
  Future<JsonMap> upsertRabItem({
    required String orgId,
    required String rabId,
    String? itemId,
    required Map<String, dynamic> item,
  }) =>
      _request(
        'POST',
        '${_rabPath(orgId, rabId)}/items/upsert',
        body: {...item, if (itemId != null) 'item_id': itemId},
        errorLabel: 'Gagal menyimpan baris RAB',
      );

  Future<JsonMap> deleteRabItem({
    required String orgId,
    required String rabId,
    required String itemId,
  }) =>
      _request(
        'POST',
        '${_rabPath(orgId, rabId)}/items/delete',
        body: {'item_id': itemId},
        errorLabel: 'Gagal menghapus baris RAB',
      );

  /// `finalized` mengunci RAB untuk semua; `draft` membukanya kembali.
  Future<JsonMap> setRabStatus({
    required String orgId,
    required String rabId,
    required String status,
  }) =>
      _request(
        'POST',
        '${_rabPath(orgId, rabId)}/status',
        body: {'status': status},
        errorLabel: 'Gagal mengubah status RAB',
      );

  // ==================== CHAT GRUP ====================

  Future<JsonMap> getOrganizationChat({
    required String orgId,
    String? afterId,
  }) =>
      _request(
        'GET',
        '/organizations/${Uri.encodeComponent(orgId)}/chat'
            '${afterId != null && afterId.isNotEmpty ? '?after_id=${Uri.encodeComponent(afterId)}' : ''}',
        errorLabel: 'Gagal memuat chat grup',
      );

  Future<JsonMap> sendOrganizationChat({
    required String orgId,
    required String message,
  }) =>
      _request(
        'POST',
        '/organizations/${Uri.encodeComponent(orgId)}/chat',
        body: {'message': message},
        errorLabel: 'Gagal mengirim pesan',
      );

  // ==================== CS, SENGKETA & PEMBATALAN ====================

  Future<List<dynamic>> getCsTickets() async => _dataList(
      await _request('GET', '/cs-tickets', errorLabel: 'Gagal memuat laporan'));

  Future<JsonMap> createCsTicket({
    required String category,
    required String subject,
    required String description,
    String? proofS3Key,
  }) =>
      _request(
        'POST',
        '/cs-tickets',
        body: {
          'category': category,
          'subject': subject,
          'description': description,
          if (proofS3Key != null && proofS3Key.isNotEmpty)
            'proof_s3_key': proofS3Key,
        },
        errorLabel: 'Gagal membuat laporan',
      );

  Future<JsonMap> getCsTicketDetail(String ticketId) => _request(
      'GET', '/cs-tickets/${Uri.encodeComponent(ticketId)}',
      errorLabel: 'Gagal memuat detail laporan');

  Future<JsonMap> replyCsTicket({
    required String ticketId,
    required String message,
  }) =>
      _request('POST', '/cs-tickets/${Uri.encodeComponent(ticketId)}/reply',
          body: {'message': message}, errorLabel: 'Gagal mengirim balasan');

  Future<JsonMap> disputePeerLoan({
    required String loanId,
    required String disputeReason,
    required String disputeProofS3Key,
  }) =>
      _request(
        'POST',
        '/loans/${Uri.encodeComponent(loanId)}/dispute',
        body: {
          'dispute_reason': disputeReason,
          'dispute_proof_s3_key': disputeProofS3Key,
        },
        errorLabel: 'Gagal melaporkan sengketa',
      );

  Future<JsonMap> requestTransactionCancellation({
    required String txId,
    required String txSource,
    required String reason,
    required String proofS3Key,
  }) =>
      _request(
        'POST',
        '/transactions/${Uri.encodeComponent(txId)}/cancel-request',
        body: {
          'tx_source': txSource,
          'reason': reason,
          'proof_s3_key': proofS3Key,
        },
        errorLabel: 'Gagal mengajukan pembatalan',
      );

  Future<JsonMap> consentTransactionCancellation({
    required String txId,
    required int cancellationId,
    required String action,
  }) =>
      _request(
        'POST',
        '/transactions/${Uri.encodeComponent(txId)}/cancel-consent',
        body: {'cancellation_id': cancellationId, 'action': action},
        errorLabel: 'Gagal memproses persetujuan pembatalan',
      );

  // ==================== GLOBAL ADMIN GOVERNANCE ====================

  Future<JsonMap> getGovernanceOverview() => _request(
      'GET', '/admin/governance/overview',
      errorLabel: 'Gagal memuat antrean governance');

  Future<JsonMap> adminReviewOrganization({
    required String orgId,
    required String action,
    String reason = '',
  }) =>
      _request(
        'POST',
        '/admin/organizations/${Uri.encodeComponent(orgId)}/approve',
        body: {'action': action, 'reason': reason},
        errorLabel: 'Gagal memproses grup',
      );

  Future<JsonMap> adminForceCompleteLoan(String loanId) => _request(
      'POST', '/admin/loans/${Uri.encodeComponent(loanId)}/force-complete',
      body: const <String, dynamic>{},
      errorLabel: 'Gagal menyelesaikan sengketa');

  Future<JsonMap> adminConfirmCancellation({
    required String cancelId,
    required String action,
    String adminNote = '',
  }) =>
      _request(
        'POST',
        '/admin/transactions/${Uri.encodeComponent(cancelId)}/confirm-cancel',
        body: {'action': action, 'admin_note': adminNote},
        errorLabel: 'Gagal memproses pembatalan',
      );

  Future<JsonMap> adminResolveCsTicket(String ticketId) => _request(
      'POST', '/admin/cs-tickets/${Uri.encodeComponent(ticketId)}/resolve',
      body: const <String, dynamic>{},
      errorLabel: 'Gagal menandai laporan selesai');
}
