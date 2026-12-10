import 'package:go_finance/core/utils/json_parse.dart';

/// Role anggota di dalam grup organisasi.
class OrgRoles {
  OrgRoles._();
  static const String groupAdmin = 'group_admin';
  static const String member = 'member';

  /// System Admin Go Finance yang membuka grup dalam mode pengawasan
  /// (hanya-baca, bukan anggota grup).
  static const String systemAdmin = 'system_admin';

  static String normalize(String? raw) {
    final r = (raw ?? '').trim().toLowerCase();
    if (r == 'group_admin' || r == 'admin' || r == 'owner' || r == 'groupadmin') {
      return groupAdmin;
    }
    if (r == 'system_admin' || r == 'systemadmin' || r == 'super_admin') {
      return systemAdmin;
    }
    return member;
  }

  static String label(String role) => switch (normalize(role)) {
        groupAdmin => 'Admin',
        systemAdmin => 'System Admin',
        _ => 'Anggota',
      };
}

/// Status grup organisasi.
enum OrganizationStatus { pendingApproval, active, rejected }

OrganizationStatus parseOrganizationStatus(String raw) {
  final s = raw.trim().toLowerCase();
  if (s == 'active' || s == 'approved') return OrganizationStatus.active;
  if (s == 'rejected' || s == 'declined') return OrganizationStatus.rejected;
  return OrganizationStatus.pendingApproval;
}

class OrganizationModel {
  final String id;
  final String name;
  final String orgType;
  final String description;
  final OrganizationStatus status;
  final String rawStatus;
  final String myRole;
  final int memberCount;
  final double treasuryBalance;
  final double totalDeposit;
  final double totalExpense;
  final String? proofUrl;
  final String creatorName;
  final String creatorUsername;
  final String? rejectReason;
  final DateTime? createdAt;
  final int unreadChatCount;

  const OrganizationModel({
    required this.id,
    required this.name,
    this.orgType = '',
    this.description = '',
    this.status = OrganizationStatus.pendingApproval,
    this.rawStatus = 'pending_admin_approval',
    this.myRole = OrgRoles.member,
    this.memberCount = 0,
    this.treasuryBalance = 0,
    this.totalDeposit = 0,
    this.totalExpense = 0,
    this.proofUrl,
    this.creatorName = '',
    this.creatorUsername = '',
    this.rejectReason,
    this.createdAt,
    this.unreadChatCount = 0,
  });

  bool get isActive => status == OrganizationStatus.active;
  bool get isPending => status == OrganizationStatus.pendingApproval;
  bool get isRejected => status == OrganizationStatus.rejected;
  bool get isGroupAdmin => myRole == OrgRoles.groupAdmin;

  /// `true` bila dibuka System Admin dalam mode pengawasan (hanya-baca).
  bool get isOversight => myRole == OrgRoles.systemAdmin;
  String get initials => initialsOf(name, fallback: 'OR');

  String get statusLabel => switch (status) {
        OrganizationStatus.active => 'ACTIVE',
        OrganizationStatus.rejected => 'REJECTED',
        OrganizationStatus.pendingApproval => 'PENDING_ADMIN_APPROVAL',
      };

  OrganizationModel copyWith({
    double? treasuryBalance,
    int? memberCount,
    String? myRole,
    double? totalDeposit,
    double? totalExpense,
    int? unreadChatCount,
  }) =>
      OrganizationModel(
        id: id,
        name: name,
        orgType: orgType,
        description: description,
        status: status,
        rawStatus: rawStatus,
        myRole: myRole ?? this.myRole,
        memberCount: memberCount ?? this.memberCount,
        treasuryBalance: treasuryBalance ?? this.treasuryBalance,
        totalDeposit: totalDeposit ?? this.totalDeposit,
        totalExpense: totalExpense ?? this.totalExpense,
        proofUrl: proofUrl,
        creatorName: creatorName,
        creatorUsername: creatorUsername,
        rejectReason: rejectReason,
        createdAt: createdAt,
        unreadChatCount: unreadChatCount ?? this.unreadChatCount,
      );

