import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../printing/printer_config.dart';
import '../printing/windows_printer.dart';
import '../app_state.dart';

/// Find, choose and test the receipt printer.
class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({super.key});

  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  late final _app = AppScope.read(context);
  late PrinterConfig _config = _app.store.printer;
  List<InstalledPrinter> _printers = const [];
  String? _error;
  bool _searching = false;
  bool _testing = false;
  bool _showAll = false;

  @override
  void initState() {
    super.initState();
    _search();
  }

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final found = listPrinters();
      setState(() => _printers = found);
      if (!Platform.isWindows) _error = 'Printers can only be listed on Windows.';
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _update(PrinterConfig config) async {
    setState(() => _config = config);
    await _app.store.setPrinter(config);
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    final result = await _app.printer.printTestPage(_config);
    if (!mounted) return;
    setState(() => _testing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.ok ? 'Test page sent to ${_config.printerName}.' : result.error!),
        backgroundColor: result.ok ? null : Theme.of(context).colorScheme.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final receiptPrinters = _printers.where((p) => p.looksLikeReceiptPrinter).toList();
    final shown = _showAll || receiptPrinters.isEmpty
        ? _printers.where((p) => _showAll || !isVirtualPrinterName(p.name)).toList()
        : receiptPrinters;
    final selectedMissing = _config.isConfigured && !_printers.any((p) => p.name == _config.printerName);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Receipt printer', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        const Text('Selected receipts print directly on this printer, cut after each receipt.'),
        const SizedBox(height: 20),

        // Available printers
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Printers on this PC', style: theme.textTheme.titleMedium)),
                    FilterChip(
                      label: const Text('Show all printers'),
                      selected: _showAll,
                      onSelected: (v) => setState(() => _showAll = v),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: _searching ? null : _search,
                      icon: _searching
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.search),
                      label: const Text('Search again'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_error != null) Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                if (!_showAll && receiptPrinters.isEmpty && _printers.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'No printer was recognised as an 80mm receipt printer, so all printers are shown. '
                      'Pick yours and print a test page.',
                    ),
                  ),
                if (_printers.isEmpty && !_searching && _error == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No printers found. Connect the printer (USB, network or Bluetooth), install its '
                      'Windows driver, then search again.',
                    ),
                  ),
                if (selectedMissing)
                  ListTile(
                    leading: Icon(Icons.warning_amber, color: theme.colorScheme.error),
                    title: Text(_config.printerName!),
                    subtitle: const Text('Selected, but not found now. Is it switched on and connected?'),
                  ),
                RadioGroup<String>(
                  groupValue: _config.printerName,
                  onChanged: (v) => _update(_config.copyWith(printerName: v)),
                  child: Column(
                    children: [
                      for (final p in shown)
                        RadioListTile<String>(
                          value: p.name,
                          title: Row(
                            children: [
                              Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis)),
                              if (p.looksLikeReceiptPrinter) ...[
                                const SizedBox(width: 8),
                                const Chip(label: Text('Receipt printer'), visualDensity: VisualDensity.compact),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            [
                              p.connection,
                              if (p.driver.isNotEmpty) p.driver,
                              if (p.isDefault) 'Windows default',
                              if (p.isOffline) 'OFFLINE',
                            ].join(' - '),
                          ),
                          secondary: Icon(
                            p.isBluetooth
                                ? Icons.bluetooth
                                : p.isUsb
                                ? Icons.usb
                                : p.connection == 'Network'
                                ? Icons.lan
                                : Icons.print,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Pair / add
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Connect a new printer', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                const Text(
                  'USB: plug it in and install the driver from the printer\'s CD or website.\n'
                  'Bluetooth: switch the printer on, pair it in Windows (PIN is usually 0000 or 1234), '
                  'then add it as a printer.\n'
                  'Network / Wi-Fi: add it in Windows Printers & scanners by its IP address.\n'
                  'Then come back here and press "Search again".',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => openWithShell('ms-settings:bluetooth'),
                      icon: const Icon(Icons.bluetooth_searching),
                      label: const Text('Pair Bluetooth printer'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => openWithShell('ms-settings:printers'),
                      icon: const Icon(Icons.add),
                      label: const Text('Printers & scanners'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Options
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Print options', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 80, label: Text('80 mm paper')),
                    ButtonSegment(value: 58, label: Text('58 mm paper')),
                  ],
                  selected: {_config.paperWidthMm},
                  onSelectionChanged: (s) => _update(_config.copyWith(paperWidthMm: s.first)),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Full cut')),
                    ButtonSegment(value: true, label: Text('Partial cut')),
                  ],
                  selected: {_config.partialCut},
                  onSelectionChanged: (s) => _update(_config.copyWith(partialCut: s.first)),
                ),
                const SizedBox(height: 4),
                Text('The paper is always cut after each receipt.', style: theme.textTheme.bodySmall),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Print church logo'),
                  value: _config.printLogo,
                  onChanged: (v) => _update(_config.copyWith(printLogo: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Print signature'),
                  value: _config.printSignature,
                  onChanged: (v) => _update(_config.copyWith(printSignature: v)),
                ),
                Row(
                  children: [
                    const Expanded(child: Text('Extra space before cut (lines)')),
                    IconButton(
                      onPressed: _config.feedLinesBeforeCut > 0
                          ? () => _update(_config.copyWith(feedLinesBeforeCut: _config.feedLinesBeforeCut - 1))
                          : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Text('${_config.feedLinesBeforeCut}'),
                    IconButton(
                      onPressed: _config.feedLinesBeforeCut < 10
                          ? () => _update(_config.copyWith(feedLinesBeforeCut: _config.feedLinesBeforeCut + 1))
                          : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _config.isConfigured && !_testing ? _test : null,
            icon: _testing
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.receipt_long),
            label: const Text('Print test page'),
          ),
        ),
      ],
    );
  }
}
