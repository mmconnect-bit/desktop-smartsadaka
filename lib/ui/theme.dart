import 'package:material_ui/material_ui.dart';

/// Design tokens. The look follows the WingaBox console (warm ivory canvas,
/// white light sidebar, rounded cards with hairline borders, small uppercase
/// labels; Inter for text, Cormorant Garamond for headings). As there, the
/// accent colours come from the logo: SDA teal for buttons, links and active
/// states, SDA gold for highlights.
class Brand {
  Brand._();

  // Logo colours
  static const primary = Color(0xFF0F5C50); // SDA teal: buttons, links, active
  static const primaryHover = Color(0xFF0B4A40);
  static const primaryDeep = Color(0xFF083A33); // result panels
  static const gold = Color(0xFFC9A23B); // SDA gold: highlights
  static const goldSoft = Color(0xFFFBF3DC);

  // Warm neutrals
  static const canvas = Color(0xFFF8F6F1); // page background (ivory)
  static const fill = Color(0xFFF1EDE4); // hover, soft fill
  static const line = Color(0xFFE6E0D4); // borders
  static const lineSoft = Color(0xFFF1EDE4); // table row lines
  static const placeholder = Color(0xFFCBC3B3);
  static const muted = Color(0xFF75716A);
  static const body = Color(0xFF4A4A58);
  static const ink = Color(0xFF1B1D30); // headings

  // Status
  static const ok = Color(0xFF1F8A4C);
  static const bad = Color(0xFFC0362C);
  static const warn = Color(0xFFB7791F);
  static const info = Color(0xFF8C8676);

  static const sans = 'Inter';
  static const display = 'CormorantGaramond';

  static const radius = 12.0; // buttons, inputs, menu items
  static const cardRadius = 16.0; // cards, panels, dialogs

  /// Small uppercase label ("label" utility / table headers / menu groups).
  static const label = TextStyle(fontFamily: sans, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: muted);

  /// Page / section titles ("h-title").
  static const title = TextStyle(fontFamily: display, fontSize: 30, height: 1.1, fontWeight: FontWeight.w700, color: ink, letterSpacing: -0.15);

