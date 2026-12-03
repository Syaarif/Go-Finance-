import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/core/utils/date_locale_init.dart';
import 'package:go_finance/features/bills/models/bill.dart';
import 'package:go_finance/features/bills/pages/bills_page.dart';
import 'package:go_finance/features/bills/providers/bill_provider.dart';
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

  testWidgets(
      'Membayar tagihan mengurangi saldo aktif, mencatat pengeluaran tagihan, dan bisa di-undo',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final billProvider = BillProvider(
      initialToday: DateTime(2026, 11, 3),
      initialBills: [
        Bill(
          id: 'bill_listrik',
          name: 'Listrik',
          amount: 250000,
          dueDate: DateTime(2026, 11, 5),
        ),
      ],
    );
    final txProvider = TransactionProvider();
    await tester.pump();
    txProvider.topUpSaldo(1000000);
    expect(txProvider.saldoAktif, 1000000);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<BillProvider>.value(value: billProvider),
          ChangeNotifierProvider<TransactionProvider>.value(value: txProvider),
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

    // Tap tombol "Bayar sekarang" pada kartu tagihan Listrik
    await tester.tap(find.text('Bayar sekarang'));
    await tester.pumpAndSettle();

    // Konfirmasi di dialog
    expect(find.text('Bayar Tagihan?'), findsOneWidget);
    await tester.tap(find.text('Bayar Sekarang'));
    await tester.pumpAndSettle();

    // Saldo aktif berkurang 250.000 menjadi 750.000
    expect(txProvider.saldoAktif, 750000);
    expect(txProvider.totalPengeluaran, 250000);

    // Transaksi pengeluaran kategori tagihan tercatat
    final billTx = txProvider.allTransactions.firstWhere(
      (t) => t.category == TransactionCategory.tagihan,
    );
    expect(billTx.type, TransactionType.pengeluaran);
    expect(billTx.amount, 250000);
    expect(billTx.title, 'Listrik');

    // Tagihan hilang dari daftar aktif
    expect(billProvider.activeBills, isEmpty);

    // Tekan Urungkan di SnackBar -> saldo kembali dan tagihan muncul lagi
    await tester.tap(find.text('Urungkan'));
    await tester.pumpAndSettle();

    expect(txProvider.saldoAktif, 1000000);
    expect(txProvider.totalPengeluaran, 0);
    expect(billProvider.activeBills.length, 1);
  });
}
