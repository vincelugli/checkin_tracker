import 'dart:async';

import 'package:checkin_track/main.dart';
import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/services/remote_sync_gateway.dart';
import 'package:checkin_track/services/widget_bridge.dart';
import 'package:checkin_track/ui/screens/history_screen.dart';
import 'package:cupertino_ui/cupertino_ui.dart' hide RefreshCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestWidgetBridge implements WidgetBridge {
  WidgetSnapshot? latestSnapshot;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> publishSnapshot(WidgetSnapshot snapshot) async {
    latestSnapshot = snapshot;
  }

  @override
  Future<bool> canPinWidget() async => false;

  @override
  Future<void> requestPinWidget() async {}
}

class LiveTestRemoteGateway extends NoopRemoteSyncGateway {
  final StreamController<WeeklyCheckIn> stream =
      StreamController<WeeklyCheckIn>.broadcast();
  int fetchCount = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<RemoteSpaceInfo> createSpace({
    required String myName,
    required String partnerPlaceholderName,
  }) async {
    return RemoteSpaceInfo(
      spaceId: 'space-live',
      inviteCode: 'LIVE123456',
      partnerAName: myName,
      partnerBName: partnerPlaceholderName,
      assignedRole: PartnerRole.partnerA,
    );
  }

  @override
  Future<RemoteSpaceInfo?> fetchSpace(
    String spaceId,
    PartnerRole currentRole,
  ) async {
    return RemoteSpaceInfo(
      spaceId: spaceId,
      inviteCode: 'LIVE123456',
      partnerAName: 'Alex',
      partnerBName: 'Sam',
      assignedRole: currentRole,
    );
  }

  @override
  Future<List<WeeklyCheckIn>> fetchCheckIns(String spaceId) async {
    fetchCount++;
    return const [];
  }

  @override
  Future<WeeklyCheckIn> upsertSlices({
    required String spaceId,
    required String weekStartIso,
    PartnerCheckIn? partnerA,
    PartnerCheckIn? partnerB,
    List<FunItem>? funItems,
  }) async {
    return WeeklyCheckIn(
      weekStartIso: weekStartIso,
      partnerA: partnerA ?? PartnerCheckIn.empty('fa'),
      partnerB: partnerB ?? PartnerCheckIn.empty('fb'),
      funItems: funItems ?? const [],
      updatedAt: DateTime.utc(2026, 12, 8, 12),
    );
  }

  @override
  Stream<WeeklyCheckIn> watchCheckIns(
    String spaceId, {
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  }) {
    scheduleMicrotask(() {
      onStatusChanged?.call(RealtimeSyncStatus.subscribed);
    });
    return stream.stream;
  }

  @override
  Stream<RemoteSpaceInfo> watchSpace(
    String spaceId,
    PartnerRole currentRole, {
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  }) {
    scheduleMicrotask(() {
      onStatusChanged?.call(RealtimeSyncStatus.subscribed);
    });
    return const Stream.empty();
  }