  factory OrganizationModel.fromJson(Map<String, dynamic> json) {
    final rawStatus = jsonString(json, ['status', 'org_status', 'orgStatus'],
        fallback: 'pending_admin_approval');
    return OrganizationModel(
      id: jsonString(json, ['id', 'org_id', 'orgId', 'organization_id']),
      name: jsonString(json, ['name', 'org_name', 'orgName'],
          fallback: 'Organisasi'),
      orgType: jsonString(json, ['org_type', 'orgType', 'type']),
      description: jsonString(json, ['description', 'desc']),
      status: parseOrganizationStatus(rawStatus),
      rawStatus: rawStatus,
      myRole: OrgRoles.normalize(
          jsonStringOrNull(json, ['my_role', 'myRole', 'role'])),
      memberCount:
          jsonInt(json, ['member_count', 'memberCount', 'members_count']),
      treasuryBalance: jsonDouble(
          json, ['treasury_balance', 'treasuryBalance', 'balance']),
      totalDeposit: jsonDouble(json, [
        'total_deposit',
        'totalDeposit',
        'total_in',
        'totalIn',
      ]),
      totalExpense: jsonDouble(json, [
        'total_expense',
        'totalExpense',
        'total_out',
        'totalOut',
      ]),
      proofUrl: jsonStringOrNull(json, ['proof_url', 'proofUrl']),
      creatorName: jsonString(json, [
        'creator_name',
        'creatorName',
        'created_by_name',
        'requester_name',
        'full_name',
      ]),
      creatorUsername: jsonString(json, [
        'creator_email',
        'creatorEmail',
        'creator_username',
        'email',
      ]),
      rejectReason: jsonStringOrNull(
          json, ['reject_reason', 'rejectReason', 'admin_reason', 'reason']),
      createdAt: jsonDate(json, ['created_at', 'createdAt']),
      unreadChatCount:
          jsonInt(json, ['unread_chat_count', 'unreadChatCount']),
    );
  }
}

class OrgMember {
  final String userId;
  final String name;
  final String email;
  final String role;
  final DateTime? joinedAt;

  const OrgMember({
    required this.userId,
    required this.name,
    this.email = '',
    this.role = OrgRoles.member,
    this.joinedAt,
  });

  bool get isGroupAdmin => role == OrgRoles.groupAdmin;
  String get initials => initialsOf(name);

  factory OrgMember.fromJson(Map<String, dynamic> json) {
    final email = jsonString(json, ['email', 'user_email', 'userEmail']);
    final name = jsonString(json, ['full_name', 'fullName', 'name', 'user_name'],
        fallback: email.isNotEmpty ? email.split('@').first : 'Anggota');
    return OrgMember(
      userId: jsonString(json, ['user_id', 'userId', 'id', 'cognito_sub']),
      name: name,
      email: email,
      role: OrgRoles.normalize(jsonStringOrNull(json, ['role', 'member_role'])),
      joinedAt: jsonDate(json, ['joined_at', 'joinedAt', 'created_at']),
    );
  }
}

/// Jenis mutasi kas organisasi.
enum TreasuryLogType { deposit, expense, undoRefund, other }

class TreasuryLog {
  final String id;
  final TreasuryLogType type;
  final String rawType;
  final double amount;
  final String note;
  final String actorName;
  final double? balanceAfter;
  final DateTime? createdAt;

  const TreasuryLog({
    required this.id,
    required this.type,
    this.rawType = '',
    required this.amount,
    this.note = '',
    this.actorName = '',
    this.balanceAfter,
    this.createdAt,
  });

  /// `true` untuk kas masuk (setoran & pengembalian undo).
  bool get isInflow =>
      type == TreasuryLogType.deposit ||
      type == TreasuryLogType.undoRefund ||
      (type == TreasuryLogType.other && amount >= 0);

  String get typeLabel => switch (type) {
        TreasuryLogType.deposit => 'Setoran Kas',
        TreasuryLogType.expense => 'Pengeluaran',
        TreasuryLogType.undoRefund => 'Pengembalian Undo',
        TreasuryLogType.other => 'Mutasi Kas',
      };

