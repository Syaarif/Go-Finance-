import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:http/http.dart' as http;
import 'package:go_finance/core/services/aws_api_service.dart';
import 'package:go_finance/core/services/aws_auth_service.dart';
import 'package:go_finance/core/services/gemini_config.dart';
import 'package:go_finance/features/receipts/models/receipt_analysis_model.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';

class ReceiptAnalysisService {
  static const List<String> _geminiModels = [
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
    'gemini-2.0-flash',
  ];

  /// Memindai foto struk menggunakan Gemini Vision API (dengan fallback OCR lokal).
  /// File foto langsung dihapus dari perangkat setelah selesai diproses
  /// dan tidak pernah disimpan ke database/AWS.
  Future<ReceiptAnalysisModel> analyze({
    required String filePath,
    String? apiKeyOverride,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const ReceiptAnalysisException('File foto struk tidak ditemukan.');
    }

    try {
      late final Uint8List bytes;
      try {
        bytes = await file.readAsBytes();
      } on FileSystemException {
        throw const ReceiptAnalysisException('File struk tidak dapat dibaca.');
      }

      final apiKey =
          (apiKeyOverride != null && apiKeyOverride.trim().isNotEmpty)
              ? apiKeyOverride.trim()
              : GeminiConfig.apiKey;

      final lowerPath = filePath.toLowerCase();
      final mimeType = lowerPath.endsWith('.png') ? 'image/png' : 'image/jpeg';
      final base64Image = base64Encode(bytes);

      final todayStr = DateTime.now().toIso8601String().split('T').first;
      final prompt = '''
Kamu adalah asisten pembaca struk/nota pembayaran berbahasa Indonesia.
Analisis gambar struk pembayaran ini dan urai seluruh isi pembeliannya. Kembalikan HANYA JSON valid dengan format berikut:
{
  "merchant": "Nama toko, penyedia tagihan, atau tempat pembayaran",
  "amount": 0,
  "date": "YYYY-MM-DD",
  "category": "belanja | makananMinuman | tagihan | transportasi | lainnya",
  "summary": "Ringkasan singkat isi struk, misal: Belanja 3 item di Indomaret",
  "items": [
    {
      "name": "Nama produk atau item tagihan",
      "qty": 1,
      "price": 15000,
      "category": "belanja | makananMinuman | tagihan | transportasi | lainnya"
    }
  ]
}

Aturan:
- "amount" harus berupa angka murni total pembayaran (tanpa Rp, titik, atau koma pemisah ribuan), misalnya 32500.
- "date" harus format YYYY-MM-DD. Jika tanggal tidak terbaca atau tidak ada di struk, gunakan "$todayStr".
- Urai setiap produk/item yang dibeli atau tagihan yang dibayar ke dalam array "items" beserta kategori masing-masing produk.
- Pilih "category" paling sesuai untuk struk dan setiap item:
  - "belanja" untuk kebutuhan rumah tangga, minimarket, supermarket, barang retail
  - "makananMinuman" untuk makanan, minuman, snack, kopi, restoran, kafe
  - "tagihan" untuk listrik/PLN, air/PDAM, internet/WiFi, pulsa, BPJS, cicilan, pajak/biaya layanan
  - "transportasi" untuk bensin/SPBU, parkir, tol, ojek online, tiket transportasi
  - "lainnya" jika tidak masuk kategori di atas
- Jika gambar bukan struk atau sama sekali tidak terbaca, kembalikan {"error": "Struk tidak terbaca. Pastikan foto fokus dan cukup terang."}.
''';

      // Jika API key tidak ditanam di APK, gunakan AWS Lambda proxy (/receipts/analyze)
      if (apiKey.isEmpty) {
        final token = await AwsAuthService.instance.getToken();
        if (token != null && token.isNotEmpty) {
          try {
            final decoded =
                await AwsApiService.instance.analyzeReceiptWithGeminiProxy(
              base64Image: base64Image,
              mimeType: mimeType,
              prompt: prompt,
            );
            final rawText = extractResponseText(decoded);
            if (rawText != null && rawText.isNotEmpty) {
              return parseGeminiJson(rawText);
            }
            if (decoded.containsKey('total_amount') ||
                decoded.containsKey('amount') ||
                decoded.containsKey('data') ||
                decoded.containsKey('error')) {
              return parseGeminiJson(jsonEncode(decoded));
            }
          } on ReceiptAnalysisException {
            rethrow;
          } catch (e) {
            debugPrint('[ReceiptScan] AWS proxy fallback ke OCR lokal: $e');
          }
        }
        return await analyzeOfflineOcr(filePath: filePath);
      }

      final body = jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': prompt},
              {
                'inline_data': {
                  'mime_type': mimeType,
                  'data': base64Image,
                },
              },
            ],
          },
        ],
        'generationConfig': {
          'temperature': 0.1,
          'responseMimeType': 'application/json',
        },
      });

      ReceiptAnalysisException? lastError;

      for (final model in _geminiModels) {
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
        );

        try {
          debugPrint('[ReceiptScan] Mengirim ke model $model...');
          final response = await http
              .post(
                uri,
                headers: const {'Content-Type': 'application/json'},
                body: body,
              )
              .timeout(const Duration(seconds: 12));

          if (response.statusCode == 200) {
            final decoded = jsonDecode(response.body) as Map<String, dynamic>;
            final rawText = extractResponseText(decoded);
            if (rawText == null || rawText.isEmpty) {
              lastError = const ReceiptAnalysisException(
                'Respon AI kosong. Coba foto ulang struk dengan jelas.',
              );
              continue;
            }
            return parseGeminiJson(rawText);
          }

          if (response.statusCode >= 500 || response.statusCode == 429) {
            debugPrint(
              '[ReceiptScan] Model $model status ${response.statusCode}, mencoba fallback...',
            );
            lastError = ReceiptAnalysisException(
              'Server AI sedang sibuk (${response.statusCode}).',
            );
            continue;
          }

          String detail = 'Status ${response.statusCode}';
          try {
            final errJson = jsonDecode(response.body) as Map<String, dynamic>;
            final errMsg =
                (errJson['error'] as Map<String, dynamic>?)?['message'];
            if (errMsg is String && errMsg.isNotEmpty) {
              detail = errMsg;
            }
          } catch (_) {}
          lastError = ReceiptAnalysisException(
            'Gagal memindai via Gemini: $detail',
          );
        } on ReceiptAnalysisException catch (e) {
          lastError = e;
          // Jika error eksplisit dari Gemini bahwa gambar bukan struk, langsung lempar
          rethrow;
        } on TimeoutException {
          debugPrint('[ReceiptScan] Model $model timeout, mencoba fallback...');
          lastError = const ReceiptAnalysisException(
            'Koneksi ke server AI timeout.',
          );
          continue;
        } on SocketException {
          lastError = const ReceiptAnalysisException(
            'Tidak ada koneksi internet.',
          );
          break;
        } on http.ClientException {
          lastError = const ReceiptAnalysisException(
            'Koneksi ke server Gemini terganggu.',
          );
          continue;
        } catch (e) {
          lastError = ReceiptAnalysisException('Gagal memproses struk: $e');
        }
      }

      // Fallback cepat ke OCR lokal jika semua model Gemini sibuk/timeout/offline
      try {
        debugPrint('[ReceiptScan] Fallback ke OCR lokal...');
        return await analyzeOfflineOcr(filePath: filePath);
      } catch (_) {
        throw lastError ??
            const ReceiptAnalysisException(
              'Gagal memindai struk. Pastikan foto jelas dan coba lagi.',
            );
      }
    } finally {
      // Hapus file foto segera setelah selesai diproses agar tidak tersimpan
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
  }

  /// Mengekstrak teks jawaban dari respon Gemini, mengabaikan part thinking.
  static String? extractResponseText(Map<String, dynamic> decoded) {
    final candidates = decoded['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return null;

    final content =
        (candidates.first as Map<String, dynamic>)['content']
            as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>?;
    if (parts == null || parts.isEmpty) return null;

    final nonThoughtTexts = <String>[];
    for (final rawPart in parts) {
      if (rawPart is! Map) continue;
      final part = Map<String, dynamic>.from(rawPart);
      if (part['thought'] == true) continue;
      final text = part['text']?.toString().trim();
      if (text != null && text.isNotEmpty) {
        nonThoughtTexts.add(text);
      }
    }

    if (nonThoughtTexts.isEmpty) return null;
    return nonThoughtTexts.last;
  }

  /// Parsing JSON hasil dari Gemini Vision API menjadi [ReceiptAnalysisModel].
  static ReceiptAnalysisModel parseGeminiJson(String rawText) {
    var cleaned = rawText.trim();
    // Hapus markdown code fence jika Gemini menyertakannya
    final fenceMatch = RegExp(
      r'```(?:json)?\s*([\s\S]*?)\s*```',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (fenceMatch != null) {
      cleaned = fenceMatch.group(1)!.trim();
    }

    // Jika masih ada teks sebelum/sesudah JSON object, ambil blok {...}
    if (!cleaned.startsWith('{')) {
      final start = cleaned.indexOf('{');
      final end = cleaned.lastIndexOf('}');
      if (start != -1 && end > start) {
        cleaned = cleaned.substring(start, end + 1);
      }
    }

    late final Map<String, dynamic> rawJson;
    try {
      rawJson = Map<String, dynamic>.from(jsonDecode(cleaned) as Map);
    } catch (_) {
      throw const ReceiptAnalysisException(
        'Format hasil AI tidak dikenali. Coba foto ulang struk.',
      );
    }

    // Unwrap properti "data" bila Lambda mengembalikan wrapper {status, data: {...}}
    final Map<String, dynamic> json =
        (rawJson['merchant'] == null &&
                rawJson['total_amount'] == null &&
                rawJson['amount'] == null &&
                rawJson['data'] is Map)
            ? Map<String, dynamic>.from(rawJson['data'] as Map)
            : rawJson;

    final errorMessage =
        (json['error'] ?? rawJson['error'])?.toString().trim();
    if (errorMessage != null && errorMessage.isNotEmpty) {
      throw ReceiptAnalysisException(errorMessage);
    }

    final merchant = (json['merchant']?.toString() ?? '').trim();
    final rawAmount = json['total_amount'] ?? json['amount'];
    double? amount;
    if (rawAmount is num) {
      amount = rawAmount.toDouble();
    } else if (rawAmount != null) {
      amount = _parseAmount(rawAmount.toString());
    }

    if (merchant.isEmpty || amount == null || amount <= 0) {
      throw const ReceiptAnalysisException(
        'Belum berhasil membaca nama toko atau nominal total dari struk. Coba foto ulang lebih jelas.',
      );
    }

    final dateStr =
        (json['transaction_date'] ?? json['date'] ?? '').toString().trim();
    final parsedDate = DateTime.tryParse(dateStr) ?? DateTime.now();

    final categoryStr = (json['category']?.toString() ?? '').trim();
    final category = _parseCategory(categoryStr, merchant);

    final summary = (json['note'] ?? json['summary'])?.toString().trim();
    final items = _parseItems(json['items'], category);

    return ReceiptAnalysisModel(
      merchant: merchant,
      amount: amount,
      date: DateTime(parsedDate.year, parsedDate.month, parsedDate.day),
      category: category,
      type: TransactionType.pengeluaran,
      summary: (summary != null && summary.isNotEmpty) ? summary : null,
      items: items,
    );
  }

  static List<ReceiptItem> _parseItems(
    dynamic rawItems,
    TransactionCategory fallbackCategory,
  ) {
    if (rawItems is! List) return const [];
    final items = <ReceiptItem>[];
    for (final entry in rawItems) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final name = (map['name']?.toString() ?? '').trim();
      if (name.isEmpty) continue;

      final qtyRaw = map['qty'];
      final qty = qtyRaw is num
          ? (qtyRaw.toInt() > 0 ? qtyRaw.toInt() : 1)
          : (int.tryParse(qtyRaw?.toString() ?? '') ?? 1);

      final priceRaw = map['price'];
      double? price;
      if (priceRaw is num) {
        price = priceRaw.toDouble();
      } else if (priceRaw != null) {
        price = _parseAmount(priceRaw.toString());
      }

      final catStr = (map['category']?.toString() ?? '').trim();
      final itemCategory = catStr.isNotEmpty
          ? _parseCategory(catStr, name)
          : _inferCategory(name, fallback: fallbackCategory);

      items.add(
        ReceiptItem(
          name: name,
          category: itemCategory,
          qty: qty > 0 ? qty : 1,
          price: (price != null && price > 0) ? price : null,
        ),
      );
    }
    return items;
  }

  static TransactionCategory _parseCategory(
    String categoryStr,
    String merchant,
  ) {
    final normalized = categoryStr.toLowerCase();
    if (normalized.contains('makan') || normalized.contains('minum')) {
      return TransactionCategory.makananMinuman;
    }
    if (normalized.contains('tagihan') || normalized.contains('utilitas')) {
      return TransactionCategory.tagihan;
    }
    switch (normalized) {
      case 'belanja':
        return TransactionCategory.belanja;
      case 'makananminuman':
      case 'makanan':
      case 'makanan_minuman':
        return TransactionCategory.makananMinuman;
      case 'tagihan':
        return TransactionCategory.tagihan;
      case 'transportasi':
        return TransactionCategory.transportasi;
      case 'transfer':
        return TransactionCategory.transfer;
      case 'gaji':
        return TransactionCategory.gaji;
      case 'lainnya':
        return TransactionCategory.lainnya;
      default:
        return _inferCategory(merchant);
    }
  }

  /// Fallback OCR lokal (tetap dipertahankan untuk kompatibilitas unit test).
  Future<ReceiptAnalysisModel> analyzeOfflineOcr({
    required String filePath,
  }) async {
    final recognizer = TextRecognizer(
      script: TextRecognitionScript.latin,
    );

    try {
      final recognizedText = await recognizer.processImage(
        InputImage.fromFilePath(filePath),
      );
      return parseRecognizedText(recognizedText.text);
    } on ReceiptAnalysisException {
      rethrow;
    } on PlatformException {
      throw const ReceiptAnalysisException(
        'Tidak dapat membaca gambar. Coba pilih foto JPG atau PNG yang lebih jelas.',
      );
    } on FileSystemException {
      throw const ReceiptAnalysisException('File struk tidak dapat dibaca.');
    } finally {
      await recognizer.close();
    }
  }

  static ReceiptAnalysisModel parseRecognizedText(String text) {
    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.trim().replaceAll(RegExp(r'\s+'), ' '))
        .where((line) => line.isNotEmpty)
        .toList();

    if (lines.isEmpty) {
      throw const ReceiptAnalysisException(
        'Teks tidak ditemukan. Pastikan foto struk cukup terang dan fokus.',
      );
    }

    final merchant = _extractMerchant(lines);
    final amount = _extractAmount(lines);
    final date = _extractDate(lines);

    if (amount == null) {
      final missingFields = <String>[
        if (merchant == null) 'nama toko',
        'total pembayaran',
        if (date == null) 'tanggal',
      ];
      throw ReceiptAnalysisException(
        'Belum berhasil membaca ${missingFields.join(', ')}. '
        'Coba foto ulang atau pilih gambar yang lebih jelas.',
      );
    }

    final resolvedMerchant = merchant ?? 'Transaksi Struk';
    final resolvedDate = date ?? DateTime.now();

    return ReceiptAnalysisModel(
      merchant: resolvedMerchant,
      amount: amount,
      date: resolvedDate,
      category: _inferCategory(resolvedMerchant),
    );
  }

  static String? _extractMerchant(List<String> lines) {
    final ignoredLine = RegExp(
      r'^(?:TANGGAL|DATE|WAKTU|TIME|KASIR|CASHIER|NO\.?|TELP|TELEPON|PHONE|ALAMAT|ADDRESS|STRUK|RECEIPT|NOTA)\b',
      caseSensitive: false,
    );
    final numericLine = RegExp(r'^[\d\s.,:/#-]+$');

    for (final line in lines.take(8)) {
      if (line.length < 3 ||
          ignoredLine.hasMatch(line) ||
          numericLine.hasMatch(line) ||
          !RegExp(r'[A-Za-z]').hasMatch(line) ||
          _datePattern.hasMatch(line)) {
        continue;
      }
      return line;
    }
    return null;
  }

  static double? _extractAmount(List<String> lines) {
    final totalLabel = RegExp(
      r'\b(?:GRAND\s*TOTAL|TOTAL(?:\s+(?:BAYAR|PEMBAYARAN|BELANJA|DUE|PAYABLE))?|AMOUNT\s+DUE|JUMLAH(?:\s+(?:BAYAR|TOTAL))?|TAGIHAN|PAYABLE)\b',
      caseSensitive: false,
    );
    final numberPattern = RegExp(r'\d[\d.,]*');
    final candidates = <({int score, int position, double amount})>[];

    for (var index = 0; index < lines.length; index++) {
      if (!totalLabel.hasMatch(lines[index])) continue;
      final label = lines[index].toLowerCase();
      final score = RegExp(
        r'grand|bayar|pembayaran|belanja|amount|jumlah|tagihan|payable',
      ).hasMatch(label)
          ? 2
          : 1;

      for (var offset = 0;
          offset <= 2 && index + offset < lines.length;
          offset++) {
        final candidateLine = lines[index + offset];
        if (offset > 0 && totalLabel.hasMatch(candidateLine)) break;
        final matches = numberPattern.allMatches(candidateLine).toList();
        if (matches.isEmpty) continue;

        final amount = _parseAmount(matches.last.group(0)!);
        if (amount != null) {
          candidates.add((
            score: score - offset,
            position: index + offset,
            amount: amount,
          ));
          break;
        }
      }
    }

    if (candidates.isEmpty) return null;
    candidates.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : b.position.compareTo(a.position);
    });
    return candidates.first.amount;
  }

  static double? _parseAmount(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^\d.,-]'), '');
    if (cleaned.isEmpty || cleaned.startsWith('-')) return null;

    final lastDot = cleaned.lastIndexOf('.');
    final lastComma = cleaned.lastIndexOf(',');
    final lastSeparator = lastDot > lastComma ? lastDot : lastComma;
    late final String normalized;

    if (lastSeparator == -1) {
      normalized = cleaned;
    } else {
      final decimalDigits = cleaned.length - lastSeparator - 1;
      final hasBothSeparators = lastDot != -1 && lastComma != -1;
      final hasDecimalPart =
          hasBothSeparators || (decimalDigits > 0 && decimalDigits < 3);
      if (hasDecimalPart) {
        normalized =
            '${cleaned.substring(0, lastSeparator).replaceAll(RegExp(r'[.,]'), '')}.'
            '${cleaned.substring(lastSeparator + 1)}';
      } else {
        normalized = cleaned.replaceAll(RegExp(r'[.,]'), '');
      }
    }

    final amount = double.tryParse(normalized);
    return amount != null && amount > 0 ? amount : null;
  }

  static final _datePattern = RegExp(
    r'\b(?:\d{1,2}[./-]\d{1,2}[./-]\d{2,4}|\d{4}[./-]\d{1,2}[./-]\d{1,2}|\d{1,2}\s+[A-Za-z]+\s+\d{4})\b',
    caseSensitive: false,
  );
  static final _dayMonthYearPattern = RegExp(
    r'\b(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})\b',
  );
  static final _yearMonthDayPattern = RegExp(
    r'\b(\d{4})[./-](\d{1,2})[./-](\d{1,2})\b',
  );
  static final _namedDatePattern = RegExp(
    r'\b(\d{1,2})\s+([A-Za-z]+)\s+(\d{4})\b',
    caseSensitive: false,
  );

  static DateTime? _extractDate(List<String> lines) {
    for (final line in lines) {
      final yearMonthDay = _yearMonthDayPattern.firstMatch(line);
      if (yearMonthDay != null) {
        final date = _validDate(
          int.parse(yearMonthDay.group(1)!),
          int.parse(yearMonthDay.group(2)!),
          int.parse(yearMonthDay.group(3)!),
        );
        if (date != null) return date;
      }

      final dayMonthYear = _dayMonthYearPattern.firstMatch(line);
      if (dayMonthYear != null) {
        var year = int.parse(dayMonthYear.group(3)!);
        if (year < 100) year += 2000;
        final date = _validDate(
          year,
          int.parse(dayMonthYear.group(2)!),
          int.parse(dayMonthYear.group(1)!),
        );
        if (date != null) return date;
      }

      final namedDate = _namedDatePattern.firstMatch(line);
      if (namedDate != null) {
        final month = _monthNumber(namedDate.group(2)!);
        if (month != null) {
          final date = _validDate(
            int.parse(namedDate.group(3)!),
            month,
            int.parse(namedDate.group(1)!),
          );
          if (date != null) return date;
        }
      }
    }
    return null;
  }

  static DateTime? _validDate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  static int? _monthNumber(String month) {
    const months = {
      'jan': 1,
      'januari': 1,
      'january': 1,
      'feb': 2,
      'februari': 2,
      'february': 2,
      'mar': 3,
      'maret': 3,
      'march': 3,
      'apr': 4,
      'april': 4,
      'may': 5,
      'mei': 5,
      'jun': 6,
      'juni': 6,
      'june': 6,
      'jul': 7,
      'juli': 7,
      'july': 7,
      'agu': 8,
      'agustus': 8,
      'aug': 8,
      'august': 8,
      'sep': 9,
      'september': 9,
      'okt': 10,
      'oktober': 10,
      'oct': 10,
      'october': 10,
      'nov': 11,
      'november': 11,
      'des': 12,
      'desember': 12,
      'dec': 12,
      'december': 12,
    };
    return months[month.toLowerCase()];
  }

  static TransactionCategory _inferCategory(
    String merchant, {
    TransactionCategory fallback = TransactionCategory.lainnya,
  }) {
    final text = merchant.toLowerCase();
    if (RegExp(r'indomaret|alfamart|supermarket|minimarket|toko')
        .hasMatch(text)) {
      return TransactionCategory.belanja;
    }
    if (RegExp(r'resto|cafe|warung|makan|kopi|bakso|pizza|kfc|burger|minum|nasi|mie')
        .hasMatch(text)) {
      return TransactionCategory.makananMinuman;
    }
    if (RegExp(r'grab|gojek|bensin|pertamina|spbu|parkir|tol|kereta')
        .hasMatch(text)) {
      return TransactionCategory.transportasi;
    }
    if (RegExp(r'listrik|pln|internet|wifi|pdam|telepon|tagihan')
        .hasMatch(text)) {
      return TransactionCategory.tagihan;
    }
    return fallback;
  }
}

class ReceiptAnalysisException implements Exception {
  final String message;

  const ReceiptAnalysisException(this.message);

  @override
  String toString() => message;
}
