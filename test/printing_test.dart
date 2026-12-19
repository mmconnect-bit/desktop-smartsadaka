import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_sadaka_desktop/printing/escpos.dart';
import 'package:smart_sadaka_desktop/printing/printer_config.dart';
import 'package:smart_sadaka_desktop/printing/receipt.dart';
import 'package:smart_sadaka_desktop/printing/windows_printer.dart';

/// Shaped like one item of GET /desktop/receipts.
Map<String, dynamic> receiptJson(int id, {String name = 'Asha Juma'}) => {
  'id': id,
  'date': '19/12/2026',
  'church_name': 'Ilala SDA',
  'conference_name': 'East-Central Tanzania Conference',
  'address': 'P.O. Box 123, Dar es Salaam',
  'member_name': name,
  'currency_symbol': 'TSh',
  'sections': [
    {
      'title': 'A. FEDHA ZA KONFERENSI',
      'items': [
        {'name': 'Zaka', 'amount': 50000},
        {'name': 'Sadaka ya Sabato', 'amount': 2500},
      ],
      'total_label': 'Jumla A',
      'total': 52500,
    },
    {
      'title': 'B. FEDHA ZA KANISA',
      'items': [
        {'name': 'Ujenzi', 'amount': 1250000},
      ],
      'total_label': 'Jumla B',
      'total': 1250000,
    },
  ],
  'grand_total': 1302500,
  'amount_in_words': 'Milioni moja laki tatu elfu mbili na mia tano tu',
  'signature': null,
};

int count(Uint8List bytes, List<int> pattern) {
  var n = 0;
  outer:
  for (var i = 0; i <= bytes.length - pattern.length; i++) {
    for (var j = 0; j < pattern.length; j++) {
      if (bytes[i + j] != pattern[j]) continue outer;
    }
    n++;
  }
  return n;
}

/// Printable text of an ESC/POS job (commands dropped), to check layout.
List<String> textLines(Uint8List bytes) {
  final out = <String>[];
  var line = StringBuffer();
  var i = 0;
  while (i < bytes.length) {
    final b = bytes[i];
    if (b == 0x1B) {
      // ESC @ (2 bytes), ESC x n (3 bytes)
      i += bytes[i + 1] == 0x40 ? 2 : 3;
    } else if (b == 0x1D) {
      if (bytes[i + 1] == 0x56) {
        i += 4;
        out.add('<<CUT>>');
      } else if (bytes[i + 1] == 0x76) {
        final w = bytes[i + 4] | bytes[i + 5] << 8, h = bytes[i + 6] | bytes[i + 7] << 8;
        i += 8 + w * h;
        if (out.isEmpty || out.last != '<<IMAGE>>') out.add('<<IMAGE>>');
      } else {
        i += 3;
      }
    } else if (b == 0x0A) {
      out.add(line.toString());
      line = StringBuffer();
      i++;
    } else {
      line.writeCharCode(b);
      i++;
    }
  }
  return out;
}

