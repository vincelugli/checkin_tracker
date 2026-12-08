import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/services/remote_sync_gateway.dart';
import 'package:checkin_track/ui/widgets/adaptive_primitives.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class SyncStatusBanner extends StatelessWidget {
  const SyncStatusBanner({
    super.key,
    required this.controller,
    required this.onOpenPairSettings,
  });

  final CheckInController controller;
  final VoidCallback onOpenPairSettings;

  String _statusHeadline() {
    if (controller.isSyncing) {
      return 'Syncing with linked database...';
    }
    return switch (controller.realtimeStatus) {
      RealtimeSyncStatus.subscribed => 'Live sync active',
      RealtimeSyncStatus.connecting => 'Connecting live subscription...',
      RealtimeSyncStatus.error => 'Live connection interrupted',
      RealtimeSyncStatus.disconnected => 'Paired • Tap Sync to refresh',
    };
  }

  String _subtitleText() {
    final err = controller.syncError;
    if (err != null && err.isNotEmpty) {
      return err;
    }
    final isLive = controller.realtimeStatus == RealtimeSyncStatus.subscribed;
    final syncedAt = controller.lastSyncedAt;
    if (syncedAt == null) {
      return isLive
          ? 'Changes from ${controller.otherPartnerName} appear automatically.'
          : 'Tap Sync Now to refresh check-ins.';
    }
    final formatted = DateFormat('h:mm a').format(syncedAt.toLocal());
    return isLive
        ? 'Last synced $formatted • Auto-updating'
        : 'Last synced $formatted';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final profile = controller.profile;

    if (!profile.isPairedRemotely) {
      if (!controller.isRemoteConfigured) {
        return const SizedBox.shrink();
      }
      return AdaptiveCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.cloud_off_outlined, size: 18, color: scheme.primary),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Pair devices to receive live check-in updates.',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
            AdaptiveSecondaryButton(
              label: 'Pair',
              onPressed: onOpenPairSettings,
            ),
          ],
        ),
      );
    }

    final isLive = controller.realtimeStatus == RealtimeSyncStatus.subscribed;
    final hasError =
        controller.realtimeStatus == RealtimeSyncStatus.error ||
        controller.syncError != null;
    final dotColor = hasError
        ? scheme.error
        : (isLive ? scheme.primary : scheme.tertiary);

    return AdaptiveCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _statusHeadline(),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  _subtitleText(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: hasError ? scheme.error : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AdaptiveSecondaryButton(
            label: controller.isSyncing ? 'Syncing...' : 'Sync Now',
            onPressed: controller.isSyncing
                ? null
                : () => controller.syncNow(forceReconnect: true),
          ),
        ],
      ),
    );
  }
}
