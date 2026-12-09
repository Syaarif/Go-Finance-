import 'package:go_finance/core/utils/json_parse.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';

/// Kategori laporan Pusat Bantuan.
class CsCategories {
  CsCategories._();
  static const List<String> all = [
    'Akun & Profil',
    'Transaksi',
    'Tagihan & Utang',
    'Tabungan',
    'Grup Organisasi',
    'Lainnya',
  ];
}

enum CsTicketStatus { open, inProgress, resolved }

CsTicketStatus parseCsTicketStatus(String raw) {
  final s = raw.trim().toLowerCase();
  if (s == 'resolved' || s == 'closed' || s == 'done') {
    return CsTicketStatus.resolved;
  }
  if (s == 'in_progress' || s == 'answered' || s == 'replied') {
    return CsTicketStatus.inProgress;
  }
  return CsTicketStatus.open;
}

class CsTicket {
  final String id;
  final String category;
  final String subject;
  final String description;
  final CsTicketStatus status;
  final String? proofUrl;
  final String userName;
  final String userEmail;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const CsTicket({
    required this.id,
    this.category = '',
    required this.subject,
    this.description = '',
    this.status = CsTicketStatus.open,
    this.proofUrl,
    this.userName = '',
    this.userEmail = '',
    this.createdAt,
    this.updatedAt,
  });

  bool get isResolved => status == CsTicketStatus.resolved;

  /// Kode tiket yang ramah dibaca, mis. `#SUP-2041`.
  String get code => '#SUP-$id';

  String get statusCode => switch (status) {
        CsTicketStatus.open => 'OPEN',
        CsTicketStatus.inProgress => 'IN_PROGRESS',
        CsTicketStatus.resolved => 'RESOLVED',
      };

  String get statusLabel => switch (status) {
        CsTicketStatus.open => 'Menunggu',
        CsTicketStatus.inProgress => 'Diproses',
        CsTicketStatus.resolved => 'Selesai',
      };

  factory CsTicket.fromJson(Map<String, dynamic> json) => CsTicket(
        id: jsonString(json, ['id', 'ticket_id', 'ticketId']),
        category: jsonString(json, ['category']),
        subject: jsonString(json, ['subject', 'title'], fallback: 'Laporan'),
        description: jsonString(json, ['description', 'message']),
        status: parseCsTicketStatus(jsonString(json, ['status'])),
        proofUrl: jsonStringOrNull(json, ['proof_url', 'proofUrl']),
        userName: jsonString(json, ['user_name', 'userName', 'full_name']),
        userEmail: jsonString(json, ['user_email', 'userEmail', 'email']),
        createdAt: jsonDate(json, ['created_at', 'createdAt']),
        updatedAt: jsonDate(json, ['updated_at', 'updatedAt']),
      );
}

class CsMessage {
  final String id;
  final String senderName;
  final String senderRole;
  final String message;
  final DateTime? createdAt;

  const CsMessage({
    required this.id,
    this.senderName = '',
    this.senderRole = 'user',
    required this.message,
    this.createdAt,
  });

  bool get isAdmin {
    final r = senderRole.toLowerCase();
    return r == 'admin' || r == 'system_admin' || r == 'super_admin';
  }

  factory CsMessage.fromJson(Map<String, dynamic> json) {
    var role = jsonString(json, ['sender_role', 'senderRole', 'role'],
        fallback: '');
    if (role.isEmpty) {
      role = jsonBool(json, ['is_admin', 'isAdmin']) ? 'admin' : 'user';
    }
    return CsMessage(
      id: jsonString(json, ['id', 'message_id']),
      senderName: jsonString(
          json, ['sender_name', 'senderName', 'full_name', 'user_name']),
      senderRole: role,
      message: jsonString(json, ['message', 'body', 'content']),
      createdAt: jsonDate(json, ['created_at', 'createdAt']),
    );
  }
}

class CsTicketDetail {
  final CsTicket ticket;
  final List<CsMessage> messages;
  const CsTicketDetail({required this.ticket, this.messages = const []});

  factory CsTicketDetail.fromJson(Map<String, dynamic> json) => CsTicketDetail(
        ticket: CsTicket.fromJson(jsonMap(json['ticket'])),
        messages:
            jsonMapList(json['messages']).map(CsMessage.fromJson).toList(),
      );
}

/// Status persetujuan pihak dalam pembatalan transaksi.
enum ConsentStatus { pending, agreed, rejected }

ConsentStatus parseConsent(dynamic raw) {
  if (raw is bool) return raw ? ConsentStatus.agreed : ConsentStatus.pending;
  final s = (raw ?? '').toString().trim().toLowerCase();
  if (s == 'agreed' || s == 'approved' || s == 'approve' || s == '1' ||
      s == 'true') {
    return ConsentStatus.agreed;
  }
  if (s == 'rejected' || s == 'reject' || s == 'declined') {
    return ConsentStatus.rejected;
  }
  return ConsentStatus.pending;
}

class TransactionCancellation {
  final int id;
  final String txId;
  final String txSource;
  final String reason;
  final String? proofUrl;
  final String status;
  final double amount;
  final String txTitle;
  final String requesterName;
  final String counterpartyName;
  final ConsentStatus partyAConsent;
  final ConsentStatus partyBConsent;
  final String? adminNote;
  final DateTime? createdAt;