  factory TreasuryLog.fromJson(Map<String, dynamic> json) {
    final raw = jsonString(json, ['type', 'log_type', 'logType', 'action'])
        .toLowerCase();
    final type = switch (raw) {
      'deposit' || 'in' || 'topup' => TreasuryLogType.deposit,
      'expense' || 'out' || 'withdraw' => TreasuryLogType.expense,
      'undo_refund' ||
      'undo' ||
      'refund' ||
      'undo_return' =>
        TreasuryLogType.undoRefund,
      _ => TreasuryLogType.other,
    };
    final hasBalance = pickJson(json, ['balance_after', 'balanceAfter']) != null;
    return TreasuryLog(
      id: jsonString(json, ['id', 'log_id']),
      type: type,
      rawType: raw,
      amount: jsonDouble(json, ['amount']).abs(),
      note: jsonString(json, ['note', 'description']),
      actorName: jsonString(json, [
        'actor_name',
        'actorName',
        'created_by_name',
        'full_name',
        'user_name',
      ]),
      balanceAfter: hasBalance
          ? jsonDouble(json, ['balance_after', 'balanceAfter'])
          : null,
      createdAt: jsonDate(json, ['created_at', 'createdAt']),
    );
  }
}

/// Status siklus hidup pengajuan pengeluaran kas.
enum ExpenseStatus { pending, approved, rejected, undoPending, undone }

ExpenseStatus parseExpenseStatus(String raw) {
  final s = raw.trim().toLowerCase();
  switch (s) {
    case 'approved':
      return ExpenseStatus.approved;
    case 'rejected':
      return ExpenseStatus.rejected;
    case 'undo_pending':
    case 'undo_requested':
      return ExpenseStatus.undoPending;
    case 'undone':
    case 'undo_approved':
    case 'reverted':
    case 'cancelled':
      return ExpenseStatus.undone;
    default:
      return ExpenseStatus.pending;
  }
}

class OrgExpense {
  final String id;
  final String orgId;
  final String requesterId;
  final String requesterName;
  final double amount;
  final String category;
  final String description;
  final String? proofUrl;
  final ExpenseStatus status;
  final String? reviewNote;
  final String? undoReason;
  final String reviewerName;
  final DateTime? createdAt;
  final DateTime? reviewedAt;

  const OrgExpense({
    required this.id,
    this.orgId = '',
    this.requesterId = '',
    required this.requesterName,
    required this.amount,
    this.category = '',
    this.description = '',
    this.proofUrl,
    this.status = ExpenseStatus.pending,
    this.reviewNote,
    this.undoReason,
    this.reviewerName = '',
    this.createdAt,
    this.reviewedAt,
  });

  String get statusLabel => switch (status) {
        ExpenseStatus.pending => 'Menunggu Persetujuan',
        ExpenseStatus.approved => 'Disetujui',
        ExpenseStatus.rejected => 'Ditolak',
        ExpenseStatus.undoPending => 'Menunggu Undo',
        ExpenseStatus.undone => 'Dibatalkan (Undo)',
      };

  String get initials => initialsOf(requesterName);

  String get proofFileName {
    final url = proofUrl;
    if (url == null || url.isEmpty) return '';
    final path = Uri.tryParse(url)?.path ?? url;
    final name = path.split('/').where((p) => p.isNotEmpty).lastOrNull ?? '';
    return name.isEmpty ? 'bukti_pengeluaran.jpg' : Uri.decodeComponent(name);
  }

  factory OrgExpense.fromJson(Map<String, dynamic> json) {
    return OrgExpense(
      id: jsonString(json, ['id', 'expense_id', 'expenseId']),
      orgId: jsonString(json, ['org_id', 'orgId', 'organization_id']),
      requesterId:
          jsonString(json, ['requester_id', 'requesterId', 'requested_by']),
      requesterName: jsonString(
          json, ['requester_name', 'requesterName', 'full_name', 'user_name'],
          fallback: 'Anggota'),
      amount: jsonDouble(json, ['amount']),
      category: jsonString(json, ['category']),
      description: jsonString(json, ['description', 'note']),
      proofUrl: jsonStringOrNull(json, ['proof_url', 'proofUrl']),
      status: parseExpenseStatus(jsonString(json, ['status'])),
      reviewNote: jsonStringOrNull(json, ['review_note', 'reviewNote']),
      undoReason: jsonStringOrNull(json, ['undo_reason', 'undoReason']),
      reviewerName:
          jsonString(json, ['reviewer_name', 'reviewerName', 'reviewed_by']),
      createdAt: jsonDate(json, ['created_at', 'createdAt']),
      reviewedAt: jsonDate(json, ['reviewed_at', 'reviewedAt', 'updated_at']),
    );
  }
}

