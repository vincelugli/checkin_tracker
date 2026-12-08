import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/models/week_date_utils.dart';
import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/ui/widgets/adaptive_primitives.dart';
import 'package:material_ui/material_ui.dart';

class RateCheckInScreen extends StatefulWidget {
  const RateCheckInScreen({
    super.key,
    required this.controller,
    required this.initialWeekIso,
    required this.onEditWeek,
  });

  final CheckInController controller;
  final String initialWeekIso;
  final ValueChanged<String> onEditWeek;

  @override
  State<RateCheckInScreen> createState() => _RateCheckInScreenState();
}

class _RateCheckInScreenState extends State<RateCheckInScreen> {
  late String _weekIso;

  @override
  void initState() {
    super.initState();
    _weekIso = WeekDateUtils.normalizeIsoMonday(widget.initialWeekIso);
  }

  @override
  void didUpdateWidget(covariant RateCheckInScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialWeekIso != widget.initialWeekIso) {
      _weekIso = WeekDateUtils.normalizeIsoMonday(widget.initialWeekIso);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final checkIn = widget.controller.checkInFor(_weekIso);
    final exists = widget.controller.hasCheckInFor(_weekIso);
    final profile = widget.controller.profile;
    final prevIso = widget.controller.previousWeekIso;
    final currIso = widget.controller.currentWeekIso;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        if (_weekIso == prevIso || _weekIso == currIso)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AdaptiveSegmentedPicker<String>(
              value: _weekIso,
              labels: {
                prevIso: 'Previous Week',
                currIso: 'Current Week',
              },
              onChanged: (selected) => setState(() {
                _weekIso = selected;
              }),
            ),
          ),
        AdaptiveCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Older week',
                onPressed: () => setState(() {
                  _weekIso = WeekDateUtils.shiftWeeks(_weekIso, -1);
                }),
                icon: const Icon(Icons.chevron_left),
              ),
              Column(
                children: [
                  Text(
                    checkIn.weekRangeLabel,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Combined Avg ${checkIn.combinedAverageRating.toStringAsFixed(1)}/10',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
              IconButton(
                tooltip: 'Newer week',
                onPressed: () => setState(() {
                  _weekIso = WeekDateUtils.shiftWeeks(_weekIso, 1);
                }),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (!exists)
          AdaptiveCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No check-in logged for ${checkIn.weekRangeLabel}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Create entries for this week first to rate tasks and focuses.',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                AdaptivePrimaryButton(
                  label: 'Create Check-In for ${checkIn.weekRangeLabel}',
                  onPressed: () => widget.onEditWeek(_weekIso),
                ),
              ],
            ),
          )
        else ...[
          _PartnerRatingCard(
            partnerName: profile.partnerAName,
            role: PartnerRole.partnerA,
            entry: checkIn.partnerA,
            weekStartIso: _weekIso,
            controller: widget.controller,
          ),
          const SizedBox(height: 12),
          _PartnerRatingCard(
            partnerName: profile.partnerBName,
            role: PartnerRole.partnerB,
            entry: checkIn.partnerB,
            weekStartIso: _weekIso,
            controller: widget.controller,
          ),
          const SizedBox(height: 12),
          AdaptiveCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Fun Together',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (checkIn.funItems.isEmpty)
                  Text(
                    'No shared fun items recorded for this week.',
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else
                  for (final fun in checkIn.funItems)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              fun.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          AdaptiveSecondaryButton(
                            label: fun.isCompleted ? '✓ Happened!' : 'Not Yet',
                            selected: fun.isCompleted,
                            onPressed: () =>
                                widget.controller.toggleFunItemCompleted(
                                  weekStartIso: _weekIso,
                                  funItemId: fun.id,
                                ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PartnerRatingCard extends StatelessWidget {
  const _PartnerRatingCard({
    required this.partnerName,
    required this.role,
    required this.entry,
    required this.weekStartIso,
    required this.controller,
  });

  final String partnerName;
  final PartnerRole role;
  final PartnerCheckIn entry;
  final String weekStartIso;
  final CheckInController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AdaptiveCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "$partnerName's Commitments",
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Avg ${entry.averageRating.toStringAsFixed(1)}/10',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
          if (entry.gratitude.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Gratitude: “${entry.gratitude.trim()}”',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 12),
          if (entry.focus.hasContent)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Weekly Focus',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              entry.focus.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AdaptiveSecondaryButton(
                        label: entry.focus.isCompleted ? '✓ Done' : 'Mark Done',
                        selected: entry.focus.isCompleted,
                        onPressed: () => controller.toggleFocusCompleted(
                          weekStartIso: weekStartIso,
                          role: role,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AdaptiveRatingSlider(
                    rating: entry.focus.rating,
                    onCommitted: (val) => controller.updateFocusRating(
                      weekStartIso: weekStartIso,
                      role: role,
                      rating: val,
                    ),
                  ),
                ],
              ),
            ),
          if (entry.tasks.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'TASKS (${entry.completedTaskCount}/${entry.tasks.length} COMPLETED)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            for (final task in entry.tasks)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              task.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          AdaptiveSecondaryButton(
                            label: task.isCompleted ? '✓ Done' : 'Mark Done',
                            selected: task.isCompleted,
                            onPressed: () => controller.toggleTaskCompleted(
                              weekStartIso: weekStartIso,
                              role: role,
                              taskId: task.id,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      AdaptiveRatingSlider(
                        rating: task.rating,
                        onCommitted: (val) => controller.updateTaskRating(
                          weekStartIso: weekStartIso,
                          role: role,
                          taskId: task.id,
                          rating: val,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
