import 'package:flutter/foundation.dart';
import 'package:go_finance/core/services/aws_api_service.dart';
import 'package:go_finance/features/governance/models/governance_models.dart';

/// State Pusat Bantuan (CS), sengketa pinjaman, pembatalan transaksi,
/// dan antrean governance milik System Admin.
class GovernanceProvider extends ChangeNotifier {
  GovernanceProvider({AwsApiService? api})
      : _api = api ?? AwsApiService.instance;

  final AwsApiService _api;

  List<CsTicket> _tickets = [];
  final Map<String, CsTicketDetail> _ticketDetails = {};
  GovernanceOverview _overview = GovernanceOverview.empty;
  final Set<String> _inFlight = {};

  bool _isLoading = false;
  bool _isLoadingOverview = false;
  String? _error;

  List<CsTicket> get tickets => List.unmodifiable(_tickets);
  CsTicketDetail? ticketDetailOf(String id) => _ticketDetails[id];
  GovernanceOverview get overview => _overview;
  bool get isLoading => _isLoading;
  bool get isLoadingOverview => _isLoadingOverview;
  String? get error => _error;
  bool isBusy(String key) => _inFlight.contains(key);

  int get pendingOrganizationCount => _overview.pendingOrganizations.length;
  int get openDisputeCount => _overview.loanDisputes.length;
  int get openCancellationCount => _overview.openCancellations.length;
  int get openTicketCount => _overview.openTickets.length;

  String _clean(Object e) => e.toString().replaceFirst('Exception: ', '');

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
      debugPrint('[GovernanceProvider] $key error: $e');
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

  // ─────────────────────────── CS Report ───────────────────────────