class OrganizationDetail {
  final OrganizationModel organization;
  final List<OrgMember> members;
  final List<TreasuryLog> treasuryLogs;

  const OrganizationDetail({
    required this.organization,
    this.members = const [],
    this.treasuryLogs = const [],
  });

  double get totalIn => treasuryLogs
      .where((l) => l.isInflow)
      .fold(0.0, (sum, l) => sum + l.amount);

  double get totalOut => treasuryLogs
      .where((l) => !l.isInflow)
      .fold(0.0, (sum, l) => sum + l.amount);

  factory OrganizationDetail.fromJson(Map<String, dynamic> json) {
    final members =
        jsonMapList(json['members']).map(OrgMember.fromJson).toList();
    var org = OrganizationModel.fromJson(jsonMap(json['organization']));
    if (org.memberCount == 0 && members.isNotEmpty) {
      org = org.copyWith(memberCount: members.length);
    }
    return OrganizationDetail(
      organization: org,
      members: members,
      treasuryLogs:
          jsonMapList(json['treasury_logs'] ?? json['treasuryLogs'])
              .map(TreasuryLog.fromJson)
              .toList(),
    );
  }
}

// ─────────────────────────── RAB ───────────────────────────

class RabModel {
  final String id;
  final String orgId;
  final String eventName;
  final DateTime? eventDate;
  final String description;
  final String status;
  final double totalBudget;
  final String createdByName;
  final DateTime? updatedAt;

  const RabModel({
    required this.id,
    this.orgId = '',
    required this.eventName,
    this.eventDate,
    this.description = '',
    this.status = 'draft',
    this.totalBudget = 0,
    this.createdByName = '',
    this.updatedAt,
  });

  bool get isFinalized => status.toLowerCase() == 'finalized';

  factory RabModel.fromJson(Map<String, dynamic> json) => RabModel(
        id: jsonString(json, ['id', 'rab_id', 'rabId']),
        orgId: jsonString(json, ['org_id', 'orgId']),
        eventName: jsonString(json, ['event_name', 'eventName', 'name'],
            fallback: 'Kegiatan'),
        eventDate: jsonDate(json, ['event_date', 'eventDate']),
        description: jsonString(json, ['description']),
        status: jsonString(json, ['status'], fallback: 'draft'),
        totalBudget: jsonDouble(
            json, ['total_budget', 'totalBudget', 'total_amount', 'total']),
        createdByName:
            jsonString(json, ['created_by_name', 'createdByName', 'full_name']),
        updatedAt: jsonDate(json, ['updated_at', 'updatedAt', 'created_at']),
      );
}

class RabItem {
  /// ID baris di server; `null` untuk baris baru yang belum tersimpan.
  final String? id;
  final String itemName;
  final String category;
  final double qty;
  final String unit;
  final double unitPrice;
  final String notes;
  final String updatedByName;
  final DateTime? updatedAt;

  const RabItem({
    this.id,
    required this.itemName,
    this.category = '',
    this.qty = 1,
    this.unit = 'pcs',
    this.unitPrice = 0,
    this.notes = '',
    this.updatedByName = '',
    this.updatedAt,
  });

  double get subtotal => qty * unitPrice;

  /// Dua baris dianggap sama isinya (abaikan metadata editor).
  bool sameContentAs(RabItem o) =>
      itemName == o.itemName &&
      category == o.category &&
      qty == o.qty &&
      unit == o.unit &&
      unitPrice == o.unitPrice &&
      notes == o.notes;

