import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/core/services/aws_api_service.dart';
import 'package:go_finance/core/services/aws_auth_service.dart';
import 'package:go_finance/features/bills/models/peer_loan.dart';
import 'package:go_finance/features/bills/services/notification_service.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';

/// Mengelola state Pinjaman Teman (Peer Loans).
class PeerLoanProvider extends ChangeNotifier {
  static const _keyLoans = 'gf_peer_loans_v1';
  static const _keySettledRepays = 'gf_settled_peer_loan_repays_v1';

  List<PeerLoan> _loans = [];
  bool _isLoading = false;
  String? _error;
  String _myUserId = '';
  String _myNumericUserId = '';

  List<PeerLoan> get loans => List.unmodifiable(_loans);
  List<PeerLoan> get activeLoans =>
      _loans.where((l) => !l.isPaid).toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  List<PeerLoan> get paidLoans =>
      _loans.where((l) => l.isPaid).toList()
        ..sort((a, b) => (b.paidAt ?? b.createdAt)
            .compareTo(a.paidAt ?? a.createdAt));

  bool get isLoading => _isLoading;
  String? get error => _error;

  PeerLoanProvider() {
    _init();
  }

  Future<void> _init() async {
    final token = await AwsAuthService.instance.getToken();
    if (token != null && token.isNotEmpty) {
      try {
        final parts = token.split('.');
        if (parts.length == 3) {
          final payload = utf8
              .decode(base64Url.decode(base64Url.normalize(parts[1])));
          final map = jsonDecode(payload) as Map<String, dynamic>;
          _myUserId = map['sub']?.toString() ?? '';
        }
      } catch (_) {}

      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_keyLoans);
      if (cached != null) {
        final list = jsonDecode(cached) as List;
        _loans = list
            .map((e) =>
                PeerLoan.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        notifyListeners();
      }
      await refresh();
    }
  }

