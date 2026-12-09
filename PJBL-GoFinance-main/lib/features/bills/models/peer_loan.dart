/// Status pembayaran tagihan pinjaman antar teman.
enum PeerLoanStatus { notYetPaid, paid }

/// Model data tagihan pinjaman antar teman dengan masa tenggat & kode referral unik.
class PeerLoan {
  final String id;
  final String lenderId;
  final String lenderName;
  final String borrowerId;
  final String borrowerName;
  final double amount;
  final String note;
  final int agreedDays;
  final DateTime dueDate;
  final String referralCode;
  final PeerLoanStatus status;
  final DateTime createdAt;
  final DateTime? paidAt;

  /// `true` jika pengguna saat ini adalah peminjam (harus membayar balik).
  /// `false` jika pengguna saat ini adalah pemberi pinjaman (meminjamkan uang).
  final bool isBorrower;

  /// Status sengketa: `none`, `disputed` (sedang ditinjau admin), `resolved`.
  final String disputeStatus;
  final String? disputeProofUrl;

  /// Pembatalan transaksi yang sedang berjalan (jika ada).
  final int? cancellationId;
  final String? cancellationStatus;

  /// `true` jika pembatalan diajukan oleh user saat ini (pihak A).
  final bool cancellationRequestedByMe;

  const PeerLoan({
    required this.id,
    required this.lenderId,
    required this.lenderName,
    required this.borrowerId,
    required this.borrowerName,
    required this.amount,
    required this.note,
    required this.agreedDays,
    required this.dueDate,
    required this.referralCode,
    required this.status,
    required this.createdAt,
    this.paidAt,
    required this.isBorrower,
    this.disputeStatus = 'none',
    this.disputeProofUrl,
    this.cancellationId,
    this.cancellationStatus,
    this.cancellationRequestedByMe = false,
  });

  bool get isDisputed => disputeStatus == 'disputed';

  /// Peminjam boleh melapor admin bila belum lunas & belum ada sengketa.
  bool get canReportTransfer =>
      isBorrower && !isPaid && (disputeStatus.isEmpty || disputeStatus == 'none');

  /// Ada permintaan pembatalan dari pihak lain yang menunggu persetujuan saya.
  bool get awaitsMyCancellationConsent =>
      cancellationId != null &&
      cancellationId! > 0 &&
      !cancellationRequestedByMe &&
      const {'pending', 'pending_consent', 'awaiting_consent'}
          .contains((cancellationStatus ?? '').toLowerCase());

  bool get hasActiveCancellation =>
      cancellationId != null &&
      cancellationId! > 0 &&
      !const {'approved', 'rejected', 'cancelled_by_admin', 'completed'}
          .contains((cancellationStatus ?? '').toLowerCase());

  /// Parsing respons API `/loans` (snake_case) beserta field sengketa/pembatalan.
  static String parseDisputeStatus(Map<String, dynamic> m) {
    final raw = (m['dispute_status'] ?? m['disputeStatus'] ?? 'none')
        .toString()
        .trim()
        .toLowerCase();
    return raw.isEmpty || raw == 'null' ? 'none' : raw;
  }

  static int? parseCancellationId(Map<String, dynamic> m) {
    final raw = m['cancellation_id'] ?? m['cancellationId'];
    return raw == null ? null : int.tryParse(raw.toString());
  }

  bool get isPaid => status == PeerLoanStatus.paid;

  DateTime get dateOnly => DateTime(dueDate.year, dueDate.month, dueDate.day);

  int daysRemainingFrom(DateTime referenceDate) {
    final today = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
    );
    return dateOnly.difference(today).inDays;
  }

  bool isOverdueAt(DateTime referenceDate) =>
      !isPaid && daysRemainingFrom(referenceDate) < 0;

  String get counterpartyName => isBorrower ? lenderName : borrowerName;

  PeerLoan copyWith({
    PeerLoanStatus? status,
    DateTime? paidAt,
    String? disputeStatus,
  }) {
    return PeerLoan(
      id: id,
      lenderId: lenderId,
      lenderName: lenderName,
      borrowerId: borrowerId,
      borrowerName: borrowerName,
      amount: amount,
      note: note,
      agreedDays: agreedDays,
      dueDate: dueDate,
      referralCode: referralCode,
      status: status ?? this.status,
      createdAt: createdAt,
      paidAt: paidAt ?? this.paidAt,
      isBorrower: isBorrower,
      disputeStatus: disputeStatus ?? this.disputeStatus,
      disputeProofUrl: disputeProofUrl,
      cancellationId: cancellationId,
      cancellationStatus: cancellationStatus,
      cancellationRequestedByMe: cancellationRequestedByMe,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'lenderId': lenderId,
        'lenderName': lenderName,
        'borrowerId': borrowerId,
        'borrowerName': borrowerName,
        'amount': amount,
        'note': note,
        'agreedDays': agreedDays,
        'dueDate': dueDate.toIso8601String(),
        'referralCode': referralCode,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'paidAt': paidAt?.toIso8601String(),
        'isBorrower': isBorrower,
        'disputeStatus': disputeStatus,
        if (disputeProofUrl != null) 'disputeProofUrl': disputeProofUrl,
        if (cancellationId != null) 'cancellationId': cancellationId,
        if (cancellationStatus != null) 'cancellationStatus': cancellationStatus,
        'cancellationRequestedByMe': cancellationRequestedByMe,
      };

  factory PeerLoan.fromJson(Map<String, dynamic> json) {
    return PeerLoan(
      id: json['id'].toString(),
      lenderId: json['lenderId'].toString(),
      lenderName: json['lenderName']?.toString() ?? 'Teman',
      borrowerId: json['borrowerId'].toString(),
      borrowerName: json['borrowerName']?.toString() ?? 'Teman',
      amount: (json['amount'] as num).toDouble(),
      note: json['note']?.toString() ?? '',
      agreedDays: (json['agreedDays'] as num?)?.toInt() ?? 7,
      dueDate: DateTime.parse(json['dueDate'].toString()),
      referralCode: json['referralCode'].toString(),
      status: json['status'] == 'paid'
          ? PeerLoanStatus.paid
          : PeerLoanStatus.notYetPaid,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      paidAt: json['paidAt'] != null
          ? DateTime.tryParse(json['paidAt'].toString())
          : null,
      isBorrower: json['isBorrower'] == true,
      disputeStatus: parseDisputeStatus(json),
      disputeProofUrl:
          (json['disputeProofUrl'] ?? json['dispute_proof_url'])?.toString(),
      cancellationId: parseCancellationId(json),
      cancellationStatus:
          (json['cancellationStatus'] ?? json['cancellation_status'])
              ?.toString(),
      cancellationRequestedByMe: json['cancellationRequestedByMe'] == true,
    );
  }
}
