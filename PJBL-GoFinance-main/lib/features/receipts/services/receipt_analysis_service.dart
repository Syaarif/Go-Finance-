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
    'gemini-2.5-flash-lite',
    'gemini-2.5-flash',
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

      // Jalankan OCR lokal + ambil token paralel agar lebih cepat dan kita punya
      // kandidat baris TOTAL lebih awal untuk mempercepat AI.
      final ocrFuture = _extractRawTextSafe(filePath);
      final tokenFuture = apiKey.isEmpty
          ? AwsAuthService.instance.getToken()
          : Future<String?>.value(null);
      final results = await Future.wait<Object?>([ocrFuture, tokenFuture]);
      final rawOcrText = results[0] as String?;
      final token = results[1] as String?;

      // Cek apakah OCR lokal sudah berhasil menemukan baris TOTAL berlabel
      final ReceiptAnalysisModel? fastLocalResult =
          (rawOcrText != null && rawOcrText.isNotEmpty)
              ? _tryFastLocalTotal(rawOcrText)
              : null;

      final prompt = buildReceiptPrompt(
        todayStr: todayStr,
        rawOcrText: rawOcrText,
      );

      // Jika API key tidak ditanam di APK, gunakan AWS Lambda proxy (/receipts/analyze)
      if (apiKey.isEmpty) {
        String? proxyError;
        if (token != null && token.isNotEmpty) {
          try {
            // Jika OCR lokal sudah menemukan TOTAL berlabel, beri AI batas 5 detik
            // agar user tidak menunggu lama; jika belum, beri 12 detik.
            final proxyTimeout = fastLocalResult != null
                ? const Duration(seconds: 5)
                : const Duration(seconds: 12);
            final decoded =
                await AwsApiService.instance.analyzeReceiptWithGeminiProxy(
              base64Image: base64Image,
              mimeType: mimeType,
              prompt: prompt,
              rawText: rawOcrText,
              timeout: proxyTimeout,
            );
            final rawText = extractResponseText(decoded);
            ReceiptAnalysisModel? parsed;
            if (rawText != null && rawText.isNotEmpty) {
              parsed = parseGeminiJson(rawText);
            } else if (decoded.containsKey('merchant') ||
                decoded.containsKey('total_amount') ||
                decoded.containsKey('amount') ||
                decoded.containsKey('data') ||
                decoded.containsKey('error')) {
              parsed = parseGeminiJson(jsonEncode(decoded));
            }
            if (parsed != null) {
              return parsed;
            }
            proxyError = 'Format respon server tidak dikenali.';
          } on ReceiptAnalysisException {
            if (fastLocalResult != null) return fastLocalResult;
            rethrow;
          } catch (e) {
            proxyError = e.toString().replaceFirst('Exception: ', '');
            debugPrint('[ReceiptScan] AWS proxy fallback ke OCR lokal: $e');
          }
        } else {
          proxyError = 'Sesi login belum aktif.';
        }

        if (fastLocalResult != null) {
          return fastLocalResult;
        }
        try {
          if (rawOcrText != null && rawOcrText.isNotEmpty) {
            return parseRecognizedText(rawOcrText);
          }
          return await analyzeOfflineOcr(filePath: filePath);
        } on ReceiptAnalysisException catch (ocrErr) {
          if (proxyError != null) {
            throw ReceiptAnalysisException(
              'Scan gagal: $proxyError',
            );
          }
          throw ocrErr;
        }
      }

      ReceiptAnalysisException? lastError;

      for (final model in _geminiModels) {
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
        );
        final generationConfig = <String, dynamic>{
          'temperature': 0.0,
          'maxOutputTokens': 256,
          'responseMimeType': 'application/json',
          if (model.startsWith('gemini-2.5'))
            'thinkingConfig': const {'thinkingBudget': 0},
        };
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
          'generationConfig': generationConfig,
        });

        try {
          debugPrint('[ReceiptScan] Mengirim ke model $model...');
          final response = await http
              .post(
                uri,
                headers: const {'Content-Type': 'application/json'},
                body: body,
              )
              .timeout(
                fastLocalResult != null
                    ? const Duration(seconds: 5)
                    : const Duration(seconds: 9),
              );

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
      if (fastLocalResult != null) {
        return fastLocalResult;
      }
      try {
        debugPrint('[ReceiptScan] Fallback ke OCR lokal...');
        if (rawOcrText != null && rawOcrText.isNotEmpty) {
          return parseRecognizedText(rawOcrText);
        }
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

  /// Membangun prompt ringkas yang memerintahkan AI untuk fokus memindai
  /// TOTAL pembayaran Rupiah saja agar lebih cepat, jelas, dan akurat.
  static String buildReceiptPrompt({
    required String todayStr,
    String? rawOcrText,
  }) {
    final totalHints = (rawOcrText != null && rawOcrText.isNotEmpty)
        ? extractTotalFocusLines(rawOcrText)
        : const <String>[];
    final hintBlock = totalHints.isNotEmpty
        ? '\nPetunjuk baris TOTAL dari OCR lokal (utamakan cek angka Rupiah di baris ini):\n${totalHints.join('\n')}\n'
        : '';

    return '''
Kamu adalah asisten pembaca struk pembayaran Indonesia.
TUGAS UTAMA: Scan dan baca nominal TOTAL PEMBAYARAN AKHIR (Rupiah) SAJA seakurat dan sejelas mungkin. TIDAK PERLU mengurai daftar barang/item satu per satu, biarkan "items": [].

Kembalikan HANYA JSON valid:
{"merchant":"Nama toko","amount":0,"date":"YYYY-MM-DD","category":"belanja|makananMinuman|tagihan|transportasi|lainnya","summary":"Total belanja di Nama Toko","items":[]}
$hintBlock
Aturan WAJIB pembacaan RUPIAH (sangat penting, jangan sampai salah angka):
- Di Indonesia, titik "." adalah PEMISAH RIBUAN, BUKAN desimal. Contoh:
  * "Rp 15.000" -> 15000 (JANGAN tulis 15)
  * "Rp 32.500,-" -> 32500 (JANGAN tulis 32.5)
  * "Rp 1.250.000" -> 1250000
  * "Rp 15.000,00" -> 15000 (koma ",00" adalah nol sen, abaikan)
- "amount" HARUS berupa angka bulat integer Rupiah murni (tanpa "Rp", tanpa titik, tanpa koma).
- Pilih nominal TOTAL AKHIR yang benar (GRAND TOTAL / TOTAL BAYAR / TOTAL BELANJA / NETTO / HARGA JUAL). JANGAN ambil uang TUNAI/CASH yang dibayar, JANGAN ambil KEMBALIAN, JANGAN ambil SUBTOTAL sebelum diskon, dan JANGAN ambil TOTAL ITEM/QTY.
- "merchant": tulis nama merek/toko yang paling jelas (contoh: "Indomaret", "Alfamart", "Kopi Kenangan"). Jika foto hanya memotret bagian total sehingga nama toko terpotong, tulis "Transaksi Struk".
- "date": format YYYY-MM-DD (konversi DD/MM/YYYY atau DD-MM-YY). Jika tidak terbaca, gunakan "$todayStr".
- "items": wajib kosong [] (karena hanya scan total).
- Jika gambar benar-benar bukan struk atau total tidak terbaca sama sekali: {"error":"Nominal total struk tidak terbaca. Pastikan bagian TOTAL foto fokus dan terang."}
''';
  }

  /// Menyaring baris yang mengandung kata kunci TOTAL/BAYAR untuk membantu AI
  /// langsung mengunci nominal total pembayaran.
  static List<String> extractTotalFocusLines(String rawText) {
    final totalHintPattern = RegExp(
      r'\b(?:GRAND\s*T[O0]TAL|T[O0]TAL(?:\s+(?:BAYAR|PEMBAYARAN|BELANJA|HARGA|TAGIHAN))?|TTL|HARGA\s*JUAL|NETTO|JUMLAH\s*BAYAR|TAGIHAN|QRIS|BAYAR)\b',
      caseSensitive: false,
    );
    final lines = rawText
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim().replaceAll(RegExp(r'\s+'), ' '))
        .where((l) => l.isNotEmpty)
        .toList();

    final hints = <String>[];
    for (var i = 0; i < lines.length; i++) {
      if (totalHintPattern.hasMatch(lines[i]) &&
          !_excludedAmountLine.hasMatch(lines[i])) {
        hints.add(lines[i]);
        if (i + 1 < lines.length &&
            RegExp(r'\d').hasMatch(lines[i + 1]) &&
            !_excludedAmountLine.hasMatch(lines[i + 1])) {
          hints.add(lines[i + 1]);
        }
      }
    }
    return hints.take(6).toList();
  }

  static ReceiptAnalysisModel? _tryFastLocalTotal(String rawOcrText) {
    try {
      final lines = rawOcrText
          .split(RegExp(r'[\r\n]+'))
          .map((l) => l.trim().replaceAll(RegExp(r'\s+'), ' '))
          .where((l) => l.isNotEmpty)
          .toList();
      if (_extractLabeledTotal(lines) == null) return null;
      return parseRecognizedText(rawOcrText);
    } catch (_) {
      return null;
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

    final rawMerchant = (json['merchant']?.toString() ?? '').trim();
    final rawAmount = json['total_amount'] ?? json['amount'];
    double? amount;
    if (rawAmount is num) {
      amount = rawAmount.toDouble();
    } else if (rawAmount != null) {
      amount = _parseAmount(rawAmount.toString());
    }

    if (amount == null || amount <= 0) {
      throw const ReceiptAnalysisException(
        'Belum berhasil membaca nominal total Rupiah dari struk. Pastikan bagian TOTAL terlihat jelas.',
      );
    }
    final merchant =
        rawMerchant.isNotEmpty ? rawMerchant : 'Transaksi Struk';

    final dateStr =
        (json['transaction_date'] ?? json['date'] ?? '').toString().trim();
    final parsedDate = DateTime.tryParse(dateStr) ??
        (dateStr.isNotEmpty ? _extractDate([dateStr]) : null) ??
        DateTime.now();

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
      final spatialText = buildSpatialText(recognizedText);
      return parseRecognizedText(
        spatialText.isNotEmpty ? spatialText : recognizedText.text,
      );
    } on ReceiptAnalysisException {
      rethrow;
    } on PlatformException catch (e) {
      throw ReceiptAnalysisException(
        'Tidak dapat membaca gambar (${e.message ?? e.code}). Coba foto ulang yang lebih jelas.',
      );
    } on FileSystemException {
      throw const ReceiptAnalysisException('File struk tidak dapat dibaca.');
    } finally {
      await recognizer.close();
    }
  }

  Future<String?> _extractRawTextSafe(String filePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognized = await recognizer.processImage(
        InputImage.fromFilePath(filePath),
      );
      final spatial = buildSpatialText(recognized);
      final text = (spatial.isNotEmpty ? spatial : recognized.text).trim();
      return text.isNotEmpty ? text : null;
    } catch (_) {
      return null;
    } finally {
      await recognizer.close();
    }
  }

  /// Merekonstruksi baris teks ML Kit berdasarkan koordinat vertikal (Y) dan
  /// mengurutkannya kiri-ke-kanan (X), agar kolom nama item & harga pada struk
  /// tetap sejajar dalam satu baris.
  static String buildSpatialText(RecognizedText recognizedText) {
    final allLines = <TextLine>[];
    for (final block in recognizedText.blocks) {
      allLines.addAll(block.lines);
    }
    if (allLines.isEmpty) return '';

    allLines.sort((a, b) {
      final dy = a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy);
      return dy != 0
          ? dy
          : a.boundingBox.left.compareTo(b.boundingBox.left);
    });

    final heights = allLines
        .map((l) => l.boundingBox.height)
        .where((h) => h > 0)
        .toList();
    final avgHeight = heights.isEmpty
        ? 20.0
        : heights.reduce((a, b) => a + b) / heights.length;
    final rowThreshold = (avgHeight * 0.55).clamp(8.0, 32.0);

    final rows = <List<TextLine>>[];
    for (final line in allLines) {
      if (rows.isEmpty) {
        rows.add([line]);
        continue;
      }
      final currentRow = rows.last;
      final rowCenterY = currentRow
              .map((l) => l.boundingBox.center.dy)
              .reduce((a, b) => a + b) /
          currentRow.length;
      if ((line.boundingBox.center.dy - rowCenterY).abs() <= rowThreshold) {
        currentRow.add(line);
      } else {
        rows.add([line]);
      }
    }

    final buffer = StringBuffer();
    for (final row in rows) {
      row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      final rowText = row
          .map((l) => l.text.trim())
          .where((t) => t.isNotEmpty)
          .join(' ');
      if (rowText.isNotEmpty) {
        buffer.writeln(rowText);
      }
    }
    return buffer.toString().trim();
  }

  static ReceiptAnalysisModel _ensureItemsPresent(
    ReceiptAnalysisModel model, {
    String? rawOcrText,
  }) {
    if (model.items.isNotEmpty) return model;
    if (rawOcrText != null && rawOcrText.isNotEmpty) {
      final lines = rawOcrText
          .split(RegExp(r'[\r\n]+'))
          .map((l) => l.trim().replaceAll(RegExp(r'\s+'), ' '))
          .where((l) => l.isNotEmpty)
          .toList();
      final ocrItems = _extractLineItems(lines, model.category);
      if (ocrItems.isNotEmpty) {
        return ReceiptAnalysisModel(
          merchant: model.merchant,
          amount: model.amount,
          date: model.date,
          category: model.category,
          type: model.type,
          summary: model.summary,
          items: ocrItems,
        );
      }
    }
    final fallbackName = (model.summary != null && model.summary!.isNotEmpty)
        ? model.summary!
        : model.merchant;
    return ReceiptAnalysisModel(
      merchant: model.merchant,
      amount: model.amount,
      date: model.date,
      category: model.category,
      type: model.type,
      summary: model.summary,
      items: [
        ReceiptItem(
          name: fallbackName,
          category: model.category,
          qty: 1,
          price: model.amount,
        ),
      ],
    );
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
    final resolvedMerchant = merchant ?? 'Transaksi Struk';
    final category = _inferCategory(resolvedMerchant);
    final items = _extractLineItems(lines, category);
    var amount = _extractLabeledTotal(lines);
    if (amount == null && items.isNotEmpty) {
      final sum = items.fold<double>(
        0,
        (total, item) => total + (item.price ?? 0),
      );
      if (sum > 0) amount = sum;
    }
    amount ??= _extractFallbackCurrencyAmount(lines);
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

    final resolvedDate = date ?? DateTime.now();

    return ReceiptAnalysisModel(
      merchant: resolvedMerchant,
      amount: amount,
      date: resolvedDate,
      category: category,
      items: items,
    );
  }

  static List<ReceiptItem> _extractLineItems(
    List<String> lines,
    TransactionCategory fallbackCategory,
  ) {
    final skipLine = RegExp(
      r'\b(?:GRAND\s*TOTAL|TOTAL(?:\s+(?:BAYAR|PEMBAYARAN|BELANJA|HARGA|TAGIHAN|ITEM|QTY|BARANG|PCS|UNIT))?|TTL|SUBTOTAL|SUB\s*TOTAL|HARGA\s*JUAL|NETTO|DPP|BKP|JKP|BAYAR|DIBAYAR|PEMBAYARAN|TUNAI|CASH|NON\s*TUNAI|UANG|KEMBALI(?:AN)?|CHANGE|DISKON|DISCOUNT|POTONGAN|HEMAT|DISC|PAJAK|PPN|PB1|PBJT|TAX|SERVICE|ONGKIR|BIAYA\s*ADMIN|ADMIN|QRIS|GOPAY|OVO|DANA|SHOPEEPAY|DEBIT|KREDIT|CARD|TRANSFER|TANGGAL|DATE|KASIR|TELP|NPWP|TERIMA\s*KASIH|LAYANAN|CALL\s*CENTER|NO\.?)\b',
      caseSensitive: false,
    );
    // Format Indomaret/Alfamart 1 baris: "INDOMIE GORENG 2 3.100 6.200" atau "INDOMIE GORENG 2 x 3.100 6.200"
    final multiColItem = RegExp(
      r'^(.+?)\s+(\d{1,3})\s*(?:[xX*@]\s*)?(?:Rp\.?\s*)?(\d[\d.,]*)\s+(?:Rp\.?\s*)?(\d[\d.,]*)$',
      caseSensitive: false,
    );
    // Format baris ke-2 (lanjutan nama item di baris sebelumnya): "2 x 3.500 7.000" atau "2 PCS x 3.500 = 7.000"
    final detailOnlyLine = RegExp(
      r'^(\d{1,3})\s*(?:PCS|BKS|BOX|BTL|PACK|UNIT|KG|GR|L|LTR)?\s*[xX*@]\s*(?:Rp\.?\s*)?(\d[\d.,]*)\s*(?:=)?\s*(?:Rp\.?\s*)?(\d[\d.,]*)$',
      caseSensitive: false,
    );
    final priceAtEnd = RegExp(
      r'^(?:(\d+)\s*[xX*]\s*)?(.+?)\s+(?:Rp\.?\s*)?(\d[\d.,]*(?:,-|\.-)?\s*(?:ribu|rb|k)?)$',
      caseSensitive: false,
    );
    final priceAtStart = RegExp(
      r'^(?:Rp\.?\s*)?(\d[\d.,]*(?:,-|\.-)?\s*(?:ribu|rb|k)?)\s+([A-Za-z].{2,})$',
      caseSensitive: false,
    );

    final items = <ReceiptItem>[];
    String? pendingItemName;

    for (final line in lines) {
      if (skipLine.hasMatch(line) || _datePattern.hasMatch(line)) {
        pendingItemName = null;
        continue;
      }

      // Cek apakah baris ini adalah baris qty x harga lanjutan dari nama item sebelumnya
      final mDetail = detailOnlyLine.firstMatch(line);
      if (mDetail != null && pendingItemName != null) {
        final qty = int.tryParse(mDetail.group(1) ?? '') ?? 1;
        final totalPrice = _parseAmount(mDetail.group(3)!);
        if (totalPrice != null && totalPrice >= 100 && totalPrice <= 100000000) {
          items.add(
            ReceiptItem(
              name: pendingItemName,
              category:
                  _inferCategory(pendingItemName, fallback: fallbackCategory),
              qty: qty > 0 ? qty : 1,
              price: totalPrice,
            ),
          );
          pendingItemName = null;
          continue;
        }
      }

      String? name;
      String? rawPrice;
      int qty = 1;

      final mMulti = multiColItem.firstMatch(line);
      if (mMulti != null) {
        final candidateName = mMulti.group(1)!.trim();
        final candidateQty = int.tryParse(mMulti.group(2) ?? '') ?? 0;
        final unitPrice = _parseAmount(mMulti.group(3)!);
        final lineTotal = _parseAmount(mMulti.group(4)!);
        if (candidateQty > 0 &&
            candidateQty <= 500 &&
            unitPrice != null &&
            lineTotal != null &&
            lineTotal >= unitPrice &&
            (unitPrice * candidateQty - lineTotal).abs() <= 100) {
          name = candidateName;
          qty = candidateQty;
          rawPrice = mMulti.group(4);
        }
      }

      if (name == null) {
        final mEnd = priceAtEnd.firstMatch(line);
        if (mEnd != null) {
          qty = int.tryParse(mEnd.group(1) ?? '') ?? 1;
          name = mEnd.group(2)?.trim();
          rawPrice = mEnd.group(3);
        } else {
          final mStart = priceAtStart.firstMatch(line);
          if (mStart != null) {
            rawPrice = mStart.group(1);
            name = mStart.group(2)?.trim();
          }
        }
      }

      if (name == null ||
          rawPrice == null ||
          name.length < 2 ||
          RegExp(r'^(?:Rp\.?|IDR)$', caseSensitive: false).hasMatch(name) ||
          !RegExp(r'[A-Za-z]').hasMatch(name)) {
        // Simpan baris nama produk jika belum ada harga (kemungkinan format 2 baris)
        if (line.length >= 3 &&
            RegExp(r'[A-Za-z]{2,}').hasMatch(line) &&
            !RegExp(r'^[\d\s.,:/#=*_-]+$').hasMatch(line) &&
            !RegExp(
              r'^(?:JL\.?|JLN\.?|JALAN|CABANG|OUTLET|PT\.?|CV\.?|NPWP|STRUK|NOTA|BON|SELAMAT|TERIMA)\b',
              caseSensitive: false,
            ).hasMatch(line)) {
          pendingItemName = line;
        } else {
          pendingItemName = null;
        }
        continue;
      }

      final price = _parseAmount(rawPrice);
      if (price == null || price < 100 || price > 100000000) {
        pendingItemName = null;
        continue;
      }

      pendingItemName = null;
      items.add(
        ReceiptItem(
          name: name,
          category: _inferCategory(name, fallback: fallbackCategory),
          qty: qty > 0 ? qty : 1,
          price: price,
        ),
      );
    }
    return items;
  }

  static String? _extractMerchant(List<String> lines) {
    final knownBrand = RegExp(
      r'\b(INDOMARET|ALFAMART|ALFAMIDI|SUPERINDO|HYPERMART|TRANSMART|LAWSON|FAMILYMART|CIRCLE\s*K|PERTAMINA|SHELL|MIXUE|KOPI\s*KENANGAN|JANJI\s*JIWA|FORE\s*COFFEE|STARBUCKS|MCDONALD|KFC|HOKBEN|SOLARIA|WARTEG|WARUNG|APOTEK\s*K-?24|KIMIA\s*FARMA|GUARDIAN|WATSONS|MR\.?\s*DIY|GRAMEDIA|ACE\s*HARDWARE|PLN|PDAM|TOKOPEDIA|SHOPEE|GRAB|GOJEK)\b',
      caseSensitive: false,
    );
    for (final line in lines.take(10)) {
      final brandMatch = knownBrand.firstMatch(line);
      if (brandMatch != null) {
        // Jika baris hanya nama brand atau brand pendek, kembalikan baris/brand yang rapi
        if (line.length <= 28 &&
            !RegExp(r'^(?:PT\.?|CV\.?)\s', caseSensitive: false).hasMatch(line)) {
          return line;
        }
        return brandMatch.group(1)!.trim();
      }
    }

    final ignoredLine = RegExp(
      r'^(?:TANGGAL|DATE|WAKTU|TIME|KASIR|CASHIER|NO\.?|TELP|TELEPON|PHONE|ALAMAT|ADDRESS|STRUK|RECEIPT|NOTA|BON|JL\.?|JLN\.?|JALAN|KEC\.?|KAB\.?|KOTA|NPWP|CABANG|OUTLET|STORE|SELAMAT\s*DATANG|TERIMA\s*KASIH|COPY|REPRINT|PT\.?\s+INDOMARCO|PT\.?\s+SUMBER\s+ALFARIA)\b',
      caseSensitive: false,
    );
    final numericLine = RegExp(r'^[\d\s.,:/#=*_-]+$');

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

  static final _excludedAmountLine = RegExp(
    r'\b(?:KEMBALI(?:AN)?|CHANGE|TUNAI|CASH|UANG\s*(?:TUNAI|BAYAR)?|DIBAYAR|DISKON|DISCOUNT|POTONGAN|HEMAT|DISC|SALDO|POIN|TOTAL\s+(?:ITEM|QTY|BARANG|PCS|UNIT)|JML\s*ITEM)\b',
    caseSensitive: false,
  );

  static double? _extractLabeledTotal(List<String> lines) {
    final totalLabel = RegExp(
      r'\b(?:GRAND\s*T[O0]TAL|T[O0]TAL(?:\s+(?:BAYAR|PEMBAYARAN|BELANJA|HARGA|DUE|PAYABLE|TAGIHAN))?|TTL|HARGA\s*JUAL|NETTO|SUB\s*T[O0]TAL|AMOUNT\s+DUE|JUMLAH(?:\s+(?:BAYAR|TOTAL))?|NOMINAL|PEMBAYARAN|TAGIHAN|PAYABLE|QRIS|NON\s*TUNAI|DEBIT|GOPAY|OVO|DANA|SHOPEEPAY)\b',
      caseSensitive: false,
    );
    final numberPattern = RegExp(
      r'\d[\d.,]*(?:,-|\.-)?(?:\s*(?:ribu|rb|k))?',
      caseSensitive: false,
    );
    final candidates = <({int score, int position, double amount})>[];

    for (var index = 0; index < lines.length; index++) {
      if (!totalLabel.hasMatch(lines[index]) ||
          _excludedAmountLine.hasMatch(lines[index])) {
        continue;
      }
      final label = lines[index].toLowerCase();
      final score = RegExp(
        r'grand|bayar|pembayaran|belanja|amount|jumlah|tagihan|payable|nominal|netto|harga\s*jual',
      ).hasMatch(label)
          ? 3
          : RegExp(r'sub\s*t[o0]tal|qris|non\s*tunai|debit|gopay|ovo|dana|shopeepay')
                  .hasMatch(label)
              ? 0
              : 2;

      for (var offset = 0;
          offset <= 2 && index + offset < lines.length;
          offset++) {
        final candidateLine = lines[index + offset];
        if (offset > 0 &&
            (totalLabel.hasMatch(candidateLine) ||
                _excludedAmountLine.hasMatch(candidateLine))) {
          break;
        }
        final matches = numberPattern.allMatches(candidateLine).toList();
        if (matches.isEmpty) continue;

        final amount = _parseAmount(matches.last.group(0)!);
        if (amount != null && amount >= 100 && amount <= 100000000) {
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

  static double? _extractFallbackCurrencyAmount(List<String> lines) {
    final currencyPattern = RegExp(
      r'(?:(?:Rp\.?|IDR)\s*\d[\d.,]*(?:\s*(?:ribu|rb|k))?|\b\d{1,3}(?:[.,]\d{3})+\b|\b\d+\s*(?:ribu|rb|k)\b)',
      caseSensitive: false,
    );
    double? bestFallback;
    for (final line in lines) {
      if (_datePattern.hasMatch(line) || _excludedAmountLine.hasMatch(line)) {
        continue;
      }
      for (final m in currencyPattern.allMatches(line)) {
        final amt = _parseAmount(m.group(0)!);
        if (amt != null && amt >= 500 && amt <= 100000000) {
          if (bestFallback == null || amt > bestFallback) {
            bestFallback = amt;
          }
        }
      }
    }
    return bestFallback;
  }

  static double? _parseAmount(String value) {
    final lower = value.toLowerCase();
    final multiplier = RegExp(r'(?:ribu|rb|\bk\b)').hasMatch(lower) ? 1000.0 : 1.0;
    // Perbaiki salah baca OCR umum pada struk thermal (O -> 0 di sekitar angka, Rp l -> Rp 1)
    final ocrFixed = value
        .replaceAllMapped(
          RegExp(r'(?<=rp\.?\s*)[li](?=\d)', caseSensitive: false),
          (_) => '1',
        )
        .replaceAllMapped(
          RegExp(r'(?<=\d)[oO](?=[\d.,]|$)', caseSensitive: false),
          (_) => '0',
        )
        .replaceAllMapped(
          RegExp(r'(?<=\d[.,])[oO]+', caseSensitive: false),
          (m) => '0' * m.group(0)!.length,
        );
    // Hapus akhiran khas Rupiah seperti ",-", ".-", atau titik/koma menggantung
    final withoutTrailingDash = ocrFixed
        .replaceAll(RegExp(r'[.,]-+\s*$'), '')
        .replaceAll(RegExp(r'[.,]+\s*$'), '');
    final cleaned = withoutTrailingDash.replaceAll(RegExp(r'[^\d.,-]'), '');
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
    if (amount == null || amount <= 0) return null;
    return amount * multiplier;
  }

  static final _datePattern = RegExp(
    r'\b(?:\d{1,2}[./-]\d{1,2}[./-]\d{2,4}|\d{4}[./-]\d{1,2}[./-]\d{1,2}|\d{1,2}\s+[A-Za-z]+\s+\d{2,4})\b',
    caseSensitive: false,
  );
  static final _dayMonthYearPattern = RegExp(
    r'\b(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})\b',
  );
  static final _yearMonthDayPattern = RegExp(
    r'\b(\d{4})[./-](\d{1,2})[./-](\d{1,2})\b',
  );
  static final _namedDatePattern = RegExp(
    r'\b(\d{1,2})\s+([A-Za-z]+)\s+(\d{2,4})\b',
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
          var year = int.parse(namedDate.group(3)!);
          if (year < 100) year += 2000;
          final date = _validDate(
            year,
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
    final maxYear = DateTime.now().year + 1;
    if (year < 2015 || year > maxYear) return null;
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
