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
  });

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
    );
  }
}