  Future<void> loadTickets() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final raw = await _api.getCsTickets();
      _tickets = raw
          .whereType<Map>()
          .map((e) => CsTicket.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      _error = _clean(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> createTicket({
    required String category,
    required String subject,
    required String description,
    String? proofS3Key,
  }) async {
    if (subject.trim().isEmpty || description.trim().isEmpty) {
      return _deny('Subjek dan deskripsi laporan wajib diisi.');
    }
    return _guarded('create_ticket', () async {
      await _api.createCsTicket(
        category: category,
        subject: subject.trim(),
        description: description.trim(),
        proofS3Key: proofS3Key,
      );
      await loadTickets();
    });
  }

  Future<CsTicketDetail?> loadTicketDetail(String ticketId) async {
    try {
      final res = await _api.getCsTicketDetail(ticketId);
      final detail = CsTicketDetail.fromJson(res);
      _ticketDetails[ticketId] = detail;
      _error = null;
      notifyListeners();
      return detail;
    } catch (e) {
      _error = _clean(e);
      notifyListeners();
      return null;
    }
  }

  Future<bool> replyTicket({
    required String ticketId,
    required String message,
  }) async {
    if (message.trim().isEmpty) return false;
    final detail = _ticketDetails[ticketId];
    if (detail != null && detail.ticket.isResolved) {
      return _deny('Laporan sudah ditandai selesai.');
    }
    return _guarded('reply_$ticketId', () async {
      await _api.replyCsTicket(ticketId: ticketId, message: message.trim());
      await loadTicketDetail(ticketId);
    });
  }

  // ─────────────────────────── Sengketa Pinjaman ───────────────────────────

  Future<bool> disputeLoan({
    required String loanId,
    required String reason,
    required String proofS3Key,
  }) async {
    if (reason.trim().isEmpty) {
      return _deny('Kronologi / keterangan kendala wajib diisi.');
    }
    if (proofS3Key.trim().isEmpty) {
      return _deny('Bukti transfer wajib diunggah.');
    }
    return _guarded('dispute_$loanId', () async {
      await _api.disputePeerLoan(
        loanId: loanId,
        disputeReason: reason.trim(),
        disputeProofS3Key: proofS3Key,
      );
    });
  }

  // ─────────────────────────── Pembatalan Transaksi ───────────────────────────

  /// Mengajukan pembatalan transaksi approved. Mengembalikan `cancellation_id`
  /// dari server (atau `-1` jika server tidak mengembalikannya), `null` jika gagal.
  Future<int?> requestCancellation({
    required String txId,
    required String txSource,
    required String reason,
    required String proofS3Key,
  }) async {
    if (txSource != 'personal_tx' && txSource != 'peer_loan') {
      _deny('Sumber transaksi tidak dikenal.');
      return null;
    }
    if (reason.trim().isEmpty) {
      _deny('Alasan pembatalan wajib diisi.');
      return null;
    }
    if (proofS3Key.trim().isEmpty) {
      _deny('Bukti konkret wajib diunggah.');
      return null;
    }
    int? cancellationId;
    final ok = await _guarded('cancel_$txSource$txId', () async {
      final res = await _api.requestTransactionCancellation(
        txId: txId,
        txSource: txSource,
        reason: reason.trim(),
        proofS3Key: proofS3Key,
      );
      final raw = res['cancellation_id'] ?? res['id'] ??
          (res['cancellation'] is Map
              ? (res['cancellation'] as Map)['id']
              : null);
      cancellationId = int.tryParse(raw?.toString() ?? '') ?? -1;
    });
    return ok ? cancellationId : null;
  }

  Future<bool> consentCancellation({
    required String txId,
    required int cancellationId,
    required bool approve,
  }) async {
    if (cancellationId <= 0) return _deny('ID pembatalan tidak valid.');
    return _guarded('consent_$cancellationId', () async {
      await _api.consentTransactionCancellation(
        txId: txId,
        cancellationId: cancellationId,
        action: approve ? 'approve' : 'reject',
      );
    });
  }

  // ─────────────────────────── Global Admin ───────────────────────────

  Future<void> loadOverview() async {
    _isLoadingOverview = true;
    _error = null;
    notifyListeners();
    try {
      final res = await _api.getGovernanceOverview();
      _overview = GovernanceOverview.fromJson(res);
    } catch (e) {
      _error = _clean(e);
    } finally {
      _isLoadingOverview = false;
      notifyListeners();
    }
  }

  Future<bool> reviewOrganization({
    required String orgId,
    required bool approve,
    String reason = '',
  }) async {
    if (!approve && reason.trim().isEmpty) {
      return _deny('Alasan penolakan wajib diisi.');
    }
    return _guarded('admin_org_$orgId', () async {
      await _api.adminReviewOrganization(
        orgId: orgId,
        action: approve ? 'approve' : 'reject',
        reason: reason.trim(),
      );
      await loadOverview();
    });
  }

  Future<bool> forceCompleteLoan(String loanId) {
    return _guarded('admin_loan_$loanId', () async {
      await _api.adminForceCompleteLoan(loanId);
      await loadOverview();
    });
  }

  Future<bool> confirmCancellation({
    required TransactionCancellation cancellation,
    required bool approve,
    String adminNote = '',
  }) async {
    if (approve && !cancellation.isDualAgreed) {
      return _deny('Pembatalan belum disetujui kedua pihak.');
    }
    return _guarded('admin_cxl_${cancellation.id}', () async {
      await _api.adminConfirmCancellation(
        cancelId: cancellation.id.toString(),
        action: approve ? 'approve' : 'reject',
        adminNote: adminNote.trim(),
      );
      await loadOverview();
    });
  }

  Future<bool> resolveTicket(String ticketId) {
    return _guarded('admin_cs_$ticketId', () async {
      await _api.adminResolveCsTicket(ticketId);
      await Future.wait([loadOverview(), loadTicketDetail(ticketId)]);
    });
  }

  @visibleForTesting
  void setOverviewForTest(GovernanceOverview overview) {
    _overview = overview;
    notifyListeners();
  }

  void clearLocalSession() {
    _tickets = [];
    _ticketDetails.clear();
    _overview = GovernanceOverview.empty;
    _inFlight.clear();
    _error = null;
    notifyListeners();
  }
}
