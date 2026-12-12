import 'package:shadcn_flutter/shadcn_flutter.dart';

/// Thin wrapper around shadcn's [Select] for the common "list of values
/// with labels" case.
class AppSelect<T> extends StatelessWidget {
  const AppSelect({
    super.key,
    required this.value,
    required this.options,
    required this.label,
    required this.onChanged,
    this.placeholder = 'Select…',
    this.icon,
    this.enabled = true,
  });

  final T? value;
  final List<T> options;
  final String Function(T) label;
  final ValueChanged<T?> onChanged;
  final String placeholder;
  final Widget Function(T)? icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Select<T>(
      value: value,
      enabled: enabled,
      onChanged: onChanged,
      // A null option ("All tags") is a real choice: show its own label.
      placeholder: Text(
        value == null && null is T && options.contains(null) ? label(null as T) : placeholder,
        overflow: TextOverflow.ellipsis,
      ),
      constraints: const BoxConstraints(minWidth: 140),
      popupConstraints: const BoxConstraints(maxHeight: 320),
      itemBuilder: (context, v) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[icon!(v), const SizedBox(width: 8)],
          Flexible(child: Text(label(v), overflow: TextOverflow.ellipsis)),
        ],
      ),
      popup: (context) => SelectPopup<T>(
        items: SelectItemList(
          children: [
            for (final o in options)
              SelectItemButton<T>(
                value: o,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[icon!(o), const SizedBox(width: 8)],
                    Flexible(child: Text(label(o), overflow: TextOverflow.ellipsis)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
