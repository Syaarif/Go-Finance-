import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/core/providers/theme_provider.dart';
import 'package:go_finance/theme/app_theme.dart';
import 'package:go_finance/features/receipts/models/receipt_analysis_model.dart';
import 'package:go_finance/features/receipts/pages/analysis_progress_page.dart';
import 'package:go_finance/features/receipts/services/receipt_analysis_service.dart';
import 'package:go_finance/features/receipts/widgets/receipt_result_dialog.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

class _FakeReceiptAnalysisService extends ReceiptAnalysisService {
  @override
  Future<ReceiptAnalysisModel> analyze({
    required String filePath,
    String? apiKeyOverride,
  }) async {
    return ReceiptAnalysisModel(
      merchant: 'Indomaret Kemang',
      amount: 45000,
      date: DateTime(2026, 11, 26),
      category: TransactionCategory.belanja,
      items: const [
        ReceiptItem(
          name: 'Indomie Goreng',
          qty: 3,
          price: 10500,
          category: TransactionCategory.makananMinuman,
        ),
        ReceiptItem(
          name: 'Sabun Cuci',
          qty: 1,
          price: 34500,
          category: TransactionCategory.belanja,
        ),
      ],
    );
  }
}

void main() {
  testWidgets(
    'Pop-up hasil scan menampilkan rincian produk & kategori tanpa opsi Income dan menyimpan ke Pengeluaran',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final txProvider = TransactionProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider.value(value: txProvider),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            locale: const Locale('id'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('id'), Locale('en')],
            home: AnalysisProgressPage(
              photoPath: 'non_existent_temp.jpg',
              analysisService: _FakeReceiptAnalysisService(),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      // Pop-up hasil scan harus otomatis muncul dengan daftar produk
      expect(find.byType(ReceiptResultDialog), findsOneWidget);
      expect(find.text('Hasil Scan Struk'), findsOneWidget);
      expect(find.text('Indomaret Kemang'), findsOneWidget);
      expect(find.text('Rincian Produk / Item (2)'), findsOneWidget);
      expect(find.text('3x Indomie Goreng'), findsOneWidget);
      expect(find.text('Sabun Cuci'), findsOneWidget);

      // Tidak ada opsi Income / Pemasukan
      expect(find.text('Pemasukan'), findsNothing);
      expect(find.text('Income'), findsNothing);
      expect(find.text('Tambah ke Pengeluaran'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_add_receipt_popup')));
      await tester.pumpAndSettle();

      expect(txProvider.allTransactions.length, 1);
      final saved = txProvider.allTransactions.first;
      expect(saved.title, 'Indomaret Kemang');
      expect(saved.type, TransactionType.pengeluaran);
      expect(saved.subtitle, contains('Indomie Goreng'));
      expect(saved.subtitle, contains('Sabun Cuci'));
      expect(txProvider.totalPengeluaran, 45000);
    },
  );

  testWidgets(
    'AnalysisProgressPage dan ReceiptResultDialog bebas pixel overflow pada layar sempit',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues({});
      final txProvider = TransactionProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider.value(value: txProvider),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            locale: const Locale('id'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('id'), Locale('en')],
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(1.4),
              ),
              child: AnalysisProgressPage(
                photoPath: 'non_existent_temp.jpg',
                analysisService: _FakeReceiptAnalysisService(),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(ReceiptResultDialog), findsOneWidget);
    },
  );
}
