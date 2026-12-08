import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/core/utils/date_locale_init.dart';
import 'package:go_finance/features/bills/models/peer_loan.dart';
import 'package:go_finance/features/bills/pages/bills_page.dart';
import 'package:go_finance/features/bills/providers/bill_provider.dart';
import 'package:go_finance/features/bills/providers/peer_loan_provider.dart';
import 'package:go_finance/features/social/models/friend_models.dart';
import 'package:go_finance/features/social/pages/friends_page.dart';
import 'package:go_finance/features/social/providers/social_provider.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

void main() {
  setUpAll(() async {
    await initializeIndonesianDateFormatting();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('PeerLoan model menghitung sisa hari dan status overdue dengan benar', () {
    final now = DateTime(2026, 12, 2);
    final overdueLoan = PeerLoan(
      id: '1',
      lenderId: 'u1',
      lenderName: 'Budi',
      borrowerId: 'u2',
      borrowerName: 'Andi',
      amount: 150000,
      note: 'Pinjam makan',
      agreedDays: 3,
      dueDate: DateTime(2026, 11, 30),
      referralCode: 'GF-LN-ABC123',
      status: PeerLoanStatus.notYetPaid,
      createdAt: DateTime(2026, 11, 27),
      isBorrower: true,
    );

    expect(overdueLoan.daysRemainingFrom(now), -2);
    expect(overdueLoan.isOverdueAt(now), isTrue);
    expect(overdueLoan.isPaid, isFalse);

    final paidLoan = overdueLoan.copyWith(
      status: PeerLoanStatus.paid,
      paidAt: now,
    );
    expect(paidLoan.isPaid, isTrue);
    expect(paidLoan.isOverdueAt(now), isFalse);
  });

  testWidgets('BillsPage memiliki tab Pinjaman Teman dan FriendsPage tampil tanpa error',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final billProvider = BillProvider(initialToday: DateTime(2026, 12, 2));
    final loanProvider = PeerLoanProvider();
    final socialProvider = SocialProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<BillProvider>.value(value: billProvider),
          ChangeNotifierProvider<PeerLoanProvider>.value(value: loanProvider),
          ChangeNotifierProvider<SocialProvider>.value(value: socialProvider),
        ],
        child: const MaterialApp(
          locale: Locale('id'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BillsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tagihan Rutin'), findsOneWidget);
    expect(find.text('Pinjaman Teman'), findsOneWidget);

    await tester.tap(find.text('Pinjaman Teman'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada pinjaman aktif'), findsOneWidget);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SocialProvider>.value(value: socialProvider),
        ],
        child: const MaterialApp(
          locale: Locale('id'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FriendsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Teman (0)'), findsOneWidget);
    expect(find.text('Permintaan'), findsOneWidget);
    expect(find.text('Tabungan'), findsAtLeastNWidgets(1));
  });

  test('AppUserProfile.fromJson memilih ID non-kosong dari cognito_sub atau user_id', () {
    final userEmptySub = AppUserProfile.fromJson({
      'user_id': 12,
      'cognito_sub': '',
      'email': 'budi@example.com',
      'full_name': 'Budi',
      'friendship_status': 'none',
    });
    expect(userEmptySub.id, '12');
    expect(userEmptySub.name, 'Budi');
    expect(userEmptySub.friendshipStatus, 'none');

    final userWithSub = AppUserProfile.fromJson({
      'user_id': 12,
      'cognito_sub': 'sub-abc',
      'email': 'budi@example.com',
      'full_name': 'Budi',
      'friendship_status': 'pending_sent',
    });
    expect(userWithSub.id, 'sub-abc');
    expect(userWithSub.friendshipStatus, 'pending_sent');
  });

  test('SocialProvider.unfriend menangani error HTTP dengan aman tanpa crash', () async {
    final social = SocialProvider();
    final ok = await social.unfriend('12');
    expect(ok, isFalse);
    expect(social.error, isNotNull);
  });

  test('SharedSavingModel.fromJson mendukung format snake_case dari AWS RDS', () {
    final model = SharedSavingModel.fromJson({
      'id': 7,
      'title': 'Liburan ke Bali',
      'target_amount': '250000.00',
      'current_amount': 50000,
      'target_date': '2027-01-15',
      'members': [
        {
          'user_id': 1,
          'full_name': 'Andi',
          'contributed_amount': '50000.00',
        },
      ],
    });
    expect(model.id, '7');
    expect(model.title, 'Liburan ke Bali');
    expect(model.targetAmount, 250000);
    expect(model.currentAmount, 50000);
    expect(model.members.first.userId, '1');
    expect(model.members.first.name, 'Andi');
    expect(model.members.first.contributedAmount, 50000);
  });

  test('Pinjaman teman mengurangi saldo aktif lalu kembali & update status saat dilunasi', () async {
    final txProvider = TransactionProvider();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    txProvider.topUpSaldo(500000);
    expect(txProvider.saldoAktif, 500000);

    // Simulasikan pinjaman keluar ke Budi Rp 150.000
    txProvider.addTransaction(
      TransactionModel(
        id: 'peer_loan_lend_99',
        title: 'Pinjaman ke Budi',
        subtitle: 'belum dilunasi oleh Budi',
        amount: 150000,
        type: TransactionType.pengeluaran,
        category: TransactionCategory.transfer,
        date: DateTime(2026, 12, 8, 9, 0),
        note: 'belum dilunasi oleh Budi',
      ),
    );
    expect(txProvider.saldoAktif, 350000);
    expect(txProvider.allTransactions.first.subtitle, 'belum dilunasi oleh Budi');

    // Simulasikan Budi melunasi pada 10 Des 2026
    final loanProvider = PeerLoanProvider();
    loanProvider.setLoansForTest([
      PeerLoan(
        id: '99',
        lenderId: 'me',
        lenderName: 'Saya',
        borrowerId: 'budi_1',
        borrowerName: 'Budi',
        amount: 150000,
        note: '',
        agreedDays: 7,
        dueDate: DateTime(2026, 12, 15),
        referralCode: 'GF-LN-ABC123',
        status: PeerLoanStatus.paid,
        createdAt: DateTime(2026, 12, 8),
        paidAt: DateTime(2026, 12, 10, 14, 0),
        isBorrower: false,
      ),
    ]);

    await loanProvider.syncLoanTransactions(txProvider);
    expect(txProvider.saldoAktif, 500000);

    final lendTx = txProvider.allTransactions
        .firstWhere((t) => t.id == 'peer_loan_lend_99');
    expect(lendTx.subtitle, contains('sudah dilunasi oleh Budi'));
    expect(lendTx.subtitle, contains('10 Des 2026'));

    // Sinkronisasi ulang tidak boleh mengembalikan saldo dua kali
    await loanProvider.syncLoanTransactions(txProvider);
    expect(txProvider.saldoAktif, 500000);
  });

  test('Hapus setoran tabungan bersama mengembalikan saldo aktif dan mengurangi nominal tabungan bersama', () async {
    final txProvider = TransactionProvider();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    txProvider.topUpSaldo(300000);

    final socialProvider = SocialProvider();
    socialProvider.setSharedSavingsForTest([
      SharedSavingModel(
        id: '7',
        title: 'Liburan ke Bali',
        targetAmount: 250000,
        currentAmount: 100000,
        targetDate: DateTime(2027, 1, 15),
        members: const [
          SharedSavingMember(
            userId: '1',
            name: 'Andi',
            contributedAmount: 100000,
          ),
        ],
      ),
    ]);

    // Catat transaksi setoran Rp 100.000
    final depositTx = TransactionModel(
      id: 'ss_7_1700000000000',
      title: 'Liburan ke Bali',
      subtitle: 'Setoran Tabungan Bersama',
      amount: 100000,
      type: TransactionType.pengeluaran,
      category: TransactionCategory.lainnya,
      date: DateTime(2026, 12, 8),
      note: 'Setoran Tabungan Bersama',
    );
    txProvider.addTransaction(depositTx);
    expect(txProvider.saldoAktif, 200000);

    // Hapus transaksi setoran -> saldo kembali 300.000 dan tabungan bersama berkurang 100.000 -> 0
    final ok = txProvider.undoTransaction(depositTx);
    expect(ok, isTrue);
    await socialProvider.revertContributionFromTransaction(depositTx);

    expect(txProvider.saldoAktif, 300000);
    expect(socialProvider.sharedSavings.first.currentAmount, 0);
    expect(socialProvider.sharedSavings.first.members.first.contributedAmount, 0);
  });
}
