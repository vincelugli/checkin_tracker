import 'dart:async';

import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/models/week_date_utils.dart';
import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/services/remote_sync_gateway.dart';
import 'package:checkin_track/services/widget_bridge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordingWidgetBridge implements WidgetBridge {
  final List<WidgetSnapshot> published = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> publishSnapshot(WidgetSnapshot snapshot) async {
    published.add(WidgetSnapshot.fromJsonString(snapshot.toJsonString()));
  }

  @override
  Future<bool> canPinWidget() async => true;

  @override
  Future<void> requestPinWidget() async {}
}

class InMemoryRemoteSyncGateway implements RemoteSyncGateway {
  final Map<String, Map<String, WeeklyCheckIn>> weeksBySpace = {};
  final Map<String, RemoteSpaceInfo> spaceMeta = {};
  final List<String> leftSpaces = [];
  final StreamController<WeeklyCheckIn> incomingCheckIns =
      StreamController<WeeklyCheckIn>.broadcast();
  final StreamController<RemoteSpaceInfo> incomingSpaces =
      StreamController<RemoteSpaceInfo>.broadcast();
  ValueChanged<RealtimeSyncStatus>? latestCheckInStatusCallback;
  bool broadcastUpserts = true;
  bool failNextUpsert = false;
  int _serverTick = 1;

  DateTime _nextServerTimestamp() {
    _serverTick++;
    return DateTime.utc(2026, 12, 8, 18, 0, _serverTick);
  }

  @override
  bool get isConfigured => true;

  @override
  Future<RemoteSpaceInfo> createSpace({
    required String myName,
    required String partnerPlaceholderName,
  }) async {
    weeksBySpace.putIfAbsent('space-1', () => {});
    final info = RemoteSpaceInfo(
      spaceId: 'space-1',
      inviteCode: 'KITE4829XZ',
      partnerAName: myName,
      partnerBName: partnerPlaceholderName,
      assignedRole: PartnerRole.partnerA,
    );
    spaceMeta['space-1'] = info;
    return info;
  }

  @override
  Future<RemoteSpaceInfo> joinSpace({
    required String inviteCode,
    required String myName,
  }) async {
    if (inviteCode.trim().toUpperCase() != 'KITE4829XZ') {
      throw StateError('Invalid or expired invite code');
    }
    final existing = spaceMeta['space-1'];
    final info = RemoteSpaceInfo(
      spaceId: 'space-1',
      inviteCode: 'KITE4829XZ',
      partnerAName: existing?.partnerAName ?? 'Alex',
      partnerBName: myName,
      assignedRole: PartnerRole.partnerB,
    );
    spaceMeta['space-1'] = info;
    if (!incomingSpaces.isClosed) {
      incomingSpaces.add(info);
    }
    return info;
  }

  @override
  Future<RemoteSpaceInfo?> fetchSpace(
    String spaceId,
    PartnerRole currentRole,
  ) async {
    final stored = spaceMeta[spaceId];
    if (stored == null) {
      return null;
    }
    return RemoteSpaceInfo(
      spaceId: stored.spaceId,
      inviteCode: stored.inviteCode,
      partnerAName: stored.partnerAName,
      partnerBName: stored.partnerBName,
      assignedRole: currentRole,
    );
  }

  @override
  Future<RemoteSpaceInfo> updateSpaceNames({
    required String spaceId,
    required String partnerAName,
    required String partnerBName,
    required PartnerRole currentRole,
  }) async {
    final info = RemoteSpaceInfo(
      spaceId: spaceId,
      inviteCode: 'KITE4829XZ',
      partnerAName: partnerAName,
      partnerBName: partnerBName,
      assignedRole: currentRole,
    );
    spaceMeta[spaceId] = info;
    return info;
  }

  @override
  Future<void> leaveSpace(String spaceId) async {
    leftSpaces.add(spaceId);
  }

  @override
  Future<List<WeeklyCheckIn>> fetchCheckIns(String spaceId) async {
    return List<WeeklyCheckIn>.of(weeksBySpace[spaceId]?.values ?? const []);
  }

  @override
  Future<WeeklyCheckIn> upsertSlices({
    required String spaceId,
    required String weekStartIso,
    PartnerCheckIn? partnerA,
    PartnerCheckIn? partnerB,
    List<FunItem>? funItems,
  }) async {
    if (failNextUpsert) {
      failNextUpsert = false;
      throw StateError('Simulated offline failure');
    }
    final spaceMap = weeksBySpace.putIfAbsent(spaceId, () => {});
    var current = spaceMap[weekStartIso] ?? WeeklyCheckIn.empty(weekStartIso);
    final stamp = _nextServerTimestamp();
    if (partnerA != null) {
      current = current.withPartnerEntry(
        PartnerRole.partnerA,
        partnerA,
        timestamp: stamp,
      );
    }
    if (partnerB != null) {
      current = current.withPartnerEntry(
        PartnerRole.partnerB,
        partnerB,
        timestamp: stamp,
      );
    }
    if (funItems != null) {
      current = current.withFunItems(funItems, timestamp: stamp);
    }
    spaceMap[weekStartIso] = current;
    if (broadcastUpserts && !incomingCheckIns.isClosed) {
      incomingCheckIns.add(current);
    }
    return current;
  }

