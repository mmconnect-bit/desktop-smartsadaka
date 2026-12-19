import 'dart:typed_data';

import 'package:image/image.dart' as img;

enum PrintAlign { left, center, right }

/// Builds raw ESC/POS bytes for 58mm/80mm thermal receipt printers.
///
/// Text is sent as plain ASCII (printer code page PC437), so anything else is
/// transliterated by [asciiOnly] first.
class EscPos {
  EscPos({this.columns = 48, this.dotsWidth = 576}) {
    _bytes.add(const [0x1B, 0x40]); // initialise
    _bytes.add(const [0x1B, 0x74, 0x00]); // code page PC437
  }

  /// Characters per line in the normal font (48 on 80mm, 32 on 58mm).
  final int columns;

  /// Printable width in dots (576 on 80mm, 384 on 58mm at 203 dpi).
  final int dotsWidth;

  final _bytes = BytesBuilder();

  Uint8List get bytes => _bytes.toBytes();

  void align(PrintAlign a) => _bytes.add([0x1B, 0x61, a.index]);

  void bold(bool on) => _bytes.add([0x1B, 0x45, on ? 1 : 0]);

  /// Double height keeps the normal width, so two-column lines still fit.
  void doubleHeight(bool on) => _bytes.add([0x1D, 0x21, on ? 0x01 : 0x00]);

  void line([String text = '']) {
    _bytes.add(asciiOnly(text).codeUnits);
    _bytes.addByte(0x0A);
  }

  /// [text] wrapped to the line width.
  void wrapped(String text, {int indent = 0}) {
    final lines = wrap(text, columns - indent);
    for (var i = 0; i < lines.length; i++) {
      line('${i == 0 ? '' : ' ' * indent}${lines[i]}');
    }
  }

  void rule([String char = '-']) => line(char * columns);

  /// [left] wrapped on the left, [right] right-aligned on the first line.
  void columns2(String left, String right) {
    final r = asciiOnly(right);
    final leftWidth = columns - r.length - 1;
    final leftLines = wrap(left, leftWidth < 8 ? columns : leftWidth);
    if (leftWidth < 8) {
      // Right part too long to share a line: put it on its own line.
      for (final l in leftLines) {
        line(l);
      }
      for (final l in wrap(r, columns)) {
        line(l.padLeft(columns));
      }
      return;
    }
    line('${leftLines.first.padRight(leftWidth)} $r');
    for (final l in leftLines.skip(1)) {
      line(l);
    }
  }

  void feed(int lines) {
    if (lines > 0) _bytes.add([0x1B, 0x64, lines.clamp(0, 255)]);
  }

  /// Feeds the paper to the cutter and cuts (GS V function B).
  void cut({bool partial = false}) => _bytes.add([0x1D, 0x56, partial ? 66 : 65, 0]);

  /// Prints [image] as a raster bit image (GS v 0), scaled to [width] dots
  /// and placed by [align] within the printable width.
  void image(img.Image image, {required int width, PrintAlign align = PrintAlign.center}) {
    final w = width.clamp(8, dotsWidth);
    final scaled = img.copyResize(image, width: w, interpolation: img.Interpolation.average);
    final bits = monochrome(scaled);
    final offset = switch (align) {
      PrintAlign.left => 0,
      PrintAlign.center => (dotsWidth - w) ~/ 2,
      PrintAlign.right => dotsWidth - w,
    };

    final bytesPerRow = (dotsWidth + 7) ~/ 8;
    final height = scaled.height;
    final data = Uint8List(bytesPerRow * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < w; x++) {
        if (bits[y * w + x]) {
          final px = x + offset;
          data[y * bytesPerRow + (px >> 3)] |= 0x80 >> (px & 7);
        }
      }
    }

    // Send in bands so no single command is too large for the printer buffer.
    const band = 128;
    for (var y = 0; y < height; y += band) {
      final rows = (height - y) < band ? height - y : band;
      _bytes.add([0x1D, 0x76, 0x30, 0x00, bytesPerRow & 0xFF, bytesPerRow >> 8, rows & 0xFF, rows >> 8]);
      _bytes.add(Uint8List.sublistView(data, y * bytesPerRow, (y + rows) * bytesPerRow));
    }
  }

  /// Floyd–Steinberg dithering to black (true) / white (false) dots.
  /// Transparent pixels count as white.
  static List<bool> monochrome(img.Image image) {
    final w = image.width, h = image.height;
    final lum = List<double>.filled(w * h, 255);
    for (final p in image) {
      final a = p.maxChannelValue == 0 ? 1.0 : (image.hasAlpha ? p.a / p.maxChannelValue : 1.0);
      final l = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b) / p.maxChannelValue * 255;
      lum[p.y * w + p.x] = 255 - (255 - l) * a;
    }
    final out = List<bool>.filled(w * h, false);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        final old = lum[i];
        final black = old < 128;
        out[i] = black;
        final err = old - (black ? 0 : 255);
        if (x + 1 < w) lum[i + 1] += err * 7 / 16;
        if (y + 1 < h) {
          if (x > 0) lum[i + w - 1] += err * 3 / 16;
          lum[i + w] += err * 5 / 16;
          if (x + 1 < w) lum[i + w + 1] += err * 1 / 16;
        }
      }
    }
    return out;
  }
}

/// Splits [text] into lines of at most [width] characters, breaking at
/// spaces where possible.
List<String> wrap(String text, int width) {
  final words = asciiOnly(text).trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  final lines = <String>[];
  var current = '';
  for (var word in words) {
    while (word.length > width) {
      if (current.isNotEmpty) {
        lines.add(current);
        current = '';
      }
      lines.add(word.substring(0, width));
      word = word.substring(width);
    }
    if (current.isEmpty) {
      current = word;
    } else if (current.length + 1 + word.length <= width) {
      current = '$current $word';
    } else {
      lines.add(current);
      current = word;
    }
  }
  if (current.isNotEmpty || lines.isEmpty) lines.add(current);
  return lines;
}

const _replacements = {
  '—': '-',
  '–': '-',
  '‘': "'",
  '’': "'",
  '“': '"',
  '”': '"',
  '…': '...',
  '€': 'EUR',
  '£': 'GBP',
  '×': 'x',
  '\u00a0': ' ',
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ç': 'c',
  'ñ': 'n',
  'Á': 'A',
  'À': 'A',
  'Â': 'A',
  'Ä': 'A',
  'É': 'E',
  'È': 'E',
  'Ê': 'E',
  'Í': 'I',
  'Ó': 'O',
  'Ö': 'O',
  'Ú': 'U',
  'Ü': 'U',
  'Ç': 'C',
  'Ñ': 'N',
};

/// [text] with every character the printer can't show replaced.
String asciiOnly(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    final ch = String.fromCharCode(rune);
    if (rune >= 0x20 && rune < 0x7F) {
      out.write(ch);
    } else {
      out.write(_replacements[ch] ?? (rune == 0x0A ? ' ' : '?'));
    }
  }
  return out.toString();
}