  Future<void> refresh({TransactionProvider? txProvider}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      try {
        final profile = await AwsApiService.instance.getMyProfile();
        final idVal = profile['user_id'] ?? profile['id'];
        if (idVal != null) {
          _myNumericUserId = idVal.toString();
        }
      } catch (_) {}

      final raw = await AwsApiService.instance.getPeerLoans();
      _loans = raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        final borrowerIdStr = m['borrower_user_id']?.toString() ?? '';
        final borrowerSub = m['borrower_cognito_sub']?.toString() ?? '';
        final isBorrower = m['is_borrower'] == true ||
            borrowerIdStr == _myUserId ||
            (_myNumericUserId.isNotEmpty &&
                borrowerIdStr == _myNumericUserId) ||
            (borrowerSub.isNotEmpty && borrowerSub == _myUserId);
        return PeerLoan(
          id: m['id'].toString(),
          lenderId: m['lender_user_id'].toString(),
          lenderName: m['lender_name']?.toString() ?? 'Pemberi',
          borrowerId: m['borrower_user_id'].toString(),
          borrowerName: m['borrower_name']?.toString() ?? 'Peminjam',
          amount: double.tryParse(m['amount'].toString()) ?? 0.0,
          note: m['note']?.toString() ?? '',
          agreedDays: (m['agreed_days'] as num?)?.toInt() ?? 7,
          dueDate: DateTime.tryParse(m['due_date']?.toString() ?? '') ??
              DateTime.now().add(const Duration(days: 7)),
          referralCode: m['referral_code'].toString(),
          status: m['status'] == 'paid'
              ? PeerLoanStatus.paid
              : PeerLoanStatus.notYetPaid,
          createdAt:
              DateTime.tryParse(m['created_at']?.toString() ?? '') ??
                  DateTime.now(),
          paidAt: m['paid_at'] != null
              ? DateTime.tryParse(m['paid_at'].toString())
              : null,
          isBorrower: isBorrower,
          disputeStatus: PeerLoan.parseDisputeStatus(m),
          disputeProofUrl: m['dispute_proof_url']?.toString(),
          cancellationId: PeerLoan.parseCancellationId(m),
          cancellationStatus: m['cancellation_status']?.toString(),
          cancellationRequestedByMe: _isMine(
            m['cancellation_requested_by'] ?? m['cancel_requested_by'],
            explicitFlag: m['cancellation_requested_by_me'],
          ),
        );
      }).toList();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _keyLoans,
          jsonEncode(_loans.map((l) => l.toJson()).toList()));

      for (final loan in _loans) {
        if (!loan.isPaid && loan.isBorrower) {
          await NotificationService.instance.scheduleLoanReminders(
            loanId: loan.id,
            counterpartyName: loan.lenderName,
            amount: loan.amount,
            dueDate: loan.dueDate,
          );
        }
      }
      if (txProvider != null) {
        await syncLoanTransactions(txProvider);
      }
    } catch (e) {
      _error = e.toString();
      debugPrint('[PeerLoanProvider] refresh error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  bool _isMine(dynamic userId, {dynamic explicitFlag}) {
    if (explicitFlag is bool) return explicitFlag;
    if (explicitFlag != null) {
      final f = explicitFlag.toString().toLowerCase();
      if (f == '1' || f == 'true') return true;
      if (f == '0' || f == 'false') return false;
    }
    final id = userId?.toString() ?? '';
    if (id.isEmpty) return false;
    return id == _myUserId ||
        (_myNumericUserId.isNotEmpty && id == _myNumericUserId);
  }

  /// Tandai pinjaman sedang disengketakan secara lokal setelah laporan terkirim.
  void markDisputed(String loanId) {
    final idx = _loans.indexWhere((l) => l.id == loanId);
    if (idx == -1) return;
    _loans[idx] = _loans[idx].copyWith(disputeStatus: 'disputed');
    notifyListeners();
  }

  /// Sinkronkan status pinjaman ke Recent Transactions & saldo aktif pemberi pinjaman:
  /// ketika pinjaman yang diberikan sudah dilunasi oleh teman, kembalikan dana ke saldo aktif
  /// dan perbarui status keterangan beserta tanggal pelunasan.
  Future<void> syncLoanTransactions(TransactionProvider txProvider) async {
    final prefs = await SharedPreferences.getInstance();
    final settledIds =
        (prefs.getStringList(_keySettledRepays) ?? const <String>[]).toSet();
    bool settledChanged = false;

    for (final loan in _loans) {
      if (loan.isBorrower || !loan.isPaid) continue;

      final paidDate = loan.paidAt ?? DateTime.now();
      final formattedPaidDate = DateFormat('d MMM yyyy', 'id_ID').format(paidDate);
      final paidStatusText =
          'sudah dilunasi oleh ${loan.borrowerName} ($formattedPaidDate)';

      final lendTxId = 'peer_loan_lend_${loan.id}';
      txProvider.updateTransactionDetails(
        lendTxId,
        subtitle: paidStatusText,
        note: paidStatusText,
      );

      final repayTxId = 'peer_loan_repay_${loan.id}';
      final alreadyHasRepayTx =
          txProvider.allTransactions.any((t) => t.id == repayTxId);
      if (!settledIds.contains(loan.id) && !alreadyHasRepayTx) {
        txProvider.addTransaction(
          TransactionModel(
            id: repayTxId,
            title: 'Pelunasan dari ${loan.borrowerName}',
            subtitle: paidStatusText,
            amount: loan.amount,
            type: TransactionType.pemasukan,
            category: TransactionCategory.transfer,
            date: paidDate,
            note: paidStatusText,
          ),
        );
        settledIds.add(loan.id);
        settledChanged = true;
      } else if (!settledIds.contains(loan.id) && alreadyHasRepayTx) {
        settledIds.add(loan.id);
        settledChanged = true;
      }
    }

    if (settledChanged) {
      await prefs.setStringList(_keySettledRepays, settledIds.toList());
    }
  }

  /// Pemberi pinjaman membuat tagihan pinjaman baru kepada teman.
  Future<String?> createLoan({
    required String borrowerUserId,
    String? borrowerName,
    required double amount,
    required int agreedDays,
    String note = '',
    TransactionProvider? txProvider,
  }) async {
    try {
      final result = await AwsApiService.instance.createPeerLoan(
        borrowerUserId: borrowerUserId,
        amount: amount,
        agreedDays: agreedDays,
        note: note,
      );
      final referralCode = result['referral_code']?.toString();
      final loanId = result['id']?.toString() ?? '';
      if (txProvider != null) {
        final targetName =
            (borrowerName != null && borrowerName.trim().isNotEmpty)
                ? borrowerName.trim()
                : 'Teman';
        final statusText = 'belum dilunasi oleh $targetName';
        final extraNote = note.trim().isNotEmpty ? ' • ${note.trim()}' : '';
        txProvider.addTransaction(
          TransactionModel(
            id: 'peer_loan_lend_$loanId',
            title: 'Pinjaman ke $targetName',
            subtitle: statusText,
            amount: amount,
            type: TransactionType.pengeluaran,
            category: TransactionCategory.transfer,
            date: DateTime.now(),
            note: '$statusText$extraNote',
          ),
        );
      }
      // Schedule notifications for the borrower side
      await NotificationService.instance.scheduleLoanReminders(
        loanId: loanId,
        counterpartyName: 'teman',
        amount: amount,
        dueDate: DateTime.now().add(Duration(days: agreedDays)),
      );
      await NotificationService.instance.showInstantBillNotification(
        title: 'Tagihan Pinjaman Dibuat',
        body: 'Teman kamu berhasil membuat pinjaman sebesar Rp ${amount.round()}. Kode referral untuk pelunasan: $referralCode',
      );
      await refresh(txProvider: txProvider);
      return referralCode;
    } catch (e) {
      _error = e.toString();
      debugPrint('[PeerLoanProvider] createLoan error: $e');
      notifyListeners();
      return null;
    }
  }

  /// Peminjam melunasi pinjaman dengan memindai kode referral unik.
  Future<bool> payLoan({
    required String loanId,
    required String referralCode,
    TransactionProvider? txProvider,
  }) async {
    try {
      final targetLoan = _loans.cast<PeerLoan?>().firstWhere(
            (l) => l?.id == loanId,
            orElse: () => null,
          );
      await AwsApiService.instance.payPeerLoan(
        loanId: loanId,
        referralCode: referralCode,
      );
      if (txProvider != null && targetLoan != null) {
        txProvider.addTransaction(
          TransactionModel(
            id: 'loan_pay_${loanId}_${DateTime.now().millisecondsSinceEpoch}',
            title: 'Bayar Pinjaman ${targetLoan.lenderName}',
            subtitle: 'Pelunasan Pinjaman Teman',
            amount: targetLoan.amount,
            type: TransactionType.pengeluaran,
            category: TransactionCategory.tagihan,
            date: DateTime.now(),
            note: 'Pelunasan pinjaman #$loanId (${referralCode.trim()})',
          ),
        );
      }
      await NotificationService.instance.cancelLoanReminders(loanId);
      await NotificationService.instance.showInstantBillNotification(
        title: 'Pinjaman Lunas!',
        body: 'Tagihan pinjaman #$loanId berhasil dilunasi.',
      );
      await refresh(txProvider: txProvider);
      return true;
    } catch (e) {
      _error = e.toString();
      debugPrint('[PeerLoanProvider] payLoan error: $e');
      notifyListeners();
      return false;
    }
  }

  @visibleForTesting
  void setLoansForTest(List<PeerLoan> items) {
    _loans = List<PeerLoan>.from(items);
  }

  Future<void> clearLocalSession() async {
    _loans = [];
    _myUserId = '';
    _myNumericUserId = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLoans);
    notifyListeners();
  }
}
