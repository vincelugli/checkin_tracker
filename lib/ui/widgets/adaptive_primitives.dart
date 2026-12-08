import 'package:cupertino_ui/cupertino_ui.dart' hide RefreshCallback;
import 'package:material_ui/material_ui.dart';

bool isCupertinoPlatform(BuildContext context) {
  final platform = Theme.of(context).platform;
  return platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
}

class AdaptiveCard extends StatelessWidget {
  const AdaptiveCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.tinted = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final cupertino = isCupertinoPlatform(context);
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(cupertino ? 16 : 24);
    final backgroundColor = tinted
        ? scheme.secondaryContainer
        : scheme.surfaceContainerLow;

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: radius,
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      padding: padding,
      child: child,
    );
  }
}

class AdaptivePrimaryButton extends StatelessWidget {
  const AdaptivePrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final cupertino = isCupertinoPlatform(context);
    Widget button;
    if (cupertino) {
      button = CupertinoButton.filled(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        borderRadius: BorderRadius.circular(14),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    } else if (icon != null) {
      button = FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
    } else {
      button = FilledButton(onPressed: onPressed, child: Text(label));
    }

    if (!expand) {
      return button;
    }
    return SizedBox(width: double.infinity, child: button);
  }
}

class AdaptiveSecondaryButton extends StatelessWidget {
  const AdaptiveSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cupertino = isCupertinoPlatform(context);

    if (cupertino) {
      return CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        color: selected ? scheme.primary : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
        minimumSize: const Size(32, 32),
        onPressed: onPressed,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected
                ? scheme.onPrimary
                : scheme.onSecondaryContainer,
          ),
        ),
      );
    }

    if (selected) {
      return FilledButton.tonal(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          visualDensity: VisualDensity.compact,
        ),
        child: Text(label),
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
      child: Text(label),
    );
  }
}

class AdaptiveSegmentedPicker<T extends Object> extends StatelessWidget {
  const AdaptiveSegmentedPicker({
    super.key,
    required this.value,
    required this.labels,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> labels;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    if (isCupertinoPlatform(context)) {
      return SizedBox(
        width: double.infinity,
        child: CupertinoSlidingSegmentedControl<T>(
          groupValue: value,
          children: {
            for (final entry in labels.entries)
              entry.key: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  entry.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          },
          onValueChanged: (selected) {
            if (selected != null) {
              onChanged(selected);
            }
          },
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final entry in labels.entries)
            ButtonSegment<T>(
              value: entry.key,
              label: Text(
                entry.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        selected: {value},
        onSelectionChanged: (selection) {
          if (selection.isNotEmpty) {
            onChanged(selection.first);
          }
        },
      ),
    );
  }
}

class AdaptiveTextInput extends StatelessWidget {
  const AdaptiveTextInput({
    super.key,
    required this.controller,
    required this.placeholder,
    this.maxLines = 1,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String placeholder;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (isCupertinoPlatform(context)) {
      return CupertinoTextField(
        controller: controller,
        placeholder: placeholder,
        maxLines: maxLines,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        style: TextStyle(color: scheme.onSurface, fontSize: 14),
        placeholderStyle: TextStyle(
          color: scheme.onSurfaceVariant,
          fontSize: 14,
        ),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        onChanged: onChanged,
        onSubmitted: onSubmitted,
      );
    }

    return TextField(
      controller: controller,
      maxLines: maxLines,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: placeholder,
        isDense: true,
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
      ),
    );
  }
}

class AdaptiveRatingSlider extends StatefulWidget {
  const AdaptiveRatingSlider({
    super.key,
    required this.rating,
    required this.onCommitted,
  });

  final int rating;
  final ValueChanged<int> onCommitted;

  @override
  State<AdaptiveRatingSlider> createState() => _AdaptiveRatingSliderState();
}

class _AdaptiveRatingSliderState extends State<AdaptiveRatingSlider> {
  late int _draftRating;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _draftRating = widget.rating;
  }

  @override
  void didUpdateWidget(covariant AdaptiveRatingSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && oldWidget.rating != widget.rating) {
      _draftRating = widget.rating;
    }
  }

  void _handleDragUpdate(double value) {
    setState(() {
      _isDragging = true;
      _draftRating = value.round();
    });
  }

  void _handleDragEnd(double value) {
    final committed = value.round();
    setState(() {
      _isDragging = false;
      _draftRating = committed;
    });
    if (committed != widget.rating) {
      widget.onCommitted(committed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cupertino = isCupertinoPlatform(context);
    final slider = cupertino
        ? SizedBox(
            width: double.infinity,
            child: CupertinoSlider(
              value: _draftRating.toDouble(),
              min: 0,
              max: 10,
              divisions: 10,
              onChanged: _handleDragUpdate,
              onChangeEnd: _handleDragEnd,
            ),
          )
        : Slider(
            value: _draftRating.toDouble(),
            min: 0,
            max: 10,
            divisions: 10,
            label: '$_draftRating/10',
            onChanged: _handleDragUpdate,
            onChangeEnd: _handleDragEnd,
          );

    return Row(
      children: [
        Expanded(child: slider),
        SizedBox(
          width: 48,
          child: Text(
            '$_draftRating/10',
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
