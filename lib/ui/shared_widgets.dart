part of '../main.dart';

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: ink,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _TopBar extends StatelessWidget {
  final String title, subtitle;
  final Widget? trailing;
  const _TopBar({required this.title, required this.subtitle, this.trailing});
  @override
  Widget build(BuildContext context) {
    if (trailing == null) return const SizedBox.shrink();
    final actions = trailing!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: actions is Row
            ? Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 6,
                children: actions.children,
              )
            : actions,
      ),
    );
  }
}

class _ReferenceDropdown extends StatelessWidget {
  final String? initialValue, hint;
  final List<DropdownMenuItem<String>> items;
  final ValueChanged<String?>? onChanged;
  final InputDecoration decoration;

  const _ReferenceDropdown({
    required this.initialValue,
    required this.items,
    required this.onChanged,
    required this.decoration,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    final ids = <String>{};
    final choices = items.where((item) {
      final id = item.value;
      return id != null && id.trim().isNotEmpty && ids.add(id);
    }).toList();
    final selected = ids.contains(initialValue) ? initialValue : null;
    return InputDecorator(
      decoration: decoration,
      isEmpty: selected == null,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selected,
          hint: hint == null
              ? null
              : Text(hint!, overflow: TextOverflow.ellipsis),
          items: choices,
          onChanged: onChanged,
          isExpanded: true,
          isDense: true,
        ),
      ),
    );
  }
}

void _notice(BuildContext context, String message, {bool failed = false}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: failed ? errorSurface : activeSurface,
      content: Row(
        children: [
          Icon(
            failed ? Icons.error_outline : Icons.check_circle_outline,
            color: failed ? errorInk : green,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}

class _BusyBar extends StatelessWidget {
  final String label;
  const _BusyBar(this.label);
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            const SizedBox(height: 8),
            LinearProgressIndicator(semanticsLabel: label),
          ],
        ),
      ),
    ),
  );
}

String _money(double n) {
  final parts = n.toStringAsFixed(2).split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return parts.length == 2 && parts.last != '00'
      ? '$whole.${parts.last}'
      : whole;
}

String _receiptText(Iterable<dynamic> values) => values
    .where((v) => v is String || v is num)
    .map((v) => v.toString().trim())
    .firstWhere((s) => s.isNotEmpty, orElse: () => '');

double _orderNumber(dynamic value) => double.tryParse('$value') ?? 0;
