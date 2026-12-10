import 'package:flutter/foundation.dart';
import 'package:go_finance/core/services/aws_api_service.dart';
import 'package:go_finance/core/utils/json_parse.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';

/// Aturan RBAC grup organisasi. Dipakai oleh UI (menampilkan tombol) dan oleh
/// provider (menolak aksi) agar tidak ada celah meski tombol dimanipulasi.
class OrgPermissions {
  OrgPermissions._();

  static bool isAdmin(String? role) =>
      OrgRoles.normalize(role) == OrgRoles.groupAdmin;

  /// System Admin Go Finance dalam mode pengawasan: hanya bisa melihat.
  static bool isOversight(String? role) =>
      OrgRoles.normalize(role) == OrgRoles.systemAdmin;

  static bool isMember(String? role) =>
      OrgRoles.normalize(role) == OrgRoles.member;

  /// `+ Isi Saldo` hanya untuk Group Admin.
  static bool canDeposit(String? role) => isAdmin(role);

  /// Semua anggota grup boleh mengajukan pengeluaran.
  static bool canRequestExpense(String? role) => !isOversight(role);

  static bool canReviewExpense(String? role, OrgExpense expense) =>
      isAdmin(role) && expense.status == ExpenseStatus.pending;

  static bool canRequestUndo(OrgExpense expense, [String? role]) =>
      !isOversight(role) && expense.status == ExpenseStatus.approved;

  static bool canReviewUndo(String? role, OrgExpense expense) =>
      isAdmin(role) && expense.status == ExpenseStatus.undoPending;

  static bool canManageMembers(String? role) => isAdmin(role);

  /// Edit live RAB: Group Admin, atau anggota yang izinnya sudah disetujui
  /// admin (`canEditNow` dari server). RAB final terkunci untuk semua.
  static bool canEditRab(
    String? role, {
    required bool canEditNow,
    bool isFinalized = false,
  }) =>
      !isOversight(role) && !isFinalized && (isAdmin(role) || canEditNow);

  static bool canRequestRabEdit(
    String? role, {
    required bool canEditNow,
    required bool hasPendingRequest,
    bool isFinalized = false,
  }) =>
      isMember(role) && !canEditNow && !hasPendingRequest && !isFinalized;

  static bool canReviewRabEdit(String? role) => isAdmin(role);

  static bool canFinalizeRab(String? role) => isAdmin(role);

  static bool canCreateRab(String? role) => isAdmin(role);

  /// Semua anggota boleh mengobrol di chat grup; System Admin hanya membaca.
  static bool canChat(String? role) => !isOversight(role);
}

/// State grup organisasi, kas (celengan), pengeluaran, undo, RAB & izin edit.
class OrganizationProvider extends ChangeNotifier {
  OrganizationProvider({AwsApiService? api})
      : _api = api ?? AwsApiService.instance;

  final AwsApiService _api;

  List<OrganizationModel> _organizations = [];
  final Map<String, OrganizationDetail> _details = {};
  final Map<String, List<OrgExpense>> _expenses = {};
  final Map<String, List<RabModel>> _rabs = {};
  final Map<String, RabDetail> _rabDetails = {};
  final Map<String, List<OrgChatMessage>> _chats = {};
  final Set<String> _inFlight = {};

  bool _isLoading = false;
  String? _error;

  List<OrganizationModel> get organizations =>
      List.unmodifiable(_organizations);
  List<OrganizationModel> get activeOrganizations =>
      _organizations.where((o) => o.isActive).toList();
  List<OrganizationModel> get pendingOrganizations =>
      _organizations.where((o) => !o.isActive).toList();
  bool get isLoading => _isLoading;
  String? get error => _error;

  OrganizationDetail? detailOf(String orgId) => _details[orgId];
  List<OrgExpense> expensesOf(String orgId) =>
      List.unmodifiable(_expenses[orgId] ?? const []);
  List<RabModel> rabsOf(String orgId) =>
      List.unmodifiable(_rabs[orgId] ?? const []);
  RabDetail? rabDetailOf(String rabId) => _rabDetails[rabId];
  List<OrgChatMessage> chatOf(String orgId) =>
      List.unmodifiable(_chats[orgId] ?? const []);

