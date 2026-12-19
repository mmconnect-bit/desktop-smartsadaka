/// The receipt printer chosen in Printer settings.
class PrinterConfig {
  const PrinterConfig({
    this.printerName,
    this.paperWidthMm = 80,
    this.partialCut = false,
    this.printLogo = true,
    this.printSignature = true,
    this.feedLinesBeforeCut = 0,
  });

  /// Windows printer name, or null when none has been chosen yet.
  final String? printerName;

  /// 80 or 58.
  final int paperWidthMm;

  /// Partial cut leaves a small tab; full cut separates the receipt.
  final bool partialCut;
  final bool printLogo;
  final bool printSignature;

  /// Extra blank lines before each cut, for printers that cut too close.
  final int feedLinesBeforeCut;

  bool get isConfigured => printerName != null && printerName!.isNotEmpty;

  int get columns => paperWidthMm == 58 ? 32 : 48;

  int get dotsWidth => paperWidthMm == 58 ? 384 : 576;

  PrinterConfig copyWith({
    String? printerName,
    int? paperWidthMm,
    bool? partialCut,
    bool? printLogo,
    bool? printSignature,
    int? feedLinesBeforeCut,
  }) => PrinterConfig(
    printerName: printerName ?? this.printerName,
    paperWidthMm: paperWidthMm ?? this.paperWidthMm,
    partialCut: partialCut ?? this.partialCut,
    printLogo: printLogo ?? this.printLogo,
    printSignature: printSignature ?? this.printSignature,
    feedLinesBeforeCut: feedLinesBeforeCut ?? this.feedLinesBeforeCut,
  );

  Map<String, dynamic> toJson() => {
    'printerName': printerName,
    'paperWidthMm': paperWidthMm,
    'partialCut': partialCut,
    'printLogo': printLogo,
    'printSignature': printSignature,
    'feedLinesBeforeCut': feedLinesBeforeCut,
  };

  factory PrinterConfig.fromJson(Map<String, dynamic> json) => PrinterConfig(
    printerName: json['printerName'] as String?,
    paperWidthMm: (json['paperWidthMm'] as num?)?.toInt() == 58 ? 58 : 80,
    partialCut: json['partialCut'] == true,
    printLogo: json['printLogo'] != false,
    printSignature: json['printSignature'] != false,
    feedLinesBeforeCut: ((json['feedLinesBeforeCut'] as num?) ?? 0).toInt().clamp(0, 10),
  );
}
