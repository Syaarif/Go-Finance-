import 'package:flutter_test/flutter_test.dart';
import 'package:go_finance/features/receipts/services/receipt_analysis_service.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';

void main() {
  group('ReceiptAnalysisService.parseRecognizedText', () {
    test('extracts merchant, total, date, and category from receipt text', () {
      final result = ReceiptAnalysisService.parseRecognizedText('''
INDOMARET
JL. MERDEKA NO. 10
TANGGAL: 20/11/2026 14:30
SUBTOTAL Rp 30.000
GRAND TOTAL Rp 32.500
''');

      expect(result.merchant, 'INDOMARET');
      expect(result.amount, 32500);
      expect(result.date, DateTime(2026, 11, 20));
      expect(result.category, TransactionCategory.belanja);
    });

    test('reads amount on the line after TOTAL and Indonesian month names', () {
      final result = ReceiptAnalysisService.parseRecognizedText('''
Warung Makan Sederhana
15 November 2026
TOTAL
Rp 1.250,00
''');

      expect(result.merchant, 'Warung Makan Sederhana');
      expect(result.amount, 1250);
      expect(result.date, DateTime(2026, 11, 15));
      expect(result.category, TransactionCategory.makananMinuman);
    });

    test('reports missing fields instead of returning placeholder values', () {
      expect(
        () => ReceiptAnalysisService.parseRecognizedText('''
TOKO MAKMUR
TANGGAL 20/11/2026
'''),
        throwsA(
          isA<ReceiptAnalysisException>().having(
            (error) => error.message,
            'message',
            contains('total pembayaran'),
          ),
        ),
      );
    });
  });

  group('ReceiptAnalysisService.parseGeminiJson', () {
    test('parses valid Gemini JSON including markdown code fence', () {
      final result = ReceiptAnalysisService.parseGeminiJson('''
```json
{
  "merchant": "PLN Pascabayar",
  "amount": 245000,
  "date": "2026-11-25",
  "category": "tagihan",
  "type": "pengeluaran",
  "summary": "Tagihan listrik bulan November"
}
```
''');

      expect(result.merchant, 'PLN Pascabayar');
      expect(result.amount, 245000);
      expect(result.date, DateTime(2026, 11, 25));
      expect(result.category, TransactionCategory.tagihan);
      expect(result.type, TransactionType.pengeluaran);
      expect(result.summary, 'Tagihan listrik bulan November');
    });

    test('parses items with product names and per-item categories', () {
      final result = ReceiptAnalysisService.parseGeminiJson('''
{
  "merchant": "Alfamart",
  "amount": 42000,
  "date": "2026-11-26",
  "category": "belanja",
  "items": [
    {"name": "Kopi Susu", "qty": 2, "price": 24000, "category": "makananMinuman"},
    {"name": "Sabun Mandi", "qty": 1, "price": 18000, "category": "belanja"}
  ]
}
''');

      expect(result.type, TransactionType.pengeluaran);
      expect(result.items.length, 2);
      expect(result.items[0].name, 'Kopi Susu');
      expect(result.items[0].qty, 2);
      expect(result.items[0].category, TransactionCategory.makananMinuman);
      expect(result.items[1].name, 'Sabun Mandi');
      expect(result.items[1].category, TransactionCategory.belanja);
    });

    test('extractResponseText ignores thinking parts and returns final JSON text', () {
      final extracted = ReceiptAnalysisService.extractResponseText({
        'candidates': [
          {
            'content': {
              'parts': [
                {'thought': true, 'text': 'Internal reasoning...'},
                {'text': '{"merchant":"Alfamart","amount":12000,"date":"2026-11-26","category":"belanja","type":"pengeluaran"}'},
              ],
            },
          },
        ],
      });

      expect(extracted, isNotNull);
      final parsed = ReceiptAnalysisService.parseGeminiJson(extracted!);
      expect(parsed.merchant, 'Alfamart');
      expect(parsed.amount, 12000);
    });

    test('parses live AWS Lambda /receipts/analyze response payload', () {
      final parsed = ReceiptAnalysisService.parseGeminiJson('''
{
  "status": "success",
  "merchant": "Kopi Kenangan",
  "total_amount": 48000,
  "transaction_date": "2026-12-06",
  "category": "Makanan & Minuman",
  "note": "2x Kopi Susu",
  "items": [
    { "name": "Kopi Susu", "qty": 2, "price": 48000 }
  ]
}
''');

      expect(parsed.merchant, 'Kopi Kenangan');
      expect(parsed.amount, 48000);
      expect(parsed.date, DateTime(2026, 12, 6));
      expect(parsed.category, TransactionCategory.makananMinuman);
      expect(parsed.summary, '2x Kopi Susu');
      expect(parsed.items.length, 1);
      expect(parsed.items.first.name, 'Kopi Susu');
    });

    test('parses Indonesian ribu/rb items and total accurately', () {
      final parsed = ReceiptAnalysisService.parseRecognizedText('''
Warung Makan Enak
20 ribu nasi goreng
33 ribu es teh
total 53 ribu
''');

      expect(parsed.amount, 53000);
      expect(parsed.items.length, 2);
      expect(parsed.items[0].name, 'nasi goreng');
      expect(parsed.items[0].price, 20000);
      expect(parsed.items[1].name, 'es teh');
      expect(parsed.items[1].price, 33000);
    });

    test('extracts Rp amount even without TOTAL keyword when ML Kit splits columns', () {
      final parsed = ReceiptAnalysisService.parseRecognizedText('''
Kopi Nusantara
Es Kopi Susu
Rp 25.000
Roti Bakar
Rp 15.000
Rp 40.000
''');

      expect(parsed.merchant, 'Kopi Nusantara');
      expect(parsed.amount, 40000);
    });

    test('never treats KEMBALIAN or TUNAI as expense total or purchased item', () {
      final parsed = ReceiptAnalysisService.parseRecognizedText('''
Warung Sederhana
Nasi Goreng 20.000
Es Teh 33.000
TUNAI Rp 100.000
KEMBALIAN Rp 47.000
''');

      expect(parsed.amount, 53000);
      expect(parsed.items.length, 2);
      expect(parsed.items.any((i) => i.name.toLowerCase().contains('kembali')), isFalse);
      expect(parsed.items.any((i) => i.name.toLowerCase().contains('tunai')), isFalse);
    });
  });
}
