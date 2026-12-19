import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;

import '../api/api_client.dart';
import '../printing/printer_config.dart';
import '../printing/receipt.dart';
import '../printing/windows_printer.dart';

class PrintResult {
  const PrintResult(this.printed, [this.error]);
  final int printed;
  final String? error;
  bool get ok => error == null;
}

/// Prints receipts straight to the thermal receipt printer (ESC/POS), with a
/// cut after each receipt. There is no PDF step.
class PrintService {
  PrintService(this.api);

  final ApiClient api;
  img.Image? _logo;

  Future<img.Image?> logo() async {
    if (_logo != null) return _logo;
    try {
      final data = await rootBundle.load('assets/sda_logo.jpg');
      _logo = img.decodeImage(data.buffer.asUint8List());
    } catch (_) {}
    return _logo;
  }

  /// Receipt contents for [ids], in the same order (GET /desktop/receipts).
  Future<List<PrintableReceipt>> fetchReceipts(List<int> ids) async {
    final receipts = <PrintableReceipt>[];
    // The server takes up to 500 ids per request.
    for (var i = 0; i < ids.length; i += 200) {
      final chunk = ids.sublist(i, i + 200 > ids.length ? ids.length : i + 200);
      final data = await api.getJson('/desktop/receipts', query: {'ids': chunk});
      for (final r in ((data as Map)['receipts'] as List)) {
        receipts.add(PrintableReceipt.fromJson(Map<String, dynamic>.from(r as Map)));
      }
    }
    return receipts;
  }

  Future<PrintResult> printReceipts(List<int> ids, PrinterConfig config) async {
    if (!config.isConfigured) return const PrintResult(0, 'No receipt printer is selected. Choose one in Printer settings.');
    if (ids.isEmpty) return const PrintResult(0, 'Select at least one receipt.');
    final List<PrintableReceipt> receipts;
    try {
      receipts = await fetchReceipts(ids);
    } on ApiException catch (e) {
      return PrintResult(0, e.details);
    }
    if (receipts.isEmpty) return const PrintResult(0, 'Those receipts were not found.');
    return _send(config, receipts: receipts);
  }

  Future<PrintResult> printTestPage(PrinterConfig config) =>
      config.isConfigured ? _send(config) : Future.value(const PrintResult(0, 'Choose a printer first.'));

  /// Builds the job (image dithering is slow, so off the UI thread) and
  /// sends it as one RAW job: one cut after each receipt.
  Future<PrintResult> _send(PrinterConfig config, {List<PrintableReceipt>? receipts}) async {
    final logoImage = config.printLogo ? await logo() : null;
    try {
      final Uint8List bytes = await Isolate.run(
        () => receipts == null
            ? buildTestPage(config, logo: logoImage)
            : buildReceiptJob(receipts, config, logo: logoImage),
      );
      final name = config.printerName!;
      await Isolate.run(
        () => printRaw(
          name,
          bytes,
          jobName: receipts == null ? 'Smart Sadaka test' : 'Smart Sadaka receipts (${receipts.length})',
        ),
      );
      return PrintResult(receipts?.length ?? 1);
    } on PrinterException catch (e) {
      return PrintResult(0, e.message);
    } catch (e) {
      return PrintResult(0, 'Printing failed: $e');
    }
  }
}