void main() {
  group('EscPos', () {
    test('every line fits the paper width', () {
      for (final cols in [48, 32]) {
        final p = EscPos(columns: cols)
          ..wrapped('Nimepokea toka kwa: Mchungaji Emmanuel Ernest Juma Mwakalinga wa Ilala', indent: 2)
          ..columns2('Sadaka ya Shukrani ya Mavuno Makubwa ya Mwaka', '1,250,000')
          ..columns2('X', 'TSh 1,302,500,000,000,000,000,000,000,000,000,000,000');
        for (final l in textLines(p.bytes)) {
          expect(l.length, lessThanOrEqualTo(cols), reason: '"$l"');
        }
      }
    });

    test('two columns put the amount at the right edge', () {
      final lines = textLines((EscPos(columns: 48)..columns2('Zaka', '50,000')).bytes);
      expect(lines.single, 'Zaka${' ' * 38}50,000');
      expect(lines.single.length, 48);
    });

    test('text the printer cannot show is replaced', () {
      expect(asciiOnly('Asha — José “Mwema”'), 'Asha - Jose "Mwema"');
      expect(asciiOnly('€5'), 'EUR5');
    });

    test('cut commands', () {
      expect((EscPos()..cut()).bytes.sublist(5), [0x1D, 0x56, 65, 0]);
      expect((EscPos()..cut(partial: true)).bytes.sublist(5), [0x1D, 0x56, 66, 0]);
    });

    test('raster image is full width, banded and dithered', () {
      final image = img.Image(width: 100, height: 300);
      img.fill(image, color: img.ColorRgb8(0, 0, 0));
      final bytes = (EscPos(dotsWidth: 576)..image(image, width: 100)).bytes;
      // 300 rows in bands of 128 -> 3 GS v 0 headers, each 72 bytes wide.
      expect(count(bytes, [0x1D, 0x76, 0x30, 0x00, 72, 0]), 3);
      final white = img.Image(width: 10, height: 10);
      img.fill(white, color: img.ColorRgb8(255, 255, 255));
      expect(EscPos.monochrome(white).any((b) => b), isFalse);
    });
  });

  group('receipt job', () {
    final receipts = [
      for (final id in [101, 102, 103]) PrintableReceipt.fromJson(receiptJson(id)),
    ];

    test('cuts after each receipt', () {
      for (final partial in [false, true]) {
        final job = buildReceiptJob(receipts, PrinterConfig(printerName: 'POS-80', partialCut: partial));
        expect(count(job, [0x1D, 0x56, partial ? 66 : 65, 0]), 3);
        final lines = textLines(job);
        expect(lines.last, '<<CUT>>');
        // Each receipt sits between two cuts.
        final cuts = [
          for (var i = 0; i < lines.length; i++)
            if (lines[i] == '<<CUT>>') i,
        ];
        expect(lines.sublist(0, cuts[0]).join('\n'), contains('STAKABADHI No: 101'));
        expect(lines.sublist(cuts[0], cuts[1]).join('\n'), contains('STAKABADHI No: 102'));
        expect(lines.sublist(cuts[1], cuts[2]).join('\n'), contains('STAKABADHI No: 103'));
      }
    });

    test('has the same content as the PDF receipt', () {
      final text = textLines(buildReceiptJob([receipts.first], const PrinterConfig(printerName: 'x'))).join('\n');
      for (final expected in [
        'KANISA LA WAADVENTISTA WASABATO',
        'East-Central Tanzania Conference',
        'STAKABADHI No: 101',
        '19/12/2026',
        'Kanisa la: Ilala SDA',
        'Nimepokea toka kwa: Asha Juma',
        'A. FEDHA ZA KONFERENSI',
        'Sadaka ya Sabato',
        '1,250,000',
        'Jumla A',
        'TSh 1,302,500',
        'Kwa maneno: Milioni moja',
        'Sahihi:',
      ]) {
        expect(text, contains(expected));
      }
    });

    test('58mm layout stays within 32 characters', () {
      final job = buildReceiptJob(receipts, const PrinterConfig(printerName: 'x', paperWidthMm: 58));
      for (final l in textLines(job)) {
        expect(l.length, lessThanOrEqualTo(32), reason: '"$l"');
      }
    });

    test('logo and signature print as images', () {
      final logo = img.Image(width: 60, height: 60);
      final sig = img.Image(width: 120, height: 40);
      img.fill(sig, color: img.ColorRgb8(0, 0, 0));
      final png = img.encodePng(sig);
      final withSig = PrintableReceipt.fromJson({
        ...receiptJson(7),
        'signature': 'data:image/png;base64,${Uri.dataFromBytes(png).toString().split(',').last}',
      });
      final lines = textLines(buildReceiptJob([withSig], const PrinterConfig(printerName: 'x'), logo: logo));
      expect(lines.where((l) => l == '<<IMAGE>>').length, 2);
      final noImages = textLines(
        buildReceiptJob(
          [withSig],
          const PrinterConfig(printerName: 'x', printLogo: false, printSignature: false),
          logo: logo,
        ),
      );
      expect(noImages.contains('<<IMAGE>>'), isFalse);
    });

    test('test page cuts once', () {
      final job = buildTestPage(const PrinterConfig(printerName: 'XP-80C'));
      expect(count(job, [0x1D, 0x56, 65, 0]), 1);
    });
  });

  test('receipt printers are recognised by name', () {
    expect(isReceiptPrinterName('XP-80C'), isTrue);
    expect(isReceiptPrinterName('EPSON TM-T20II Receipt'), isTrue);
    expect(isReceiptPrinterName('POS-80 Printer'), isTrue);
    expect(isReceiptPrinterName('Microsoft Print to PDF'), isFalse);
    expect(isReceiptPrinterName('HP LaserJet Pro M404'), isFalse);
  });

  test('printer settings survive a save and load', () {
    const c = PrinterConfig(printerName: 'XP-80C', paperWidthMm: 58, partialCut: true, feedLinesBeforeCut: 3);
    final back = PrinterConfig.fromJson(c.toJson());
    expect(back.printerName, 'XP-80C');
    expect(back.columns, 32);
    expect(back.partialCut, isTrue);
    expect(back.feedLinesBeforeCut, 3);
  });
}