  const TransactionCancellation({
    required this.id,
    required this.txId,
    this.txSource = 'personal_tx',
    this.reason = '',
    this.proofUrl,
    this.status = 'pending',
    this.amount = 0,
    this.txTitle = '',
    this.requesterName = '',
    this.counterpartyName = '',
    this.partyAConsent = ConsentStatus.agreed,
    this.partyBConsent = ConsentStatus.pending,
    this.adminNote,
    this.createdAt,
  });

  bool get isPeerLoan => txSource == 'peer_loan';

  /// Pembatalan siap dikonfirmasi admin jika transaksi pribadi atau
  /// kedua pihak sudah setuju.
  bool get isDualAgreed =>
      !isPeerLoan ||
      (partyAConsent == ConsentStatus.agreed &&
          partyBConsent == ConsentStatus.agreed);

  bool get isFinal {
    final s = status.toLowerCase();
    return s == 'approved' ||
        s == 'rejected' ||
        s == 'cancelled_by_admin' ||
        s == 'completed';
  }

  String get code => '#CXL-$id';

  factory TransactionCancellation.fromJson(Map<String, dynamic> json) =>
      TransactionCancellation(
        id: jsonInt(json, ['id', 'cancellation_id', 'cancellationId']),
        txId: jsonString(json, ['tx_id', 'txId', 'transaction_id']),
        txSource:
            jsonString(json, ['tx_source', 'txSource'], fallback: 'personal_tx'),
        reason: jsonString(json, ['reason']),
        proofUrl: jsonStringOrNull(json, ['proof_url', 'proofUrl']),
        status: jsonString(json, ['status'], fallback: 'pending'),
        amount: jsonDouble(json, ['amount', 'tx_amount']),
        txTitle: jsonString(json, ['tx_title', 'txTitle', 'title', 'note']),
        requesterName: jsonString(
            json, ['requester_name', 'requesterName', 'party_a_name']),
        counterpartyName: jsonString(json, [
          'counterparty_name',
          'counterpartyName',
          'party_b_name',
        ]),
        partyAConsent: parseConsent(pickJson(json, [
              'party_a_consent',
              'partyAConsent',
              'requester_consent',
            ]) ??
            'agreed'),
        partyBConsent: parseConsent(pickJson(json, [
          'party_b_consent',
          'partyBConsent',
          'counterparty_consent',
        ])),
        adminNote: jsonStringOrNull(json, ['admin_note', 'adminNote']),
        createdAt: jsonDate(json, ['created_at', 'createdAt']),
      );
}

/// Sengketa pinjaman antar teman yang menunggu keputusan System Admin.
class LoanDispute {
  final String loanId;
  final String lenderName;
  final String borrowerName;
  final double amount;
  final String disputeReason;
  final String? disputeProofUrl;
  final String disputeStatus;
  final String referralCode;
  final DateTime? disputedAt;

  const LoanDispute({
    required this.loanId,
    this.lenderName = '',
    this.borrowerName = '',
    this.amount = 0,
    this.disputeReason = '',
    this.disputeProofUrl,
    this.disputeStatus = 'disputed',
    this.referralCode = '',
    this.disputedAt,
  });

  String get code => '#DSP-$loanId';

  factory LoanDispute.fromJson(Map<String, dynamic> json) => LoanDispute(
        loanId: jsonString(json, ['id', 'loan_id', 'loanId']),
        lenderName:
            jsonString(json, ['lender_name', 'lenderName'], fallback: 'Pemberi'),
        borrowerName: jsonString(json, ['borrower_name', 'borrowerName'],
            fallback: 'Peminjam'),
        amount: jsonDouble(json, ['amount']),
        disputeReason: jsonString(json, ['dispute_reason', 'disputeReason']),
        disputeProofUrl:
            jsonStringOrNull(json, ['dispute_proof_url', 'disputeProofUrl']),
        disputeStatus: jsonString(json, ['dispute_status', 'disputeStatus'],
            fallback: 'disputed'),
        referralCode: jsonString(json, ['referral_code', 'referralCode']),
        disputedAt: jsonDate(
            json, ['disputed_at', 'disputedAt', 'updated_at', 'created_at']),
      );
}

class GovernanceOverview {
  final List<OrganizationModel> organizations;
  final List<LoanDispute> loanDisputes;
  final List<TransactionCancellation> cancellations;
  final List<CsTicket> csTickets;

  const GovernanceOverview({
    this.organizations = const [],
    this.loanDisputes = const [],
    this.cancellations = const [],
    this.csTickets = const [],
  });

  static const empty = GovernanceOverview();

  List<OrganizationModel> get pendingOrganizations =>
      organizations.where((o) => o.isPending).toList();
  List<TransactionCancellation> get openCancellations =>
      cancellations.where((c) => !c.isFinal).toList();
  List<CsTicket> get openTickets =>
      csTickets.where((t) => !t.isResolved).toList();

  factory GovernanceOverview.fromJson(Map<String, dynamic> json) =>
      GovernanceOverview(
        organizations: jsonMapList(json['organizations'])
            .map(OrganizationModel.fromJson)
            .toList(),
        loanDisputes: jsonMapList(json['loan_disputes'] ?? json['loanDisputes'])
            .map(LoanDispute.fromJson)
            .toList(),
        cancellations: jsonMapList(json['transaction_cancellations'] ??
                json['transactionCancellations'])
            .map(TransactionCancellation.fromJson)
            .toList(),
        csTickets: jsonMapList(json['cs_tickets'] ?? json['csTickets'])
            .map(CsTicket.fromJson)
            .toList(),
      );
}
