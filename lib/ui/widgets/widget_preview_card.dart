import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/ui/widgets/adaptive_primitives.dart';
import 'package:material_ui/material_ui.dart';

class WidgetPreviewCard extends StatelessWidget {
  const WidgetPreviewCard({
    super.key,
    required this.snapshot,
    required this.canPinWidget,
    required this.onPinWidget,
    required this.onTapRate,
  });

  final WidgetSnapshot snapshot;
  final bool canPinWidget;
  final VoidCallback onPinWidget;
  final VoidCallback onTapRate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cupertino = isCupertinoPlatform(context);
    final focusProgress = (snapshot.focusRating / 10).clamp(0.0, 1.0);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(cupertino ? 26 : 28),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cupertino
                          ? 'MY WEEKLY COMMITMENTS'
                          : "${snapshot.ownerName}'s Weekly Focus & Tasks",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: cupertino ? 0.5 : 0,
                        color: cupertino ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cupertino
                          ? '${snapshot.weekLabel} • ${snapshot.ownerName}'
                          : '${snapshot.weekLabel} • ${snapshot.completedTaskCount}/${snapshot.totalTaskCount} tasks done',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: cupertino
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onTapRate,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(cupertino ? 999 : 12),
                  ),
                  child: Text(
                    '${snapshot.averageRating.toStringAsFixed(1)}/10',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cupertino ? scheme.surface : scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
              border: cupertino
                  ? Border.all(color: scheme.outlineVariant)
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      cupertino ? 'WEEKLY FOCUS' : 'Weekly Focus',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cupertino
                            ? scheme.primary
                            : scheme.onSecondaryContainer,
                      ),
                    ),
                    Text(
                      '${snapshot.focusCompleted ? "✓ " : ""}${snapshot.focusRating}/10',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cupertino
                            ? scheme.onSurface
                            : scheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  snapshot.focusTitle.isEmpty
                      ? 'No weekly focus set yet'
                      : snapshot.focusTitle,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: cupertino
                        ? scheme.onSurface
                        : scheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: focusProgress,
                    minHeight: 6,
                    backgroundColor: scheme.outlineVariant.withValues(
                      alpha: 0.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'MY TASKS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '${snapshot.completedTaskCount}/${snapshot.totalTaskCount} completed',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (snapshot.tasks.isEmpty)
                  Text(
                    'Add tasks in New Week to track them on your home screen.',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else
                  for (var i = 0; i < snapshot.tasks.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _TaskWidgetRow(item: snapshot.tasks[i]),
                  ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  cupertino
                      ? 'Home Screen Widget preview • Long-press iOS Home Screen → + → Check-In'
                      : 'Home Screen Widget preview • Syncs automatically on changes',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (canPinWidget) ...[
                const SizedBox(width: 8),
                AdaptiveSecondaryButton(
                  label: 'Pin Widget',
                  onPressed: onPinWidget,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _TaskWidgetRow extends StatelessWidget {
  const _TaskWidgetRow({required this.item});

  final WidgetTaskItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${item.isCompleted ? "✓" : "○"} ${item.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${item.rating}/10',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: (item.rating / 10).clamp(0.0, 1.0),
            minHeight: 4,
            backgroundColor: scheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
      ],
    );
  }
}