  @override
  Stream<WeeklyCheckIn> watchCheckIns(
    String spaceId, {
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  }) {
    latestCheckInStatusCallback = onStatusChanged;
    scheduleMicrotask(() {
      onStatusChanged?.call(RealtimeSyncStatus.subscribed);
    });
    return incomingCheckIns.stream;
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
    return incomingSpaces.stream;
  }

  @override
  Future<void> dispose() async {
    if (!incomingCheckIns.isClosed) {
      await incomingCheckIns.close();
    }
    if (!incomingSpaces.isClosed) {
      await incomingSpaces.close();
    }
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('normalizes week boundaries across years and rejects invalid calendar dates', () {
    const sundayIso = '2027-01-03';

    final normalizedMonday = WeekDateUtils.normalizeIsoMonday(sundayIso);
    final formattedRange = WeekDateUtils.formatWeekRange(normalizedMonday);

    expect(normalizedMonday, '2026-12-28');
    expect(formattedRange, 'Dec 28, 2026 – Jan 3, 2027');
    expect(() => WeekDateUtils.parseIsoMonday('2026-02-30'), throwsFormatException);
    expect(() => WeekDateUtils.parseIsoMonday('2026-99-99'), throwsFormatException);
  });

  test('preserves partial 0-10 rating when marked completed and resets cleared focus title', () async {
    final prefs = await SharedPreferences.getInstance();
    final controller = CheckInController(
      preferences: prefs,
      widgetBridge: RecordingWidgetBridge(),
      remoteGateway: NoopRemoteSyncGateway(),
      clock: () => DateTime(2026, 12, 9),
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.saveWeeklyCheckIn(
      WeeklyCheckIn(
        weekStartIso: '2026-12-07',
        partnerA: PartnerCheckIn(
          gratitude: 'Thanks for coffee',
          focus: RatedCommitment(
            id: 'fa',
            title: 'Unplug at 7:30pm',
            rating: 10,
            isCompleted: true,
          ),
          tasks: [RatedCommitment(id: 't1', title: 'Book flights', rating: 7)],
        ),
        partnerB: PartnerCheckIn.empty('fb'),
        funItems: const [],
      ),
    );

    await controller.toggleTaskCompleted(
      weekStartIso: '2026-12-07',
      role: PartnerRole.partnerA,
      taskId: 't1',
    );
    final clearedFocus = controller
        .checkInFor('2026-12-07')
        .partnerA
        .focus
        .withTitle('   ');

    final task = controller.checkInFor('2026-12-07').partnerA.tasks.single;
    expect(task.rating, 7);
    expect(task.isCompleted, isTrue);
    expect(clearedFocus.rating, 0);
    expect(clearedFocus.isCompleted, isFalse);
  });

  test('rejects out-of-range ratings asynchronously with RangeError', () async {
    final prefs = await SharedPreferences.getInstance();
    final controller = CheckInController(
      preferences: prefs,
      widgetBridge: RecordingWidgetBridge(),
      remoteGateway: NoopRemoteSyncGateway(),
      clock: () => DateTime(2026, 12, 9),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    final future = controller.updateFocusRating(
      weekStartIso: '2026-12-07',
      role: PartnerRole.partnerA,
      rating: 11,
    );

    await expectLater(future, throwsRangeError);
  });

  test('isolates widget snapshot to current owner and computes per-partner historical ratings', () async {
    final prefs = await SharedPreferences.getInstance();
    final bridge = RecordingWidgetBridge();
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
          gratitude: 'Alex gratitude',
          focus: RatedCommitment(id: 'fa', title: 'Alex current focus', rating: 8),
          tasks: [RatedCommitment(id: 'ta', title: 'Alex current task', rating: 6)],
        ),
        partnerB: PartnerCheckIn(
          gratitude: 'Sam gratitude',
          focus: RatedCommitment(id: 'fb', title: 'Sam current focus', rating: 9),
          tasks: [RatedCommitment(id: 'tb', title: 'Sam current task', rating: 10)],
        ),
        funItems: const [FunItem(id: 'fun1', title: 'Kayaking')],
      ),
    );
    await controller.saveWeeklyCheckIn(
      WeeklyCheckIn(
        weekStartIso: '2026-12-14',
        partnerA: PartnerCheckIn(
          gratitude: 'Future',
          focus: RatedCommitment(id: 'fa2', title: 'Future focus', rating: 3),
          tasks: const [],
        ),
        partnerB: PartnerCheckIn.empty('fb2'),
        funItems: const [],
      ),
    );

    await controller.updateProfile(
      partnerAName: 'Alex',
      partnerBName: 'Sam',
      currentRole: PartnerRole.partnerB,
    );

    final snapshot = bridge.published.last;
    expect(snapshot.weekStartIso, '2026-12-07');
    expect(snapshot.ownerName, 'Sam');
    expect(snapshot.focusTitle, 'Sam current focus');
    expect(controller.averageRatingForRole(PartnerRole.partnerA), 5.0);
    expect(controller.averageRatingForRole(PartnerRole.partnerB), 9.5);
  });

