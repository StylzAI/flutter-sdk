import 'dart:math';

import '../material.dart';
import '../theme.dart';

class StylzChip extends StatelessWidget {
  const StylzChip(this.label, {super.key, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  static const _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);

  /// The height of a chip whose label fits on one line.
  static double heightIn(BuildContext context) {
    final style = StylzTheme.of(context).small;
    final text = MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    return max(48, (text + _padding.vertical).ceilToDouble());
  }

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        child: TextButton(
          onPressed: onTap,
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(48, 36)),
            padding: const WidgetStatePropertyAll(_padding),
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.standard,
            textStyle: WidgetStatePropertyAll(theme.small.copyWith(fontWeight: FontWeight.w600)),
            foregroundColor: WidgetStatePropertyAll(selected ? theme.onPrimary : theme.text),
            backgroundColor: WidgetStatePropertyAll(selected ? theme.primary : theme.surface),
            shape: const WidgetStatePropertyAll(StadiumBorder()),
            side: WidgetStatePropertyAll(
              BorderSide(color: selected ? theme.primary : theme.border),
            ),
          ),
          child: Text(label),
        ),
      ),
    );
  }
}

/// A row of chips that scrolls sideways, one of which is selected.
class StylzTabs extends StatelessWidget {
  const StylzTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.padding = EdgeInsets.zero,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: Row(
          children: [
            for (final (index, label) in labels.indexed)
              Padding(
                padding: EdgeInsetsDirectional.only(end: index == labels.length - 1 ? 0 : 8),
                child: StylzChip(
                  label,
                  selected: index == selected,
                  onTap: () => onSelect(index),
                ),
              ),
          ],
        ),
      );
}
