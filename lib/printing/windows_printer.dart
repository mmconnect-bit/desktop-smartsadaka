import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// A printer installed in Windows (USB, network, or Bluetooth paired as a
/// printer).
class InstalledPrinter {
  const InstalledPrinter({
    required this.name,
    required this.port,
    required this.driver,
    required this.comment,
    required this.isDefault,
    required this.isNetwork,
    required this.isOffline,
  });

  final String name;
  final String port;
  final String driver;
  final String comment;
  final bool isDefault;
  final bool isNetwork;
  final bool isOffline;

  /// Whether this looks like a receipt (thermal POS) printer, judged by its
  /// name and driver. Used to list likely 80mm printers first.
  bool get looksLikeReceiptPrinter => isReceiptPrinterName('$name $driver $comment');

  /// Bluetooth printers are added in Windows on a virtual COM port or a
  /// BTH port.
  bool get isBluetooth {
    final p = port.toUpperCase();
    return p.contains('BTH') || p.contains('BLUETOOTH') || '$name $driver'.toLowerCase().contains('bluetooth');
  }

  bool get isUsb => port.toUpperCase().startsWith('USB');

  String get connection {
    if (isBluetooth) return 'Bluetooth';
    if (isUsb) return 'USB';
    if (isNetwork || port.contains('.') || port.toUpperCase().startsWith('IP_')) return 'Network';
    if (port.toUpperCase().startsWith('COM')) return 'Serial';
    return port.isEmpty ? 'Unknown' : port;
  }
}

const _receiptHints = [
  '80mm',
  '80 mm',
  '58mm',
  'pos',
  'thermal',
  'receipt',
  'tm-',
  'tm ',
  'xp-',
  'xprinter',
  'rongta',
  'rp80',
  'rp58',
  'gprinter',
  'gp-',
  'bixolon',
  'srp-',
  'star tsp',
  'tsp1',
  'tsp6',
  'citizen',
  'ct-s',
  'sewoo',
  'hprt',
  'zjiang',
  'escpos',
  'esc/pos',
  'epson tm',
  'sunmi',
  'goojprt',
  'munbyn',
  'rollo',
  'posiflex',
  'custom kube',
];

/// Printers Windows adds by itself, which are never receipt printers.
const _virtualHints = ['microsoft print to pdf', 'microsoft xps', 'onenote', 'fax', 'send to', 'adobe pdf'];

bool isReceiptPrinterName(String text) {
  final t = text.toLowerCase();
  if (_virtualHints.any(t.contains)) return false;
  return _receiptHints.any(t.contains);
}

bool isVirtualPrinterName(String text) => _virtualHints.any(text.toLowerCase().contains);

class PrinterException implements Exception {
  PrinterException(this.message);
  final String message;
  @override
  String toString() => message;
}

// winspool constants not all exported by package:win32.
const _printerEnumLocal = 0x00000002;
const _printerEnumConnections = 0x00000004;
const _attributeDefault = 0x00000004;
const _attributeNetwork = 0x00000010;
const _attributeWorkOffline = 0x00000400;
const _statusOffline = 0x00000080;

/// Lists the printers installed on this PC, receipt printers first.
List<InstalledPrinter> listPrinters() {
  if (!Platform.isWindows) return const [];
  return using((arena) {
    const flags = _printerEnumLocal | _printerEnumConnections;
    final needed = arena<Uint32>();
    final returned = arena<Uint32>();

    EnumPrinters(flags, null, 2, null, 0, needed, returned);
    if (needed.value == 0) return const <InstalledPrinter>[];

    final buffer = arena<Uint8>(needed.value);
    final ok = EnumPrinters(flags, null, 2, buffer, needed.value, needed, returned);
    if (!ok.value) throw PrinterException('Could not list printers (error ${ok.error}).');

    final defaultName = _defaultPrinterName(arena);
    final infos = buffer.cast<PRINTER_INFO_2>();
    final printers = <InstalledPrinter>[];
    for (var i = 0; i < returned.value; i++) {
      final info = (infos + i).ref;
      final name = _str(info.pPrinterName);
      printers.add(
        InstalledPrinter(
          name: name,
          port: _str(info.pPortName),
          driver: _str(info.pDriverName),
          comment: _str(info.pComment),
          isDefault: name == defaultName || info.Attributes & _attributeDefault != 0,
          isNetwork: info.Attributes & _attributeNetwork != 0,
          isOffline: info.Attributes & _attributeWorkOffline != 0 || info.Status & _statusOffline != 0,
        ),
      );
    }
    printers.sort((a, b) {
      final r = (b.looksLikeReceiptPrinter ? 1 : 0) - (a.looksLikeReceiptPrinter ? 1 : 0);
      return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return printers;
  });
}

String? _defaultPrinterName(Arena arena) {
  final size = arena<Uint32>();
  GetDefaultPrinter(null, size);
  if (size.value == 0) return null;
  final buf = arena<Uint16>(size.value).cast<Utf16>();
  if (!GetDefaultPrinter(PWSTR(buf), size)) return null;
  return buf.toDartString();
}

String _str(PWSTR p) => p.address == 0 ? '' : p.toDartString();

/// Sends [data] to [printerName] as one RAW print job, bypassing the driver's
/// rendering, which is what ESC/POS printers need.
void printRaw(String printerName, Uint8List data, {String jobName = 'Smart Sadaka receipt'}) {
  if (!Platform.isWindows) throw PrinterException('Direct printing works on Windows only.');
  using((arena) {
    final handlePtr = arena<Pointer>();
    final opened = OpenPrinter(printerName.toPcwstr(allocator: arena), handlePtr, null);
    if (!opened.value) {
      throw PrinterException(
        'Cannot open printer "$printerName" (error ${opened.error}). '
        'Check that it is installed and switched on.',
      );
    }
    final printer = PRINTER_HANDLE(handlePtr.value);
    try {
      final doc = arena<DOC_INFO_1>();
      doc.ref
        ..pDocName = jobName.toPwstr(allocator: arena)
        ..pOutputFile = PWSTR(nullptr)
        ..pDatatype = 'RAW'.toPwstr(allocator: arena);
      if (StartDocPrinter(printer, 1, doc) == 0) {
        throw PrinterException('The printer refused the print job.');
      }
      try {
        if (!StartPagePrinter(printer)) throw PrinterException('The printer refused the page.');
        final buf = arena<Uint8>(data.length);
        buf.asTypedList(data.length).setAll(0, data);
        final written = arena<Uint32>();
        final ok = WritePrinter(printer, buf, data.length, written);
        EndPagePrinter(printer);
        if (!ok || written.value != data.length) {
          throw PrinterException('Printing stopped part-way (${written.value} of ${data.length} bytes sent).');
        }
      } finally {
        EndDocPrinter(printer);
      }
    } finally {
      ClosePrinter(printer);
    }
  });
}

/// Opens a Windows Settings page or a URL with the shell.
void openWithShell(String target) {
  if (!Platform.isWindows) return;
  using((arena) {
    ShellExecute(null, 'open'.toPcwstr(allocator: arena), target.toPcwstr(allocator: arena), null, null, SW_SHOWNORMAL);
  });
}