  /// Total pesan chat belum dibaca di semua grup (untuk badge).
  int get totalUnreadChat =>
      _organizations.fold(0, (sum, o) => sum + o.unreadChatCount);

  /// Role user saat ini di organisasi (fallback ke daftar organisasi).
  String roleIn(String orgId) {
    final d = _details[orgId];
    if (d != null) return d.organization.myRole;
    for (final o in _organizations) {
      if (o.id == orgId) return o.myRole;
    }
    return OrgRoles.member;
  }

  int pendingExpenseCount(String orgId) => (_expenses[orgId] ?? const [])
      .where((e) =>
          e.status == ExpenseStatus.pending ||
          e.status == ExpenseStatus.undoPending)
      .length;

  bool isBusy(String key) => _inFlight.contains(key);

  String _clean(Object e) => e.toString().replaceFirst('Exception: ', '');

  /// Jalankan aksi dengan guard anti double-submit per kunci aksi.
  Future<bool> _guarded(String key, Future<void> Function() action) async {
    if (_inFlight.contains(key)) return false;
    _inFlight.add(key);
    _error = null;
    notifyListeners();
    try {
      await action();
      return true;
    } catch (e) {
      _error = _clean(e);
      debugPrint('[OrganizationProvider] $key error: $e');
      return false;
    } finally {
      _inFlight.remove(key);
      notifyListeners();
    }
  }

  bool _deny(String message) {
    _error = message;
    notifyListeners();
    return false;
  }

  // ─────────────────────────── Organisasi ───────────────────────────

