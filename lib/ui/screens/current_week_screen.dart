import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/ui/widgets/adaptive_primitives.dart';
import 'package:checkin_track/ui/widgets/sync_status_banner.dart';
import 'package:checkin_track/ui/widgets/widget_preview_card.dart';
import 'package:material_ui/material_ui.dart';

class CurrentWeekScreen extends StatelessWidget {
  const CurrentWeekScreen({
    super.key,
    required this.controller,
    required this.onNavigateToEdit,
    required this.onNavigateToRate,
    required this.onOpenPairSettings,
  });

  final CheckInController controller;
  final ValueChanged<String> onNavigateToEdit;
  final ValueChanged<String> onNavigateToRate;
  final VoidCallback onOpenPairSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final snapshot = controller.currentWidgetSnapshot;
    final currentIso = controller.currentWeekIso;
    final currentWeek = controller.checkInFor(currentIso);
    final profile = controller.profile;
    final hasCurrentWeek = controller.hasCheckInFor(currentIso);

    return RefreshIndicator.adaptive(
      onRefresh: () => controller.syncNow(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (controller.isRemoteConfigured || profile.isPairedRemotely) ...[
            SyncStatusBanner(
              controller: controller,
              onOpenPairSettings: onOpenPairSettings,
            ),
            const SizedBox(height: 12),
          ],
          WidgetPreviewCard(
            snapshot: snapshot,
            canPinWidget: controller.canPinHomeWidget,
            onPinWidget: controller.requestPinHomeWidget,
            onTapRate: () => onNavigateToRate(snapshot.weekStartIso),
          ),
          const SizedBox(height: 18),
          if (!hasCurrentWeek)
            AdaptiveCard(
              tinted: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ready for this week’s check-in?',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Log Gratitude, Weekly Focus, Tasks, and Something Fun Together for ${currentWeek.weekRangeLabel}.',
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AdaptivePrimaryButton(
                    label: 'Start This Week’s Check-In',
                    onPressed: () => onNavigateToEdit(currentIso),
                  ),
                ],
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Shared Check-In (${currentWeek.weekRangeLabel})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                AdaptiveSecondaryButton(
                  label: 'Edit',
                  onPressed: () => onNavigateToEdit(currentIso),
                ),
                const SizedBox(width: 8),
                AdaptiveSecondaryButton(
                  label: 'Rate',
                  onPressed: () => onNavigateToRate(currentIso),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _PartnerSummaryCard(
              partnerName: profile.partnerAName,
              recipientName: profile.partnerBName,
              entry: currentWeek.partnerA,
            ),
            const SizedBox(height: 10),
            _PartnerSummaryCard(
              partnerName: profile.partnerBName,
              recipientName: profile.partnerAName,
              entry: currentWeek.partnerB,
            ),
            const SizedBox(height: 10),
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
                      'No shared fun activity added yet.',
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
                            AdaptiveSecondaryButton(
                              label: fun.isCompleted ? 'Done' : 'Mark Done',
                              selected: fun.isCompleted,
                              onPressed: () =>
                                  controller.toggleFunItemCompleted(
                                    weekStartIso: currentIso,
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
      ),
    );
  }
}

class _PartnerSummaryCard extends StatelessWidget {
  const _PartnerSummaryCard({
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
    return AdaptiveCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                partnerName,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${entry.averageRating.toStringAsFixed(1)}/10 avg • ${entry.completedTaskCount}/${entry.visibleTaskCount} tasks',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          if (entry.gratitude.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Gratitude to $recipientName: “${entry.gratitude.trim()}”',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ],
          if (entry.focus.hasContent) ...[
            const SizedBox(height: 6),
            Text(
              'Focus: ${entry.focus.title} (${entry.focus.rating}/10${entry.focus.isCompleted ? " ✓" : ""})',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}
