import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_finance/features/receipts/pages/upload_receipt_page.dart';

/// Handles Android home screen widget & app shortcut quick-scan launches.
class QuickScanService {
  QuickScanService._();

  static const MethodChannel _channel =
      MethodChannel('com.gofinance.app/quick_scan');

  /// Returns true if the app was launched via the quick-scan widget/shortcut
  /// and clears the pending flag on the native side.
  static Future<bool> consumePendingScan() async {
    try {
      final result = await _channel.invokeMethod<bool>('consumePendingScan');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Registers a callback for when the quick-scan widget/shortcut is tapped
  /// while the app is already running in the background.
  static void registerOpenScanHandler(VoidCallback onOpenScan) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onOpenScan') {
        await consumePendingScan();
        onOpenScan();
      }
    });
  }

  static void openScanPage(NavigatorState navigator) {
    navigator.push(
      MaterialPageRoute(
        builder: (_) => const UploadReceiptPage(autoLaunchCamera: true),
      ),
    );
  }
}