  /// Muat ulang daftar grup tanpa indikator loading (untuk polling badge).
  Future<void> refreshOrganizationsSilently() async {
    try {
      final raw = await _api.getOrganizations();
      _organizations = raw
          .whereType<Map>()
          .map((e) => OrganizationModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      notifyListeners();
    } catch (e) {
      debugPrint('[OrganizationProvider] silent refresh error: $e');
    }
  }

  Future<void> loadOrganizations() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final raw = await _api.getOrganizations();
      _organizations = raw
          .whereType<Map>()
          .map((e) => OrganizationModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      _error = _clean(e);
      debugPrint('[OrganizationProvider] loadOrganizations error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<OrganizationModel?> createOrganization({
    required String name,
    required String orgType,
    required String description,
    required String proofS3Key,
  }) async {
    if (name.trim().isEmpty) {
      _deny('Nama organisasi wajib diisi.');
      return null;
    }
    if (proofS3Key.trim().isEmpty) {
      _deny('Bukti / surat tugas organisasi wajib diunggah.');
      return null;
    }
    OrganizationModel? created;
    final ok = await _guarded('create_org', () async {
      final res = await _api.createOrganization(
        name: name.trim(),
        orgType: orgType,
        description: description.trim(),
        proofS3Key: proofS3Key,
      );
      final body = res['organization'] is Map
          ? Map<String, dynamic>.from(res['organization'] as Map)
          : res;
      created = OrganizationModel.fromJson({
        'name': name.trim(),
        'org_type': orgType,
        'description': description.trim(),
        'status': 'pending_admin_approval',
        'my_role': OrgRoles.groupAdmin,
        'created_at': DateTime.now().toIso8601String(),
        ...body,
      });
      await loadOrganizations();
    });
    return ok ? created : null;
  }

  Future<void> loadDetail(String orgId) async {
    try {
      final res = await _api.getOrganizationDetail(orgId);
      final detail = OrganizationDetail.fromJson(res);
      _details[orgId] = detail;
      final idx = _organizations.indexWhere((o) => o.id == orgId);
      if (idx != -1) {
        // Detail tidak membawa jumlah chat belum dibaca; pertahankan nilainya.
        _organizations[idx] = detail.organization.copyWith(
            unreadChatCount: _organizations[idx].unreadChatCount);
      }
      _error = null;
    } catch (e) {
      _error = _clean(e);
      debugPrint('[OrganizationProvider] loadDetail error: $e');
    }
    notifyListeners();
  }

  Future<void> loadAll(String orgId) async {
    await Future.wait([
      loadDetail(orgId),
      loadExpenses(orgId),
      loadRabs(orgId),
    ]);
  }

  Future<bool> addMember({
    required String orgId,
    required String userId,
  }) async {
    if (!OrgPermissions.canManageMembers(roleIn(orgId))) {
      return _deny('Hanya Admin Grup yang dapat menambah anggota.');
    }
    return _guarded('add_member_$orgId', () async {
      await _api.addOrganizationMember(orgId: orgId, userId: userId);
      await loadDetail(orgId);
    });
  }

  // ─────────────────────────── Kas ───────────────────────────

  Future<bool> deposit({
    required String orgId,
    required double amount,
    String note = '',
  }) async {
    if (!OrgPermissions.canDeposit(roleIn(orgId))) {
      return _deny('Hanya Admin Grup yang dapat mengisi saldo kas.');
    }
    if (amount <= 0) return _deny('Nominal setoran harus lebih dari 0.');
    return _guarded('deposit_$orgId', () async {
      await _api.depositTreasury(orgId: orgId, amount: amount, note: note);
      await loadDetail(orgId);
    });
  }

  // ─────────────────────────── Pengeluaran ───────────────────────────

  Future<void> loadExpenses(String orgId) async {
    try {
      final raw = await _api.getOrganizationExpenses(orgId);
      _expenses[orgId] = raw
          .whereType<Map>()
          .map((e) => OrgExpense.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      _error = _clean(e);
      debugPrint('[OrganizationProvider] loadExpenses error: $e');
    }
    notifyListeners();
  }

  OrgExpense? expenseById(String orgId, String expenseId) {
    for (final e in _expenses[orgId] ?? const <OrgExpense>[]) {
      if (e.id == expenseId) return e;
    }
    return null;
  }

  Future<bool> requestExpense({
    required String orgId,
    required double amount,
    required String category,
    required String description,
    required String proofS3Key,
  }) async {
    if (amount <= 0) return _deny('Nominal pengeluaran harus lebih dari 0.');
    if (description.trim().isEmpty) {
      return _deny('Deskripsi kebutuhan wajib diisi.');
    }
    if (proofS3Key.trim().isEmpty) {
      return _deny('Foto barang / struk wajib diunggah.');
    }
    return _guarded('request_expense_$orgId', () async {
      await _api.requestOrganizationExpense(
        orgId: orgId,
        amount: amount,
        category: category,
        description: description.trim(),
        proofS3Key: proofS3Key,
      );
      await loadExpenses(orgId);
    });
  }

  Future<bool> respondExpense({
    required String orgId,
    required OrgExpense expense,
    required bool approve,
    String reviewNote = '',
  }) async {
    if (!OrgPermissions.canReviewExpense(roleIn(orgId), expense)) {
      return _deny('Hanya Admin Grup yang dapat memproses pengajuan ini.');
    }
    return _guarded('expense_${expense.id}', () async {
      await _api.respondOrganizationExpense(
        orgId: orgId,
        expenseId: expense.id,
        action: approve ? 'approve' : 'reject',
        reviewNote: reviewNote,
      );
      await Future.wait([loadExpenses(orgId), loadDetail(orgId)]);
    });
  }

  Future<bool> requestUndo({
    required String orgId,
    required OrgExpense expense,
    required String reason,
  }) async {
    if (!OrgPermissions.canRequestUndo(expense, roleIn(orgId))) {
      return _deny('Undo hanya untuk pengeluaran yang sudah disetujui.');
    }
    if (reason.trim().isEmpty) return _deny('Alasan undo wajib diisi.');
    return _guarded('expense_${expense.id}', () async {
      await _api.requestExpenseUndo(
        orgId: orgId,
        expenseId: expense.id,
        undoReason: reason.trim(),
      );
      await loadExpenses(orgId);
    });
  }

  Future<bool> respondUndo({
    required String orgId,
    required OrgExpense expense,
    required bool approve,
  }) async {
    if (!OrgPermissions.canReviewUndo(roleIn(orgId), expense)) {
      return _deny('Hanya Admin Grup yang dapat memproses undo.');
    }
    return _guarded('expense_${expense.id}', () async {
      await _api.respondExpenseUndo(
        orgId: orgId,
        expenseId: expense.id,
        action: approve ? 'approve' : 'reject',
      );
      await Future.wait([loadExpenses(orgId), loadDetail(orgId)]);
    });
  }

  // ─────────────────────────── RAB ───────────────────────────

  Future<void> loadRabs(String orgId) async {
    try {
      final raw = await _api.getRabs(orgId);
      _rabs[orgId] = raw
          .whereType<Map>()
          .map((e) => RabModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      _error = _clean(e);
      debugPrint('[OrganizationProvider] loadRabs error: $e');
    }
    notifyListeners();
  }

  Future<String?> createRab({
    required String orgId,
    required String eventName,
    required DateTime eventDate,
    String description = '',
  }) async {
    if (eventName.trim().isEmpty) {
      _deny('Nama kegiatan wajib diisi.');
      return null;
    }
    String? newId;
    final ok = await _guarded('create_rab_$orgId', () async {
      final res = await _api.createRab(
        orgId: orgId,
        eventName: eventName.trim(),
        eventDate: eventDate.toIso8601String().split('T').first,
        description: description.trim(),
      );
      final rab = res['rab'] is Map
          ? Map<String, dynamic>.from(res['rab'] as Map)
          : res;
      final id = (rab['id'] ?? rab['rab_id'] ?? '').toString();
      newId = id.isEmpty ? null : id;
      await loadRabs(orgId);
    });
    return ok ? newId : null;
  }

  /// [editing] mengirim heartbeat "sedang mengedit" saat editor terbuka.
  /// [silent] tidak mengubah `error` (untuk polling live).
  Future<RabDetail?> loadRabDetail({
    required String orgId,
    required String rabId,
    bool editing = false,
    bool silent = false,
  }) async {
    try {
      final res =
          await _api.getRabDetail(orgId: orgId, rabId: rabId, editing: editing);
      final detail = RabDetail.fromJson(res);
      _rabDetails[rabId] = detail;
      if (!silent) _error = null;
      notifyListeners();
      return detail;
    } catch (e) {
      if (!silent) {
        _error = _clean(e);
        notifyListeners();
      }
      debugPrint('[OrganizationProvider] loadRabDetail error: $e');
      return null;
    }
  }

  Future<bool> requestRabEdit({
    required String orgId,
    required String rabId,
    required String reason,
  }) async {
    final d = _rabDetails[rabId];
    if (d != null &&
        !OrgPermissions.canRequestRabEdit(d.myRole,
            canEditNow: d.canEditNow,
            hasPendingRequest: d.hasPendingEditRequest,
            isFinalized: d.rab.isFinalized)) {
      return _deny('Izin edit tidak perlu diminta atau masih menunggu.');
    }
    if (reason.trim().isEmpty) return _deny('Alasan kebutuhan edit wajib diisi.');
    return _guarded('rab_req_$rabId', () async {
      await _api.requestRabEdit(
          orgId: orgId, rabId: rabId, reason: reason.trim());
      await loadRabDetail(orgId: orgId, rabId: rabId);
    });
  }

  /// Admin menyetujui / menolak permintaan izin edit.
  Future<bool> respondRabEdit({
    required String orgId,
    required String rabId,
    required int requestId,
    required bool approve,
  }) =>
      _reviewRabEdit(orgId, rabId, requestId, approve ? 'approve' : 'reject');

  /// Admin mencabut izin edit live seorang anggota.
  Future<bool> revokeRabEdit({
    required String orgId,
    required String rabId,
    required int requestId,
  }) =>
      _reviewRabEdit(orgId, rabId, requestId, 'revoke');

  Future<bool> _reviewRabEdit(
      String orgId, String rabId, int requestId, String action) async {
    final role = _rabDetails[rabId]?.myRole ?? roleIn(orgId);
    if (!OrgPermissions.canReviewRabEdit(role)) {
      return _deny('Hanya Admin Grup yang dapat mengatur izin edit.');
    }
    return _guarded('rab_resp_$requestId', () async {
      await _api.respondRabEdit(
        orgId: orgId,
        rabId: rabId,
        requestId: requestId,
        action: action,
      );
      await loadRabDetail(orgId: orgId, rabId: rabId);
    });
  }

  bool _canEditCachedRab(String orgId, String rabId) {
    final d = _rabDetails[rabId];
    return OrgPermissions.canEditRab(
      d?.myRole ?? roleIn(orgId),
      canEditNow: d?.canEditNow ?? false,
      isFinalized: d?.rab.isFinalized ?? false,
    );
  }

  void _applyRabItem(String rabId, RabItem saved, int version,
      {String? replacedId}) {
    final d = _rabDetails[rabId];
    if (d == null) return;
    final items = [...d.items];
    final idx = items.indexWhere(
        (i) => i.id != null && (i.id == saved.id || i.id == replacedId));
    if (idx == -1) {
      items.add(saved);
    } else {
      items[idx] = saved;
    }
    _rabDetails[rabId] = _copyRabDetail(d, items: items, version: version);
  }

  RabDetail _copyRabDetail(RabDetail d,
          {List<RabItem>? items, int? version, RabModel? rab}) =>
      RabDetail(
        rab: rab ?? d.rab,
        items: items ?? d.items,
        myRole: d.myRole,
        canEditNow: d.canEditNow,
        hasPendingEditRequest: d.hasPendingEditRequest,
        pendingEditRequests: d.pendingEditRequests,
        editors: d.editors,
        activeEditors: d.activeEditors,
        version: version ?? d.version,
      );

  /// Simpan satu baris RAB secara live. Mengembalikan baris versi server,
  /// atau `null` bila gagal (lihat [error]). Baris kosong tidak disimpan.
  Future<RabItem?> upsertRabItem({
    required String orgId,
    required String rabId,
    required RabItem item,
  }) async {
    if (!_canEditCachedRab(orgId, rabId)) {
      _deny('Izin edit RAB belum diberikan Admin Grup.');
      return null;
    }
    try {
      final res = await _api.upsertRabItem(
        orgId: orgId,
        rabId: rabId,
        itemId: item.id,
        item: item.toJson(),
      );
      final saved = RabItem.fromJson(jsonMap(res['item']));
      _applyRabItem(rabId, saved, jsonInt(res, ['version']),
          replacedId: item.id);
      notifyListeners();
      return saved;
    } catch (e) {
      _error = _clean(e);
      notifyListeners();
      return null;
    }
  }

  Future<bool> deleteRabItem({
    required String orgId,
    required String rabId,
    required String itemId,
  }) async {
    if (!_canEditCachedRab(orgId, rabId)) {
      return _deny('Izin edit RAB belum diberikan Admin Grup.');
    }
    return _guarded('rab_del_$itemId', () async {
      final res =
          await _api.deleteRabItem(orgId: orgId, rabId: rabId, itemId: itemId);
      final d = _rabDetails[rabId];
      if (d != null) {
        _rabDetails[rabId] = _copyRabDetail(d,
            items: d.items.where((i) => i.id != itemId).toList(),
            version: jsonInt(res, ['version'], fallback: d.version));
      }
    });
  }

  /// Admin memfinalisasi (kunci untuk semua) atau membuka kembali RAB.
  Future<bool> setRabFinalized({
    required String orgId,
    required String rabId,
    required bool finalized,
  }) async {
    final role = _rabDetails[rabId]?.myRole ?? roleIn(orgId);
    if (!OrgPermissions.canFinalizeRab(role)) {
      return _deny('Hanya Admin Grup yang dapat memfinalisasi RAB.');
    }
    return _guarded('rab_status_$rabId', () async {
      await _api.setRabStatus(
        orgId: orgId,
        rabId: rabId,
        status: finalized ? 'finalized' : 'draft',
      );
      await Future.wait([
        loadRabDetail(orgId: orgId, rabId: rabId),
        loadRabs(orgId),
      ]);
    });
  }

  // ─────────────────────────── Chat Grup ───────────────────────────

  /// Muat chat grup. `incremental` hanya mengambil pesan setelah pesan
  /// terakhir. Mengembalikan `true` bila ada pesan baru.
  Future<bool> loadChat(String orgId, {bool incremental = false}) async {
    final current = _chats[orgId] ?? const <OrgChatMessage>[];
    final lastServerId = current
        .where((m) => m.serverId > 0)
        .fold<int>(0, (mx, m) => m.serverId > mx ? m.serverId : mx);
    try {
      final res = await _api.getOrganizationChat(
        orgId: orgId,
        afterId: incremental && lastServerId > 0 ? '$lastServerId' : null,
      );
      final incoming = jsonMapList(res['data'])
          .map(OrgChatMessage.fromJson)
          .toList();
      final merged = incremental ? [...current] : <OrgChatMessage>[
        // Pertahankan pesan lokal yang belum terkirim saat muat penuh.
        ...current.where((m) => m.serverId == 0),
      ];
      final known = merged.map((m) => m.id).toSet();
      var hasNew = false;
      for (final m in incoming) {
        if (known.add(m.id)) {
          merged.add(m);
          hasNew = true;
        }
      }
      merged.sort(_chatOrder);
      _chats[orgId] = merged;
      _markChatRead(orgId);
      if (!incremental) _error = null;
      notifyListeners();
      return hasNew || !incremental;
    } catch (e) {
      if (!incremental) {
        _error = _clean(e);
        notifyListeners();
      }
      debugPrint('[OrganizationProvider] loadChat error: $e');
      return false;
    }
  }

  static int _chatOrder(OrgChatMessage a, OrgChatMessage b) {
    // Pesan lokal (belum punya id server) selalu di paling bawah.
    if ((a.serverId == 0) != (b.serverId == 0)) return a.serverId == 0 ? 1 : -1;
    if (a.serverId != 0) return a.serverId.compareTo(b.serverId);
    return a.createdAt.compareTo(b.createdAt);
  }

  void _markChatRead(String orgId) {
    final idx = _organizations.indexWhere((o) => o.id == orgId);
    if (idx != -1 && _organizations[idx].unreadChatCount != 0) {
      _organizations[idx] = _organizations[idx].copyWith(unreadChatCount: 0);
    }
  }

  /// Kirim pesan dengan tampilan optimistis; gagal -> ditandai & bisa diulang.
  Future<bool> sendChat({
    required String orgId,
    required String message,
    String? retryLocalId,
  }) async {
    final text = message.trim();
    if (text.isEmpty) return false;
    if (!OrgPermissions.canChat(roleIn(orgId))) {
      return _deny('Mode pengawasan admin: tidak dapat mengirim pesan.');
    }
    if (text.length > 1000) return _deny('Pesan maksimal 1000 karakter.');
    final list = [...(_chats[orgId] ?? const <OrgChatMessage>[])];
    if (retryLocalId != null) list.removeWhere((m) => m.id == retryLocalId);
    final localId = 'local_${DateTime.now().microsecondsSinceEpoch}';
    list.add(OrgChatMessage(
      id: localId,
      message: text,
      isMine: true,
      senderName: 'Kamu',
      createdAt: DateTime.now(),
      isPending: true,
    ));
    _chats[orgId] = list;
    notifyListeners();
    try {
      final res = await _api.sendOrganizationChat(orgId: orgId, message: text);
      final sent = OrgChatMessage.fromJson(jsonMap(res['message']));
      final after = [...(_chats[orgId] ?? const <OrgChatMessage>[])]
        ..removeWhere((m) => m.id == localId);
      if (sent.id.isNotEmpty && !after.any((m) => m.id == sent.id)) {
        after.add(sent);
      }
      after.sort(_chatOrder);
      _chats[orgId] = after;
      notifyListeners();
      return true;
    } catch (e) {
      _error = _clean(e);
      _chats[orgId] = [
        for (final m in _chats[orgId] ?? const <OrgChatMessage>[])
          m.id == localId ? m.copyWith(isPending: false, isFailed: true) : m,
      ];
      notifyListeners();
      return false;
    }
  }

  /// Buang pesan lokal yang gagal terkirim.
  void discardFailedChat(String orgId, String localId) {
    _chats[orgId] = [
      for (final m in _chats[orgId] ?? const <OrgChatMessage>[])
        if (m.id != localId) m,
    ];
    notifyListeners();
  }

  @visibleForTesting
  void setOrganizationsForTest(List<OrganizationModel> items) {
    _organizations = List.of(items);
    notifyListeners();
  }

  @visibleForTesting
  void setDetailForTest(OrganizationDetail detail) {
    _details[detail.organization.id] = detail;
    notifyListeners();
  }

  @visibleForTesting
  void setRabDetailForTest(RabDetail detail) {
    _rabDetails[detail.rab.id] = detail;
    notifyListeners();
  }

  void clearLocalSession() {
    _organizations = [];
    _details.clear();
    _expenses.clear();
    _rabs.clear();
    _rabDetails.clear();
    _chats.clear();
    _inFlight.clear();
    _error = null;
    notifyListeners();
  }
}
