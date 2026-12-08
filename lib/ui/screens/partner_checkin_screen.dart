import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/ui/widgets/adaptive_primitives.dart';
import 'package:checkin_track/ui/widgets/sync_status_banner.dart';
import 'package:material_ui/material_ui.dart';

class PartnerCheckInScreen extends StatelessWidget {
  const PartnerCheckInScreen({
    super.key,
    required this.controller,
    required this.onOpenPairSettings,
    required this.onNavigateToEdit,
  });

  final CheckInController controller;
  final VoidCallback onOpenPairSettings;
  final ValueChanged<String> onNavigateToEdit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentIso = controller.currentWeekIso;
    final currentWeek = controller.checkInFor(currentIso);
    final partnerRole = controller.otherRole;
    final partnerName = controller.otherPartnerName;
    final myName = controller.profile.currentOwnerName;
    final partnerEntry = currentWeek.entryFor(partnerRole);
    final visibleTasks = partnerEntry.tasks
        .where((task) => task.hasContent)
        .toList(growable: false);
    final completedTasks = visibleTasks.where((task) => task.isCompleted).length;

    return RefreshIndicator.adaptive(
      onRefresh: () => controller.syncNow(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          if (controller.isRemoteConfigured || controller.profile.isPairedRemotely) ...[
            SyncStatusBanner(
              controller: controller,
              onOpenPairSettings: onOpenPairSettings,
            ),
            const SizedBox(height: 12),
          ],
          AdaptiveCard(
            tinted: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "$partnerName's Current Week",
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${currentWeek.weekRangeLabel} • $completedTasks/${visibleTasks.length} tasks done',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${partnerEntry.averageRating.toStringAsFixed(1)}/10 avg',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (!partnerEntry.hasContent)
            AdaptiveCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$partnerName hasn’t logged commitments for ${currentWeek.weekRangeLabel} yet.',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    controller.profile.isPairedRemotely
                        ? 'As soon as $partnerName publishes or rates their check-in, it will appear here automatically.'
                        : 'You can enter $partnerName’s items during your check-in or pair devices for live sync.',
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (controller.profile.isPairedRemotely)
                        AdaptivePrimaryButton(
                          label: controller.isSyncing
                              ? 'Syncing...'
                              : 'Sync Now',
                          onPressed: controller.isSyncing
                              ? null
                              : () => controller.syncNow(),
                        )
                      else
                        AdaptivePrimaryButton(
                          label: 'Enter Check-In Items',
                          onPressed: () => onNavigateToEdit(currentIso),
                        ),
                    ],
                  ),
                ],
              ),
            )
          else ...[
            AdaptiveCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'GRATITUDE TOWARDS ${myName.toUpperCase()}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    partnerEntry.gratitude.trim().isEmpty
                        ? 'No gratitude note recorded yet.'
                        : '“${partnerEntry.gratitude.trim()}”',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AdaptiveCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'WEEKLY FOCUS (NON-TASK)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                      if (partnerEntry.focus.hasContent)
                        Text(
                          '${partnerEntry.focus.isCompleted ? "✓ Completed" : "In Progress"} • ${partnerEntry.focus.rating}/10',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    partnerEntry.focus.hasContent
                        ? partnerEntry.focus.title
                        : 'No weekly focus set.',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (partnerEntry.focus.hasContent) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (partnerEntry.focus.rating / 10).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: scheme.outlineVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            AdaptiveCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "${partnerName.toUpperCase()}'S TASKS",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        '$completedTasks/${visibleTasks.length} completed',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (visibleTasks.isEmpty)
                    Text(
                      'No tasks listed for this week.',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  else
                    for (var i = 0; i < visibleTasks.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      _PartnerTaskRow(task: visibleTasks[i]),
                    ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            AdaptiveCard(
              tinted: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Something Fun Together',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  if (currentWeek.funItems.isEmpty)
                    Text(
                      'No shared fun activity added for this week.',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSecondaryContainer,
                      ),
                    )
                  else
                    for (final fun in currentWeek.funItems)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${fun.isCompleted ? "✓" : "○"} ${fun.title}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              fun.isCompleted ? 'Completed' : 'Planned',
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
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PartnerTaskRow extends StatelessWidget {
  const _PartnerTaskRow({required this.task});

  final RatedCommitment task;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
            children: [
              Expanded(
                child: Text(
                  '${task.isCompleted ? "✓" : "○"} ${task.title}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${task.rating}/10',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (task.rating / 10).clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: scheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}