  @override
  Future<void> dispose() async {
    if (!stream.isClosed) {
      await stream.close();
    }
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'iOS Cupertino flow creates check-in, rates commitments, and records history',
    (WidgetTester tester) async {
      final prefs = await SharedPreferences.getInstance();
      final bridge = TestWidgetBridge();
      final controller = CheckInController(
        preferences: prefs,
        widgetBridge: bridge,
        remoteGateway: NoopRemoteSyncGateway(),
        clock: () => DateTime(2026, 12, 8),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      await tester.pumpWidget(CheckInApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Week'));
      await tester.pumpAndSettle();
      final textFields = find.byType(CupertinoTextField);
      await tester.enterText(textFields.at(0), 'Thanks for making soup');
      await tester.enterText(textFields.at(1), 'Phones away at dinner');
      await tester.enterText(textFields.at(2), 'Call electrician');
      await tester.tap(find.text('Add Task'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Publish Week & Update Home Widgets'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Publish Week & Update Home Widgets'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rate').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark Done').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoNavigationBar), findsOneWidget);
      expect(find.byType(CupertinoTabBar), findsOneWidget);
      expect(bridge.latestSnapshot?.ownerName, 'Alex');
      expect(bridge.latestSnapshot?.focusTitle, 'Phones away at dinner');
      expect(bridge.latestSnapshot?.focusCompleted, isTrue);
      expect(bridge.latestSnapshot?.focusRating, 10);
      expect(find.textContaining('Thanks for making soup'), findsOneWidget);
      expect(find.textContaining('Call electrician'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Partner tab and History filter update automatically when partner pushes live DB changes',
    (WidgetTester tester) async {
      final prefs = await SharedPreferences.getInstance();
      final bridge = TestWidgetBridge();
      final liveRemote = LiveTestRemoteGateway();
      final controller = CheckInController(
        preferences: prefs,
        widgetBridge: bridge,
        remoteGateway: liveRemote,
        clock: () => DateTime(2026, 12, 8),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.createPairSpace(myName: 'Alex', partnerName: 'Sam');

      await tester.pumpWidget(CheckInApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Partner'));
      await tester.pumpAndSettle();
      liveRemote.stream.add(
        WeeklyCheckIn(
          weekStartIso: '2026-12-07',
          partnerA: PartnerCheckIn(
            gratitude: 'Alex gratitude note',
            focus: RatedCommitment(id: 'fa', title: 'Alex focus', rating: 6),
            tasks: [RatedCommitment(id: 'ta', title: 'Alex task', rating: 6)],
          ),
          partnerB: PartnerCheckIn(
            gratitude: 'Sam appreciates dinner',
            focus: RatedCommitment(
              id: 'fb',
              title: 'Sam evening reading',
              rating: 9,
              isCompleted: true,
            ),
            tasks: [
              RatedCommitment(
                id: 'tb',
                title: 'Sam pottery pickup',
                rating: 8,
                isCompleted: true,
              ),
            ],
          ),
          funItems: const [FunItem(id: 'f1', title: 'Night market')],
          updatedAt: DateTime.utc(2026, 12, 8, 15),
        ),
      );
      await tester.pumpAndSettle();
      final partnerFocusVisibleOnTab = find
          .text('Sam evening reading')
          .evaluate()
          .isNotEmpty;
      final partnerTaskVisibleOnTab = find
          .text('✓ Sam pottery pickup')
          .evaluate()
          .isNotEmpty;
      await tester.tap(find.text('Sync Now'));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedButton<HistoryViewFilter>),
          matching: find.text('Sam'),
        ),
      );
      await tester.pumpAndSettle();

      expect(partnerFocusVisibleOnTab, isTrue);
      expect(partnerTaskVisibleOnTab, isTrue);
      expect(liveRemote.fetchCount, greaterThanOrEqualTo(3));
      expect(find.text("Sam's Check-In"), findsOneWidget);
      expect(find.text("Alex's Check-In"), findsNothing);
      expect(find.text('8.5'), findsOneWidget);
      expect(find.text('✓ Sam pottery pickup'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Android Material 3 flow switches active owner and isolates Home Screen Widget',
    (WidgetTester tester) async {
      final prefs = await SharedPreferences.getInstance();
      final bridge = TestWidgetBridge();
      final controller = CheckInController(
        preferences: prefs,
        widgetBridge: bridge,
        remoteGateway: NoopRemoteSyncGateway(),
        clock: () => DateTime(2026, 12, 8),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.saveWeeklyCheckIn(
        WeeklyCheckIn(
          weekStartIso: '2026-12-07',
          partnerA: PartnerCheckIn(
            gratitude: 'Alex note',
            focus: RatedCommitment(id: 'fa', title: 'Alex focus item', rating: 7),
            tasks: [RatedCommitment(id: 'ta', title: 'Alex sole task', rating: 6)],
          ),
          partnerB: PartnerCheckIn(
            gratitude: 'Sam note',
            focus: RatedCommitment(id: 'fb', title: 'Sam focus item', rating: 9),
            tasks: [RatedCommitment(id: 'tb', title: 'Sam sole task', rating: 8)],
          ),
          funItems: const [FunItem(id: 'f1', title: 'Board game cafe')],
        ),
      );

      await tester.pumpWidget(CheckInApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ActionChip));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedButton<PartnerRole>),
          matching: find.text('Sam'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Profile & Update Widget'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('○ Sam sole task'), findsOneWidget);
      expect(find.text('○ Alex sole task'), findsNothing);
      expect(bridge.latestSnapshot?.ownerName, 'Sam');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