  test('streams live partner edits automatically via Realtime subscription without manual syncNow', () async {
    final sharedRemote = InMemoryRemoteSyncGateway();
    SharedPreferences.setMockInitialValues({});
    final prefsA = await SharedPreferences.getInstance();
    final controllerA = CheckInController(
      preferences: prefsA,
      widgetBridge: RecordingWidgetBridge(),
      remoteGateway: sharedRemote,
      clock: () => DateTime.utc(2026, 12, 8, 10),
    );
    addTearDown(controllerA.dispose);
    await controllerA.initialize();
    await controllerA.createPairSpace(myName: 'Alex', partnerName: 'Partner');

    SharedPreferences.setMockInitialValues({});
    final prefsB = await SharedPreferences.getInstance();
    final controllerB = CheckInController(
      preferences: prefsB,
      widgetBridge: RecordingWidgetBridge(),
      remoteGateway: sharedRemote,
      clock: () => DateTime.utc(2026, 12, 8, 10),
    );
    addTearDown(controllerB.dispose);
    await controllerB.initialize();
    await controllerB.joinPairSpace(inviteCode: 'KITE4829XZ', myName: 'Sam');
    await controllerB.saveCheckInSlices(
      weekStartIso: '2026-12-07',
      partnerB: PartnerCheckIn(
        gratitude: 'Live gratitude from Sam',
        focus: RatedCommitment(id: 'fb', title: 'Sam live focus', rating: 9),
        tasks: [RatedCommitment(id: 'tb1', title: 'Sam live task', rating: 8)],
      ),
    );
    await Future<void>.delayed(Duration.zero);

    final seenOnA = controllerA.checkInFor('2026-12-07').partnerB;
    expect(controllerA.realtimeStatus, RealtimeSyncStatus.subscribed);
    expect(controllerA.otherPartnerName, 'Sam');
    expect(seenOnA.gratitude, 'Live gratitude from Sam');
    expect(seenOnA.focus.title, 'Sam live focus');
    expect(seenOnA.tasks.single.title, 'Sam live task');
  });

  test('syncNow pushes offline edits under clock lag and reconnects errored subscriptions', () async {
    final sharedRemote = InMemoryRemoteSyncGateway()..broadcastUpserts = false;
    final prefsA = await SharedPreferences.getInstance();
    final controllerA = CheckInController(
      preferences: prefsA,
      widgetBridge: RecordingWidgetBridge(),
      remoteGateway: sharedRemote,
      clock: () => DateTime.utc(2026, 12, 8, 9),
    );
    addTearDown(controllerA.dispose);
    await controllerA.initialize();
    await controllerA.createPairSpace(myName: 'Alex', partnerName: 'Sam');
    await controllerA.saveCheckInSlices(
      weekStartIso: '2026-12-07',
      partnerA: PartnerCheckIn(
        gratitude: 'Initial online',
        focus: RatedCommitment(id: 'fa', title: 'Online v1', rating: 5),
        tasks: const [],
      ),
    );

    sharedRemote.failNextUpsert = true;
    await controllerA.saveCheckInSlices(
      weekStartIso: '2026-12-07',
      partnerA: PartnerCheckIn(
        gratitude: 'Offline newer edit',
        focus: RatedCommitment(id: 'fa', title: 'Offline v2', rating: 8),
        tasks: const [],
      ),
    );
    await sharedRemote.upsertSlices(
      spaceId: 'space-1',
      weekStartIso: '2026-12-07',
      partnerB: PartnerCheckIn(
        gratitude: 'Out of band Sam',
        focus: RatedCommitment(id: 'fb', title: 'Sam out of band', rating: 10),
        tasks: const [],
      ),
    );
    sharedRemote.latestCheckInStatusCallback?.call(RealtimeSyncStatus.error);
    await controllerA.syncNow(forceReconnect: true);
    await Future<void>.delayed(Duration.zero);

    final syncedWeek = controllerA.checkInFor('2026-12-07');
    expect(controllerA.realtimeStatus, RealtimeSyncStatus.subscribed);
    expect(syncedWeek.partnerA.focus.title, 'Offline v2');
    expect(syncedWeek.partnerB.focus.title, 'Sam out of band');
    expect(
      sharedRemote.weeksBySpace['space-1']?['2026-12-07']?.partnerA.focus.title,
      'Offline v2',
    );
  });
}
