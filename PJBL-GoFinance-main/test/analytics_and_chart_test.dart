import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/features/analytics/pages/ai_analyst_page.dart';
import 'package:go_finance/features/analytics/services/financial_ai_analyst_service.dart';
import 'package:go_finance/features/home/pages/cashflow_detail_page.dart';
import 'package:go_finance/features/home/widgets/professional_cashflow_chart.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/pages/transactions_page.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapWithApp(Widget child, {TransactionProvider? provider}) {
    return ChangeNotifierProvider<TransactionProvider>(
      create: (_) => provider ?? TransactionProvider(),
      child: MaterialApp(
        theme: ThemeData(extensions: const [AppPalette.light]),
        home: Scaffold(body: child),
      ),
    );
  }

  group('FinancialAiAnalystService', () {
    test('menghitung analisis harian, saran tabungan, dan pos tidak penting',
        () {
      final now = DateTime.now();
      final txs = [
        TransactionModel(
          id: '1',
          title: 'Gaji Bulanan',
          subtitle: 'Kantor',
          amount: 6000000,
          type: TransactionType.pemasukan,
          category: TransactionCategory.gaji,
          date: now.subtract(const Duration(days: 2)),
        ),
        TransactionModel(
          id: '2',
          title: 'Kopi Kenangan',
          subtitle: 'Jajan harian',
          amount: 150000,
          type: TransactionType.pengeluaran,
          category: TransactionCategory.makananMinuman,
          date: now.subtract(const Duration(days: 1)),
          note: 'Kopi Susu Mantan, Croissant',
        ),
        TransactionModel(
          id: '3',
          title: 'Shopee Haul',
          subtitle: 'Belanja aksesoris',
          amount: 450000,
          type: TransactionType.pengeluaran,
          category: TransactionCategory.belanja,
          date: now,
          note: 'Case HP, Lampu Meja',
        ),
      ];

      final report = FinancialAiAnalystService().buildLocalReport(
        transactions: txs,
        periodDays: 30,
      );

      expect(report.totalIncome, 6000000);
      expect(report.totalExpense, 600000);
      expect(report.dailyAvgIncome, greaterThan(0));
      expect(report.dailyAvgExpense, greaterThan(0));
      expect(report.recommendedSavingRatePercent, greaterThanOrEqualTo(15));
      expect(report.unnecessaryExpenses, isNotEmpty);
      expect(report.potentialExtraMonthlySavings, greaterThan(0));
      expect(report.projectedTotalMonthlySavings, greaterThan(0));
      // Realistis: gaji bulanan tidak dikalikan 30x, proyeksi <= total pemasukan bulanan
      expect(report.projectedTotalMonthlySavings, lessThanOrEqualTo(6000000));
      expect(report.aiRecommendations, isNotEmpty);

      // Pastikan analisis 7 hari dan 30 hari menghasilkan angka yang berbeda
      final report7 = FinancialAiAnalystService().buildLocalReport(
        transactions: txs,
        periodDays: 7,
      );
      expect(report7.analyzedDays, 7);
      expect(report.analyzedDays, 30);
      expect(report7.dailyAvgExpense, isNot(equals(report.dailyAvgExpense)));
      expect(report7.dailyAvgIncome, isNot(equals(report.dailyAvgIncome)));
    });
  });

  group('ProfessionalCashflowChart & CashflowDetailPage', () {
    testWidgets('menampilkan KPI dan membuka detail sesuai filter saat ditekan',
        (tester) async {
      final now = DateTime.now();
      TransactionType? capturedFilter;

      final txs = [
        TransactionModel(
          id: 'in1',
          title: 'Freelance',
          subtitle: 'Desain UI',
          amount: 1500000,
          type: TransactionType.pemasukan,
          category: TransactionCategory.gaji,
          date: now,
        ),
        TransactionModel(
          id: 'out1',
          title: 'Indomaret',
          subtitle: 'Belanja harian',
          amount: 85000,
          type: TransactionType.pengeluaran,
          category: TransactionCategory.belanja,
          date: now,
          note: '2x Indomie Goreng, Aqua 600ml',
        ),
      ];

      await tester.pumpWidget(
        wrapWithApp(
          ProfessionalCashflowChart(
            transactions: txs,
            onOpenDetail: ({
              TransactionType? initialTypeFilter,
              DateTime? focusedDate,
              int periodDays = 30,
            }) {
              capturedFilter = initialTypeFilter;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Arus Kas & Tren Harian'), findsOneWidget);
      expect(find.text('Pengeluaran'), findsWidgets);

      await tester.tap(find.text('Pengeluaran').first);
      await tester.pumpAndSettle();
      expect(capturedFilter, TransactionType.pengeluaran);
    });

    testWidgets('CashflowDetailPage menampilkan barang yang dibeli dan waktu',
        (tester) async {
      final provider = TransactionProvider();
      provider.addTransaction(
        TransactionModel(
          id: 'tx_detail_1',
          title: 'Alfamart',
          subtitle: 'Belanja',
          amount: 42000,
          type: TransactionType.pengeluaran,
          category: TransactionCategory.belanja,
          date: DateTime(2026, 11, 24, 14, 30),
          note: 'Roti Tawar, Susu UHT, Telur',
        ),
      );

      await tester.pumpWidget(
        wrapWithApp(
          const CashflowDetailPage(
            initialTypeFilter: TransactionType.pengeluaran,
            initialPeriodDays: 0,
          ),
          provider: provider,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Alfamart'), findsOneWidget);
      expect(find.text('Roti Tawar'), findsOneWidget);
      expect(find.text('Susu UHT'), findsOneWidget);
      expect(find.text('Telur'), findsOneWidget);
    });
  });

  group('AiAnalystPage', () {
    testWidgets('menampilkan proyeksi tabungan dan simulasi checklist',
        (tester) async {
      final provider = TransactionProvider();
      provider.addTransaction(
        TransactionModel(
          id: 'ai_1',
          title: 'Gaji',
          subtitle: 'Bulanan',
          amount: 5000000,
          type: TransactionType.pemasukan,
          category: TransactionCategory.gaji,
          date: DateTime.now(),
        ),
      );
      provider.addTransaction(
        TransactionModel(
          id: 'ai_2',
          title: 'Kopi Boba',
          subtitle: 'Jajan',
          amount: 200000,
          type: TransactionType.pengeluaran,
          category: TransactionCategory.makananMinuman,
          date: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        wrapWithApp(
          const AiAnalystPage(),
          provider: provider,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('AI Financial Analyst'), findsOneWidget);
      expect(find.text('Target Persentase Tabungan'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Barang/Pos yang Bisa Dikurangi'),
        200,
      );
      expect(find.text('Barang/Pos yang Bisa Dikurangi'), findsOneWidget);
      expect(find.byType(Checkbox), findsWidgets);
    });
  });

  group('Undo Pencatatan & Scan Pengeluaran', () {
    test('undoTransaction menghapus transaksi dan mengembalikan saldo aktif',
        () {
      final provider = TransactionProvider();
      final initialSaldo = provider.saldoAktif;

      final txExpense = TransactionModel(
        id: 'receipt_undo_1',
        title: 'Indomaret',
        subtitle: 'Snack',
        amount: 50000,
        type: TransactionType.pengeluaran,
        category: TransactionCategory.belanja,
        date: DateTime.now(),
        note: '2x Kopi, Roti',
      );

      provider.addTransaction(txExpense);
      expect(provider.allTransactions.length, 1);
      expect(provider.saldoAktif, initialSaldo - 50000);
      expect(provider.canUndoLastTransaction, isTrue);

      final undone = provider.undoLastTransaction();
      expect(undone?.id, 'receipt_undo_1');
      expect(provider.allTransactions, isEmpty);
      expect(provider.saldoAktif, initialSaldo);
      expect(provider.canUndoLastTransaction, isFalse);
    });

    testWidgets('CashflowDetailPage dapat membatalkan transaksi dari modal',
        (tester) async {
      final provider = TransactionProvider();
      provider.addTransaction(
        TransactionModel(
          id: 'tx_cancel_1',
          title: 'Kopi Susu',
          subtitle: 'Jajan',
          amount: 25000,
          type: TransactionType.pengeluaran,
          category: TransactionCategory.makananMinuman,
          date: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        wrapWithApp(
          const CashflowDetailPage(
            initialTypeFilter: TransactionType.pengeluaran,
            initialPeriodDays: 0,
          ),
          provider: provider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kopi Susu'));
      await tester.pumpAndSettle();

      expect(find.text('Batalkan'), findsOneWidget);
      await tester.tap(find.text('Batalkan'));
      await tester.pumpAndSettle();

      expect(provider.allTransactions, isEmpty);
      expect(provider.saldoAktif, 0.0);
    });

    testWidgets('TransactionsPage mendukung hapus & undo transaksi',
        (tester) async {
      final provider = TransactionProvider();
      provider.addTransaction(
        TransactionModel(
          id: 'tx_tab_1',
          title: 'Warung Makan',
          subtitle: 'Makan siang',
          amount: 35000,
          type: TransactionType.pengeluaran,
          category: TransactionCategory.makananMinuman,
          date: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<TransactionProvider>.value(
          value: provider,
          child: MaterialApp(
            locale: const Locale('id'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: ThemeData(extensions: const [AppPalette.light]),
            home: const TransactionsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Warung Makan'), findsOneWidget);
      await tester.tap(find.text('Warung Makan'));
      await tester.pumpAndSettle();

      expect(find.text('Hapus'), findsOneWidget);
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();

      expect(provider.allTransactions, isEmpty);
      expect(provider.saldoAktif, 0.0);
    });
  });
}
