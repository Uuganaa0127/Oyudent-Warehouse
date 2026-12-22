part of '../main.dart';

class OyudentWarehouseApp extends StatelessWidget {
  const OyudentWarehouseApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Oyudent Warehouse',
    locale: const Locale('mn'),
    supportedLocales: const [Locale('mn')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      canvasColor: panelColor,
      splashFactory: InkRipple.splashFactory,
      splashColor: const Color(0x180083A8),
      iconTheme: const IconThemeData(color: muted),
      listTileTheme: const ListTileThemeData(
        iconColor: muted,
        textColor: ink,
        selectedColor: green,
        selectedTileColor: activeSurface,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: aquaGlow,
          minimumSize: const Size(42, 42),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: panelColor,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: panelColor,
        indicatorColor: activeSurface,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected) ? green : muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? green : muted,
          ),
        ),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        iconColor: green,
        collapsedIconColor: muted,
        textColor: green,
        collapsedTextColor: ink,
      ),
      hoverColor: const Color(0x0D007BAD),
      focusColor: const Color(0x200073AC),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: aquaGlow,
        selectionColor: Color(0x4529B8DC),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: panelColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: lineColor),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: ink,
        actionTextColor: Color(0xFF73F1D6),
        contentTextStyle: TextStyle(color: panelColor),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: inputSurface,
        selectedColor: activeSurface,
        side: const BorderSide(color: lineColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      dataTableTheme: const DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(deepSpaceMid),
        headingTextStyle: TextStyle(
          color: aquaGlow,
          fontWeight: FontWeight.w600,
        ),
      ),

      scaffoldBackgroundColor: canvas,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: green,
            brightness: Brightness.light,
            surface: panelColor,
          ).copyWith(
            surfaceTint: Colors.transparent,
            surfaceContainerLowest: deepSpace,
            surfaceContainerLow: inputSurface,
            surfaceContainer: panelColor,
            surfaceContainerHigh: deepSpaceMid,
            surfaceContainerHighest: deepSpaceMid,
            outlineVariant: lineColor,
            secondaryContainer: activeSurface,
            onSecondaryContainer: aquaGlow,
            onSecondary: deepSpace,
            onTertiary: deepSpace,
            errorContainer: errorSurface,
            onErrorContainer: errorInk,
            primary: green,
            onPrimary: deepSpace,
            secondary: aquaGlow,
            tertiary: violet,
            error: errorInk,
            onSurface: ink,
            onSurfaceVariant: muted,
            outline: inputOutline,
            primaryContainer: activeSurface,
            onPrimaryContainer: green,
          ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: green,
          foregroundColor: deepSpace,
          minimumSize: const Size(44, 42),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: green,
          minimumSize: const Size(44, 42),
          side: const BorderSide(color: lineColor),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panelColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: lineColor),
        ),
      ),

      dividerTheme: const DividerThemeData(color: lineColor, thickness: 1),
      tooltipTheme: TooltipThemeData(
        textStyle: const TextStyle(color: panelColor),
        decoration: BoxDecoration(
          color: ink,
          borderRadius: BorderRadius.circular(8),
        ),
      ),

      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: green,
        linearTrackColor: lineColor,
        linearMinHeight: 5,
      ),
      visualDensity: VisualDensity.standard,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        hintStyle: const TextStyle(color: Color(0xFF596F88), fontSize: 14),
        labelStyle: const TextStyle(color: muted),
        floatingLabelStyle: const TextStyle(
          color: aquaGlow,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: muted,
        suffixIconColor: muted,
        fillColor: inputSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: inputOutline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: inputOutline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: aquaGlow, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
      ),
      cardTheme: CardThemeData(
        color: panelColor,
        elevation: 0,
        shadowColor: const Color(0x160A1424),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: lineColor),
        ),
        margin: const EdgeInsets.symmetric(vertical: 6),
      ),
    ),
    home: const LoginPage(),
  );
}
