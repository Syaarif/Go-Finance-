import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_finance/core/utils/date_locale_init.dart';
import 'package:go_finance/features/transactions/pages/add_transaction_page.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

void main() {
  setUpAll(() async {
    await initializeIndonesianDateFormatting();
  });

  testWidgets(
      'Pengeluaran tidak menampilkan kategori Pemasukan, dan Pemasukan menyembunyikan pemilih kategori',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AddTransactionPage(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // Default tab: Pengeluaran -> pemilih kategori tampil
    expect(find.text('Kategori'), findsOneWidget);
    await tester.tap(find.text('Pilih kategori'));
    await tester.pump(const Duration(milliseconds: 400));

    // Di bottom sheet kategori Pengeluaran, tidak boleh ada opsi Pemasukan
    expect(find.text('Makanan & Minuman'), findsOneWidget);
    expect(find.text('Belanja'), findsOneWidget);
    // "Pemasukan" hanya ada di toggle atas, tidak di bottom sheet kategori
    expect(find.text('Pemasukan'), findsOneWidget);

    // Tutup bottom sheet
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 400));

    // Pindah ke tab Pemasukan -> pemilih kategori disembunyikan, muncul opsi Harian & Bulanan
    await tester.tap(find.text('Pemasukan'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Kategori'), findsNothing);
    expect(find.text('Pilih kategori'), findsNothing);
    expect(find.text('Jenis Pemasukan'), findsOneWidget);
    expect(find.text('Harian'), findsOneWidget);
    expect(find.text('Bulanan'), findsOneWidget);
  });
}
