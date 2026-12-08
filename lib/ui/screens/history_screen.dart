import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/ui/widgets/adaptive_primitives.dart';
import 'package:material_ui/material_ui.dart';

enum HistoryViewFilter {
  both,
  mine,
  partner,
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.controller,
    required this.onRateWeek,
    required this.onEditWeek,
  });

  final CheckInController controller;
  final ValueChanged<String> onRateWeek;
  final ValueChanged<String> onEditWeek;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String? _expandedWeekIso;
  HistoryViewFilter _filter = HistoryViewFilter.both;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final allHistory = widget.controller.sortedHistory;
    final profile = widget.controller.profile;
    final myRole = profile.currentRole;
    final otherRole = widget.controller.otherRole;
    final history = switch (_filter) {
      HistoryViewFilter.both => allHistory,
      HistoryViewFilter.mine =>
        allHistory
            .where((week) => week.entryFor(myRole).hasContent)
            .toList(growable: false),
      HistoryViewFilter.partner =>
        allHistory
            .where((week) => week.entryFor(otherRole).hasContent)
            .toList(growable: false),
    };
    final expandedIso =
        _expandedWeekIso ??
        (history.isNotEmpty ? history.first.weekStartIso : null);

    final displayedAverage = switch (_filter) {
      HistoryViewFilter.both => widget.controller.overallAverageRating,
      HistoryViewFilter.mine => widget.controller.averageRatingForRole(myRole),
      HistoryViewFilter.partner => widget.controller.averageRatingForRole(
        otherRole,
      ),
    };

    return RefreshIndicator.adaptive(
      onRefresh: () => widget.controller.syncNow(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          AdaptiveSegmentedPicker<HistoryViewFilter>(
            value: _filter,
            labels: {
              HistoryViewFilter.both: 'Both',
              HistoryViewFilter.mine: 'Mine (${profile.currentOwnerName})',
              HistoryViewFilter.partner: widget.controller.otherPartnerName,
            },
            onChanged: (next) => setState(() {
              _filter = next;
            }),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  value: '${widget.controller.consecutiveWeekStreak}',
                  label: 'Week Streak',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatTile(
                  value: displayedAverage.toStringAsFixed(1),
                  label: 'Avg Rating',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatTile(
                  value:
                      '${widget.controller.completedFunWeeksCount}/${history.length}',
                  label: 'Fun Dates',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (history.isEmpty)
            AdaptiveCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'No check-ins recorded yet',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Start your first weekly check-in to build your history.',
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AdaptivePrimaryButton(
                    label: 'Create First Check-In',
                    onPressed: () =>
                        widget.onEditWeek(widget.controller.currentWeekIso),
                  ),
                ],
              ),
            )
          else
            for (final week in history)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _HistoryWeekCard(
                  week: week,
                  profile: profile,
                  filter: _filter,
                  isCurrentWeek:
                      week.weekStartIso == widget.controller.currentWeekIso,
                  isPreviousWeek:
                      week.weekStartIso == widget.controller.previousWeekIso,
                  isExpanded: expandedIso == week.weekStartIso,
                  onToggleExpand: () => setState(() {
                    _expandedWeekIso = expandedIso == week.weekStartIso
                        ? ''
                        : week.weekStartIso;
                  }),
                  onRate: () => widget.onRateWeek(week.weekStartIso),
                  onEdit: () => widget.onEditWeek(week.weekStartIso),
                ),
              ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AdaptiveCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _HistoryWeekCard extends StatelessWidget {
  const _HistoryWeekCard({
    required this.week,
    required this.profile,
    required this.filter,
    required this.isCurrentWeek,
    required this.isPreviousWeek,
    required this.isExpanded,
    required this.onToggleExpand,
    required this.onRate,
    required this.onEdit,
  });

  final WeeklyCheckIn week;
  final SpaceProfile profile;
  final HistoryViewFilter filter;
  final bool isCurrentWeek;
  final bool isPreviousWeek;
  final bool isExpanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onRate;
  final VoidCallback onEdit;

  List<PartnerRole> _visibleRoles() {
    final myRole = profile.currentRole;
    final otherRole = myRole == PartnerRole.partnerA
        ? PartnerRole.partnerB
        : PartnerRole.partnerA;
    return switch (filter) {
      HistoryViewFilter.both => [PartnerRole.partnerA, PartnerRole.partnerB],
      HistoryViewFilter.mine => [myRole],
      HistoryViewFilter.partner => [otherRole],
    };
  }

  String _headerTasksSummary(List<PartnerRole> roles) {
    return roles
        .map((role) {
          final entry = week.entryFor(role);
          final name = profile.nameFor(role);
          return '$name ${entry.completedTaskCount}/${entry.visibleTaskCount} tasks';
        })
        .join(' • ');
  }

  double _headerScore(List<PartnerRole> roles) {
    if (roles.length == 2) {
      return week.combinedAverageRating;
    }
    return week.entryFor(roles.single).averageRating;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final badge = isCurrentWeek
        ? 'Current'
        : (isPreviousWeek ? 'Last Week' : 'Archived');
    final roles = _visibleRoles();
    final tasksSummary = _headerTasksSummary(roles);
    final score = _headerScore(roles);

    return AdaptiveCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onToggleExpand,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                week.weekRangeLabel,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                badge,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tasksSummary,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${score.toStringAsFixed(1)} / 10',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isExpanded ? 'Hide ▲' : 'View ▼',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < roles.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    _HistoryPartnerDetailSection(
                      partnerName: profile.nameFor(roles[i]),
                      recipientName: profile.partnerNameFor(roles[i]),
                      entry: week.entryFor(roles[i]),
                    ),
                  ],
                  if (week.funItems.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Fun Together: ${week.funItems.map((f) => f.title).join(", ")}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                          Text(
                            week.anyFunCompleted ? '✓ Done' : 'Planned',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      AdaptiveSecondaryButton(label: 'Rate', onPressed: onRate),
                      const SizedBox(width: 8),
                      AdaptiveSecondaryButton(label: 'Edit', onPressed: onEdit),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HistoryPartnerDetailSection extends StatelessWidget {
  const _HistoryPartnerDetailSection({
    required this.partnerName,
    required this.recipientName,
    required this.entry,
  });

  final String partnerName;
  final String recipientName;
  final PartnerCheckIn entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final visibleTasks = entry.tasks
        .where((task) => task.hasContent)
        .toList(growable: false);

    return Container(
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "$partnerName's Check-In",
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${entry.averageRating.toStringAsFixed(1)}/10 avg',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Gratitude to $recipientName: “${entry.gratitude.trim().isEmpty ? "—" : entry.gratitude.trim()}”',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          Text(
            entry.focus.hasContent
                ? 'Focus: ${entry.focus.title} '
                      '(${entry.focus.rating}/10${entry.focus.isCompleted ? " ✓" : ""})'
                : 'Focus: —',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          if (visibleTasks.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'TASKS (${entry.completedTaskCount}/${visibleTasks.length})',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            for (final task in visibleTasks)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${task.isCompleted ? "✓" : "○"} ${task.title}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${task.rating}/10',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