  /// White card with a hairline border ("card" utility).
  static BoxDecoration card({Color color = Colors.white}) => BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(cardRadius),
        border: Border.all(color: line),
        boxShadow: const [BoxShadow(color: Color(0x0A1B1D30), blurRadius: 2, offset: Offset(0, 1))],
      );
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.primary,
    primary: Brand.primary,
    onPrimary: Colors.white,
    secondary: Brand.gold,
    onSecondary: Colors.white,
    error: Brand.bad,
    surface: Colors.white,
    onSurface: Brand.body,
    outline: Brand.line,
    outlineVariant: Brand.lineSoft,
  ).copyWith(
    primaryContainer: Brand.primary.withValues(alpha: 0.10),
    onPrimaryContainer: Brand.primaryHover,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Brand.canvas,
    surfaceContainer: Brand.canvas,
    surfaceContainerHigh: Brand.fill,
    surfaceContainerHighest: Brand.fill,
  );

  final radius = BorderRadius.circular(Brand.radius);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: Brand.sans, visualDensity: VisualDensity.standard);
  final text = base.textTheme.apply(bodyColor: Brand.body, displayColor: Brand.ink, fontFamily: Brand.sans);
  TextStyle display(double size) => TextStyle(fontFamily: Brand.display, fontSize: size, fontWeight: FontWeight.w700, color: Brand.ink, height: 1.15);

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c, width: w));
  final buttonShape = RoundedRectangleBorder(borderRadius: radius);
  const buttonText = TextStyle(fontFamily: Brand.sans, fontSize: 14, fontWeight: FontWeight.w600);
  const buttonPadding = EdgeInsets.symmetric(horizontal: 16, vertical: 14);

  return base.copyWith(
    scaffoldBackgroundColor: Brand.canvas,
    canvasColor: Brand.canvas,
    dividerColor: Brand.line,
    splashFactory: InkSparkle.splashFactory,
    textTheme: text.copyWith(
      displayLarge: display(48),
      displayMedium: display(40),
      displaySmall: display(34),
      headlineLarge: display(32),
      headlineMedium: display(30),
      headlineSmall: display(26),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: Brand.ink, fontSize: 18),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: Brand.ink, fontSize: 15),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600, color: Brand.ink),
      bodyLarge: text.bodyLarge?.copyWith(fontSize: 14.5, color: Brand.body),
      bodyMedium: text.bodyMedium?.copyWith(fontSize: 13.5, color: Brand.body),
      bodySmall: text.bodySmall?.copyWith(fontSize: 12, color: Brand.muted),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      labelSmall: Brand.label,
    ),
    iconTheme: const IconThemeData(color: Brand.muted, size: 20),
    dividerTheme: const DividerThemeData(color: Brand.line, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.all(6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Brand.cardRadius), side: const BorderSide(color: Brand.line)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: Brand.primary.withValues(alpha: 0.35),
        disabledForegroundColor: Colors.white,
        shape: buttonShape,
        padding: buttonPadding,
        textStyle: buttonText,
        elevation: 0,
      ).copyWith(
        overlayColor: const WidgetStatePropertyAll(Color(0x14FFFFFF)),
        shadowColor: WidgetStatePropertyAll(Brand.primary.withValues(alpha: 0.6)),
        elevation: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? 0 : 1.5),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: Brand.ink,
        side: const BorderSide(color: Brand.line),
        shape: buttonShape,
        padding: buttonPadding,
        textStyle: buttonText,
      ).copyWith(overlayColor: const WidgetStatePropertyAll(Brand.fill)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Brand.primary, shape: buttonShape, textStyle: buttonText, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: Brand.muted, shape: buttonShape, hoverColor: Brand.fill),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(buttonShape),
        side: const WidgetStatePropertyAll(BorderSide(color: Brand.line)),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: Brand.sans, fontSize: 13, fontWeight: FontWeight.w600)),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Brand.primary : Colors.white),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : Brand.ink),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : Brand.muted),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: const TextStyle(color: Brand.placeholder, fontSize: 14),
      labelStyle: const TextStyle(color: Brand.muted, fontSize: 14),
      floatingLabelStyle: const TextStyle(color: Brand.primary, fontWeight: FontWeight.w600),
      prefixIconColor: Brand.muted,
      suffixIconColor: Brand.muted,
      border: border(Brand.line),
      enabledBorder: border(Brand.line),
      disabledBorder: border(Brand.lineSoft),
      focusedBorder: border(Brand.primary, 1.6),
      errorBorder: border(Brand.bad),
      focusedErrorBorder: border(Brand.bad, 1.6),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(Colors.white),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(Brand.cardRadius), side: const BorderSide(color: Brand.line))),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: const BorderSide(color: Brand.placeholder, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Brand.primary : Colors.white),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Brand.fill,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: const TextStyle(fontFamily: Brand.sans, fontSize: 12, fontWeight: FontWeight.w600, color: Brand.ink),
      padding: const EdgeInsets.symmetric(horizontal: 6),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: Brand.primary,
      unselectedLabelColor: Brand.muted,
      indicatorColor: Brand.primary,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: Brand.line,
      labelStyle: TextStyle(fontFamily: Brand.sans, fontSize: 13.5, fontWeight: FontWeight.w700),
      unselectedLabelStyle: TextStyle(fontFamily: Brand.sans, fontSize: 13.5, fontWeight: FontWeight.w600),
      tabAlignment: TabAlignment.start,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: display(26),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0x331B1D30),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Brand.cardRadius), side: const BorderSide(color: Brand.line)),
      textStyle: const TextStyle(fontFamily: Brand.sans, fontSize: 14, color: Brand.ink),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Brand.ink, borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(fontFamily: Brand.sans, fontSize: 12, color: Colors.white),
      waitDuration: const Duration(milliseconds: 400),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Brand.ink,
      contentTextStyle: const TextStyle(fontFamily: Brand.sans, fontSize: 14, color: Colors.white),
      actionTextColor: Brand.gold,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Brand.radius)),
      width: 520,
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: radius),
      iconColor: Brand.muted,
      titleTextStyle: const TextStyle(fontFamily: Brand.sans, fontSize: 14, fontWeight: FontWeight.w500, color: Brand.ink),
      subtitleTextStyle: const TextStyle(fontFamily: Brand.sans, fontSize: 12.5, color: Brand.muted),
    ),
    dataTableTheme: DataTableThemeData(
      headingTextStyle: Brand.label,
      dataTextStyle: const TextStyle(fontFamily: Brand.sans, fontSize: 13.5, color: Brand.body),
      headingRowColor: const WidgetStatePropertyAll(Colors.white),
      dataRowColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return Brand.primary.withValues(alpha: 0.07);
        if (s.contains(WidgetState.hovered)) return Brand.canvas;
        return Colors.white;
      }),
      dividerThickness: 1,
      horizontalMargin: 16,
      columnSpacing: 28,
    ),
    badgeTheme: const BadgeThemeData(backgroundColor: Brand.gold, textColor: Colors.white),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Brand.primary, linearTrackColor: Brand.fill),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: const WidgetStatePropertyAll(Brand.placeholder),
      radius: const Radius.circular(99),
      thickness: const WidgetStatePropertyAll(6),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Brand.primary : Brand.placeholder)),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Brand.primary : Brand.placeholder),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      headerBackgroundColor: Brand.primary,
      headerForegroundColor: Colors.white,
    ),
  );
}