  Map<String, dynamic> toJson() => {
        'item_name': itemName,
        'category': category,
        'qty': qty == qty.roundToDouble() ? qty.toInt() : qty,
        'unit': unit,
        'unit_price': unitPrice,
        'notes': notes,
      };

  factory RabItem.fromJson(Map<String, dynamic> json) => RabItem(
        id: jsonStringOrNull(json, ['id', 'item_id', 'itemId']),
        itemName: jsonString(json, ['item_name', 'itemName', 'name']),
        category: jsonString(json, ['category']),
        qty: jsonDouble(json, ['qty', 'quantity'], fallback: 1),
        unit: jsonString(json, ['unit'], fallback: 'pcs'),
        unitPrice: jsonDouble(json, ['unit_price', 'unitPrice', 'price']),
        notes: jsonString(json, ['notes', 'note']),
        updatedByName:
            jsonString(json, ['updated_by_name', 'updatedByName']),
        updatedAt: jsonDate(json, ['updated_at', 'updatedAt']),
      );

  static double totalOf(Iterable<RabItem> items) =>
      items.fold(0.0, (sum, i) => sum + i.subtotal);
}

class RabEditRequest {
  final int id;
  final String requesterId;
  final String requesterName;
  final String reason;
  final String status;
  final DateTime? createdAt;

  const RabEditRequest({
    required this.id,
    this.requesterId = '',
    required this.requesterName,
    required this.reason,
    this.status = 'pending',
    this.createdAt,
  });

  String get initials => initialsOf(requesterName);

  factory RabEditRequest.fromJson(Map<String, dynamic> json) => RabEditRequest(
        id: jsonInt(json, ['id', 'request_id', 'requestId']),
        requesterId: jsonString(json, ['requester_id', 'requesterId', 'user_id']),
        requesterName: jsonString(
            json, ['requester_name', 'requesterName', 'full_name', 'user_name'],
            fallback: 'Anggota'),
        reason: jsonString(json, ['reason']),
        status: jsonString(json, ['status'], fallback: 'pending'),
        createdAt: jsonDate(json, ['created_at', 'createdAt']),
      );
}

/// Anggota yang sedang membuka editor RAB (indikator live).
class RabActiveEditor {
  final String userId;
  final String name;
  final bool isMe;

  const RabActiveEditor({
    required this.userId,
    required this.name,
    this.isMe = false,
  });

  String get initials => initialsOf(name);

  factory RabActiveEditor.fromJson(Map<String, dynamic> json) =>
      RabActiveEditor(
        userId: jsonString(json, ['user_id', 'userId']),
        name: jsonString(json, ['name', 'full_name'], fallback: 'Anggota'),
        isMe: jsonBool(json, ['is_me', 'isMe']),
      );
}

class RabDetail {
  final RabModel rab;
  final List<RabItem> items;
  final String myRole;

  /// Dihitung server: admin grup, atau member dengan izin aktif, dan RAB
  /// belum final.
  final bool canEditNow;
  final bool hasPendingEditRequest;
  final List<RabEditRequest> pendingEditRequests;

  /// Anggota yang sedang memegang izin edit (bisa dicabut admin).
  final List<RabEditRequest> editors;
  final List<RabActiveEditor> activeEditors;
  final int version;

  const RabDetail({
    required this.rab,
    this.items = const [],
    this.myRole = OrgRoles.member,
    this.canEditNow = false,
    this.hasPendingEditRequest = false,
    this.pendingEditRequests = const [],
    this.editors = const [],
    this.activeEditors = const [],
    this.version = 0,
  });

  bool get isGroupAdmin => myRole == OrgRoles.groupAdmin;
  bool get isOversight => myRole == OrgRoles.systemAdmin;
  double get total => RabItem.totalOf(items);

  /// Anggota lain (bukan saya) yang sedang mengedit.
  List<RabActiveEditor> get otherActiveEditors =>
      activeEditors.where((e) => !e.isMe).toList();

