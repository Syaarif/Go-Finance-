import 'package:flutter/foundation.dart';
import 'package:go_finance/core/services/aws_api_service.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';

/// Aturan RBAC grup organisasi. Dipakai oleh UI (menampilkan tombol) dan oleh
/// provider (menolak aksi) agar tidak ada celah meski tombol dimanipulasi.
class OrgPermissions {
  OrgPermissions._();

  static bool isAdmin(String? role) =>
      OrgRoles.normalize(role) == OrgRoles.groupAdmin;

  /// `+ Isi Saldo` hanya untuk Group Admin.
  static bool canDeposit(String? role) => isAdmin(role);

  /// Semua anggota boleh mengajukan pengeluaran.
  static bool canRequestExpense(String? role) => true;

  static bool canReviewExpense(String? role, OrgExpense expense) =>
      isAdmin(role) && expense.status == ExpenseStatus.pending;

  static bool canRequestUndo(OrgExpense expense) =>
      expense.status == ExpenseStatus.approved;

  static bool canReviewUndo(String? role, OrgExpense expense) =>
      isAdmin(role) && expense.status == ExpenseStatus.undoPending;

  static bool canManageMembers(String? role) => isAdmin(role);

  static bool canEditRab(String? role, {required bool canEditNow}) =>
      isAdmin(role) || canEditNow;

  static bool canRequestRabEdit(
    String? role, {
    required bool canEditNow,
    required bool hasPendingRequest,
  }) =>
      !isAdmin(role) && !canEditNow && !hasPendingRequest;

  static bool canReviewRabEdit(String? role) => isAdmin(role);

  static bool canFinalizeRab(String? role) => isAdmin(role);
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
      if (idx != -1) _organizations[idx] = detail.organization;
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
    if (!OrgPermissions.canRequestUndo(expense)) {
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

  Future<RabDetail?> loadRabDetail({
    required String orgId,
    required String rabId,
  }) async {
    try {
      final res = await _api.getRabDetail(orgId: orgId, rabId: rabId);
      final detail = RabDetail.fromJson(res);
      _rabDetails[rabId] = detail;
      _error = null;
      notifyListeners();
      return detail;
    } catch (e) {
      _error = _clean(e);
      debugPrint('[OrganizationProvider] loadRabDetail error: $e');
      notifyListeners();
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
            hasPendingRequest: d.hasPendingEditRequest)) {
      return _deny('Izin edit tidak perlu diminta atau masih menunggu.');
    }
    if (reason.trim().isEmpty) return _deny('Alasan kebutuhan edit wajib diisi.');
    return _guarded('rab_req_$rabId', () async {
      await _api.requestRabEdit(
          orgId: orgId, rabId: rabId, reason: reason.trim());
      await loadRabDetail(orgId: orgId, rabId: rabId);
    });
  }

  Future<bool> respondRabEdit({
    required String orgId,
    required String rabId,
    required int requestId,
    required bool approve,
  }) async {
    final role = _rabDetails[rabId]?.myRole ?? roleIn(orgId);
    if (!OrgPermissions.canReviewRabEdit(role)) {
      return _deny('Hanya Admin Grup yang dapat memberi izin edit.');
    }
    return _guarded('rab_resp_$requestId', () async {
      await _api.respondRabEdit(
        orgId: orgId,
        rabId: rabId,
        requestId: requestId,
        action: approve ? 'approve' : 'reject',
      );
      await loadRabDetail(orgId: orgId, rabId: rabId);
    });
  }

  Future<bool> saveRabItems({
    required String orgId,
    required String rabId,
    required List<RabItem> items,
    bool finalize = false,
  }) async {
    final d = _rabDetails[rabId];
    final role = d?.myRole ?? roleIn(orgId);
    if (!OrgPermissions.canEditRab(role, canEditNow: d?.canEditNow ?? false)) {
      return _deny('RAB terkunci. Minta izin edit ke Admin Grup terlebih dahulu.');
    }
    if (finalize && !OrgPermissions.canFinalizeRab(role)) {
      return _deny('Hanya Admin Grup yang dapat memfinalisasi RAB.');
    }
    final cleanItems = items.where((i) => i.itemName.trim().isNotEmpty).toList();
    return _guarded('rab_save_$rabId', () async {
      await _api.saveRabItems(
        orgId: orgId,
        rabId: rabId,
        status: finalize ? 'finalized' : 'draft',
        items: cleanItems.map((i) => i.toJson()).toList(),
      );
      await Future.wait([
        loadRabDetail(orgId: orgId, rabId: rabId),
        loadRabs(orgId),
      ]);
    });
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
    _inFlight.clear();
    _error = null;
    notifyListeners();
  }
}
