import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/core/utils/date_locale_init.dart';
import 'package:go_finance/features/receipts/models/receipt_analysis_model.dart';
import 'package:go_finance/features/receipts/widgets/receipt_result_dialog.dart';
import 'package:go_finance/features/savings/models/savings_target.dart';
import 'package:go_finance/features/savings/pages/savings_page.dart';
import 'package:go_finance/features/savings/providers/savings_provider.dart';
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

  testWidgets('ReceiptResultDialog memungkinkan edit Deskripsi Tambahan sebelum simpan',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final txProvider = TransactionProvider();
    await tester.pump();

    final result = ReceiptAnalysisModel(
      merchant: 'Warung Kopi',
      amount: 35000,
      date: DateTime(2026, 12, 6),
      category: TransactionCategory.makananMinuman,
      summary: 'Ringkasan awal',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<TransactionProvider>.value(
        value: txProvider,
        child: MaterialApp(
          locale: const Locale('id'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ReceiptResultDialog(result: result),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Deskripsi Tambahan'), findsOneWidget);
    expect(find.text('Ringkasan awal'), findsOneWidget);

    await tester.ensureVisible(find.text('Ringkasan awal'));
    await tester.tap(find.text('Ringkasan awal'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Traktir teman kerja');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Traktir teman kerja'), findsOneWidget);
  });

  testWidgets('SavingsPage mendukung check-in harian dan input uang ke tabungan',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final txProvider = TransactionProvider();
    final savingsProvider = SavingsProvider();
    await tester.pump();
    txProvider.topUpSaldo(200000);
    savingsProvider.addTarget(
      SavingsTarget(
        id: 'target_1',
        name: 'Dana Darurat',
        amount: 500000,
        targetDate: DateTime(2026, 12, 31),
        intervalDays: 1,
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<TransactionProvider>.value(value: txProvider),
          ChangeNotifierProvider<SavingsProvider>.value(value: savingsProvider),
        ],
        child: const MaterialApp(
          locale: Locale('id'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SavingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('btn_daily_savings_checkin')));
    await tester.tap(find.byKey(const Key('btn_daily_savings_checkin')));
    await tester.pumpAndSettle();

    expect(find.text('Check-in Harian Tabungan'), findsOneWidget);

    await tester.tap(find.text('Rp 50.000'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Check-in & Masukkan ke Tabungan'));
    await tester.pumpAndSettle();

    expect(savingsProvider.hasCheckedInToday, isTrue);
    expect(savingsProvider.currentStreak, 1);
    expect(savingsProvider.targets.first.savedAmount, 50000);
    expect(txProvider.saldoAktif, 150000);
    expect(txProvider.saldoTabungan, 50000);
  });
}