  factory RabDetail.fromJson(Map<String, dynamic> json) => RabDetail(
        rab: RabModel.fromJson(jsonMap(json['rab'])),
        items: jsonMapList(json['items']).map(RabItem.fromJson).toList(),
        myRole:
            OrgRoles.normalize(jsonStringOrNull(json, ['my_role', 'myRole'])),
        canEditNow: jsonBool(json, ['can_edit_now', 'canEditNow']),
        hasPendingEditRequest: jsonBool(
            json, ['has_pending_edit_request', 'hasPendingEditRequest']),
        pendingEditRequests:
            jsonMapList(json['pending_edit_requests'] ??
                    json['pendingEditRequests'])
                .map(RabEditRequest.fromJson)
                .toList(),
        editors: jsonMapList(json['editors'])
            .map(RabEditRequest.fromJson)
            .toList(),
        activeEditors: jsonMapList(
                json['active_editors'] ?? json['activeEditors'])
            .map(RabActiveEditor.fromJson)
            .toList(),
        version: jsonInt(json, ['version'],
            fallback: jsonInt(jsonMap(json['rab']), ['version'])),
      );
}

// ─────────────────────────── Chat Grup ───────────────────────────

class OrgChatMessage {
  final String id;
  final String senderUserId;
  final String senderName;
  final String senderRole;
  final String message;

  /// `text` atau `system` (aktivitas grup otomatis).
  final String type;

  /// Jenis aktivitas sistem, mis. `expense_request`, `deposit`, `rab_finalized`.
  final String kind;
  final double? amount;

  /// Referensi aktivitas sistem (untuk membuka detail terkait).
  final String? expenseId;
  final String? rabId;
  final bool isMine;
  final DateTime createdAt;

  /// `true` untuk pesan optimistis yang masih dikirim.
  final bool isPending;

  /// `true` bila pengiriman gagal (bisa dikirim ulang).
  final bool isFailed;

  const OrgChatMessage({
    required this.id,
    this.senderUserId = '',
    this.senderName = '',
    this.senderRole = '',
    required this.message,
    this.type = 'text',
    this.kind = '',
    this.amount,
    this.expenseId,
    this.rabId,
    this.isMine = false,
    required this.createdAt,
    this.isPending = false,
    this.isFailed = false,
  });

  bool get isSystem => type == 'system';
  bool get isFromGroupAdmin => OrgRoles.normalize(senderRole) == OrgRoles.groupAdmin;
  String get initials => initialsOf(senderName);

  /// ID numerik server (pesan lokal/optimistis bernilai 0).
  int get serverId => int.tryParse(id) ?? 0;

  OrgChatMessage copyWith({bool? isPending, bool? isFailed}) => OrgChatMessage(
        id: id,
        senderUserId: senderUserId,
        senderName: senderName,
        senderRole: senderRole,
        message: message,
        type: type,
        kind: kind,
        amount: amount,
        expenseId: expenseId,
        rabId: rabId,
        isMine: isMine,
        createdAt: createdAt,
        isPending: isPending ?? this.isPending,
        isFailed: isFailed ?? this.isFailed,
      );

  factory OrgChatMessage.fromJson(Map<String, dynamic> json) {
    final meta = jsonMap(json['metadata']);
    final hasAmount = meta['amount'] != null;
    return OrgChatMessage(
      id: jsonString(json, ['id', 'message_id']),
      senderUserId: jsonString(json, ['sender_user_id', 'senderUserId']),
      senderName: jsonString(json, ['sender_name', 'senderName'],
          fallback: 'Anggota'),
      senderRole: jsonString(json, ['sender_role', 'senderRole']),
      message: jsonString(json, ['message', 'body']),
      type: jsonString(json, ['message_type', 'type'], fallback: 'text'),
      kind: jsonString(meta, ['kind']),
      amount: hasAmount ? jsonDouble(meta, ['amount']) : null,
      expenseId: jsonStringOrNull(meta, ['expense_id']),
      rabId: jsonStringOrNull(meta, ['rab_id']),
      isMine: jsonBool(json, ['is_mine', 'isMine']),
      createdAt:
          (jsonDate(json, ['created_at', 'createdAt']) ?? DateTime.now())
              .toLocal(),
    );
  }
}
