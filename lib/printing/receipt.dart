import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';

import 'escpos.dart';
import 'printer_config.dart';

class ReceiptItem {
  const ReceiptItem(this.name, this.amount);
  final String name;
  final double amount;
}

class ReceiptSection {
  const ReceiptSection({required this.title, required this.items, required this.totalLabel, required this.total});
  final String title;
  final List<ReceiptItem> items;
  final String totalLabel;
  final double total;
}

/// One receipt as returned by GET /desktop/receipts (built on the server by
/// App\Services\ReceiptPrintData, the same lines as the PDF receipt).
class PrintableReceipt {
  const PrintableReceipt({
    required this.id,
    required this.date,
    required this.churchName,
    required this.conferenceName,
    required this.address,
    required this.memberName,
    required this.currencySymbol,
    required this.sections,
    required this.grandTotal,
    required this.amountInWords,
    this.signatureDataUri,
  });

  final int id;
  final String date;
  final String churchName;
  final String conferenceName;
  final String address;
  final String memberName;
  final String currencySymbol;
  final List<ReceiptSection> sections;
  final double grandTotal;
  final String amountInWords;
  final String? signatureDataUri;

  factory PrintableReceipt.fromJson(Map<String, dynamic> j) => PrintableReceipt(
    id: (j['id'] as num).toInt(),
    date: '${j['date'] ?? ''}',
    churchName: '${j['church_name'] ?? ''}',
    conferenceName: '${j['conference_name'] ?? ''}',
    address: '${j['address'] ?? ''}',
    memberName: '${j['member_name'] ?? '-'}',
    currencySymbol: '${j['currency_symbol'] ?? 'TSh'}',
    sections: [
      for (final s in (j['sections'] as List? ?? const []))
        ReceiptSection(
          title: '${s['title']}',
          totalLabel: '${s['total_label']}',
          total: (s['total'] as num).toDouble(),
          items: [
            for (final i in (s['items'] as List? ?? const []))
              ReceiptItem('${i['name']}', (i['amount'] as num).toDouble()),
          ],
        ),
    ],
    grandTotal: (j['grand_total'] as num).toDouble(),
    amountInWords: '${j['amount_in_words'] ?? ''}',
    signatureDataUri: j['signature'] as String?,
  );
}

final _amount = NumberFormat('#,##0', 'en_US');

/// ESC/POS bytes for [receipts], one after another, with a cut after each.
Uint8List buildReceiptJob(List<PrintableReceipt> receipts, PrinterConfig config, {img.Image? logo}) {
  final p = EscPos(columns: config.columns, dotsWidth: config.dotsWidth);
  for (final r in receipts) {
    _receipt(p, r, config, logo);
    p.feed(config.feedLinesBeforeCut);
    p.cut(partial: config.partialCut);
  }
  return p.bytes;
}

void _receipt(EscPos p, PrintableReceipt r, PrinterConfig config, img.Image? logo) {
  // Header
  p.align(PrintAlign.center);
  if (config.printLogo && logo != null) {
    p.image(logo, width: (config.dotsWidth * 0.28).round());
  }
  p.bold(true);
  p.wrapped('KANISA LA WAADVENTISTA WASABATO');
  p.bold(false);
  if (r.conferenceName.isNotEmpty) p.wrapped(r.conferenceName);
  if (r.address.isNotEmpty) p.wrapped(r.address);
  p.align(PrintAlign.left);
  p.rule('=');

  // Who and when
  p.bold(true);
  p.columns2('STAKABADHI No: ${r.id}', r.date);
  p.bold(false);
  p.wrapped('Kanisa la: ${r.churchName}', indent: 2);
  p.wrapped('Nimepokea toka kwa: ${r.memberName}', indent: 2);
  p.rule();

  // Conference (A) and church (B) lines
  for (final s in r.sections) {
    p.bold(true);
    p.wrapped(s.title);
    p.bold(false);
    for (final item in s.items) {
      p.columns2(item.name, _amount.format(item.amount));
    }
    p.bold(true);
    p.columns2(s.totalLabel, _amount.format(s.total));
    p.bold(false);
    p.line();
  }

  // Grand total
  p.rule('=');
  p.bold(true);
  p.doubleHeight(true);
  p.columns2('JUMLA YOTE', '${r.currencySymbol} ${_amount.format(r.grandTotal)}');
  p.doubleHeight(false);
  p.bold(false);
  p.rule('=');
  p.wrapped('Kwa maneno: ${r.amountInWords}', indent: 2);
  p.rule();

  // Signature
  p.bold(true);
  p.line('Sahihi:');
  p.bold(false);
  final signature = config.printSignature ? decodeDataUri(r.signatureDataUri) : null;
  if (signature != null) {
    p.image(signature, width: (config.dotsWidth * 0.4).round(), align: PrintAlign.left);
  } else {
    p.line();
    p.line();
    p.line('_' * (config.columns ~/ 2));
  }
}

/// Decodes a `data:image/...;base64,...` URI, or null when it isn't one.
img.Image? decodeDataUri(String? uri) {
  if (uri == null) return null;
  final comma = uri.indexOf(',');
  if (!uri.startsWith('data:') || comma < 0) return null;
  try {
    return img.decodeImage(base64Decode(uri.substring(comma + 1)));
  } catch (_) {
    return null;
  }
}

/// A short slip to check the printer, paper width and cutter.
Uint8List buildTestPage(PrinterConfig config, {img.Image? logo}) {
  final p = EscPos(columns: config.columns, dotsWidth: config.dotsWidth);
  p.align(PrintAlign.center);
  if (config.printLogo && logo != null) p.image(logo, width: (config.dotsWidth * 0.28).round());
  p.bold(true);
  p.line('SMART SADAKA');
  p.bold(false);
  p.line('Printer test');
  p.align(PrintAlign.left);
  p.rule('=');
  p.columns2('Printer', config.printerName ?? '-');
  p.columns2('Paper width', '${config.paperWidthMm} mm (${config.columns} characters)');
  p.columns2('Cut', config.partialCut ? 'Partial' : 'Full');
  p.rule();
  p.line('1234567890' * (config.columns ~/ 10) + '1234567890'.substring(0, config.columns % 10));
  p.line('If this line is one full row, the paper width is right.');
  p.rule('=');
  p.feed(config.feedLinesBeforeCut);
  p.cut(partial: config.partialCut);
  return p.bytes;
}
