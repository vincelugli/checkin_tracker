import 'dart:async';
import 'dart:convert';

import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/models/week_date_utils.dart';
import 'package:checkin_track/services/remote_sync_gateway.dart';
import 'package:checkin_track/services/widget_bridge.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class CheckInController extends ChangeNotifier {
  CheckInController({
    required this._preferences,
    required this._widgetBridge,
    required this._remoteGateway,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String _profileStorageKey = 'checkin_track.profile.v1';
  static const String _weeksStorageKey = 'checkin_track.weeks.v1';
  static const Uuid _uuid = Uuid();

  final SharedPreferences _preferences;
  final WidgetBridge _widgetBridge;
  final RemoteSyncGateway _remoteGateway;
  final DateTime Function() _clock;

  final Map<String, WeeklyCheckIn> _weeksByIso = {};
  SpaceProfile _profile = SpaceProfile.initial;
  StreamSubscription<WeeklyCheckIn>? _checkInSubscription;
  StreamSubscription<RemoteSpaceInfo>? _spaceSubscription;
  Future<void> _pushQueue = Future<void>.value();
  Future<void>? _activeSyncFuture;

  int _bindGeneration = 0;
  int _syncOpCount = 0;
  bool _pendingForceReconnect = false;
  bool _isInitialized = false;
  bool _canPinHomeWidget = false;
  bool _disposed = false;
  RealtimeSyncStatus _checkInChannelStatus = RealtimeSyncStatus.disconnected;
  RealtimeSyncStatus _spaceChannelStatus = RealtimeSyncStatus.disconnected;
  DateTime? _lastSyncedAt;
  String? _syncError;

  bool get isInitialized => _isInitialized;
  bool get isSyncing => _syncOpCount > 0;
  bool get isRemoteConfigured => _remoteGateway.isConfigured;
  bool get canPinHomeWidget => _canPinHomeWidget;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get syncError => _syncError;
  SpaceProfile get profile => _profile;

  RealtimeSyncStatus get realtimeStatus {
    if (_checkInChannelStatus == RealtimeSyncStatus.error ||
        _spaceChannelStatus == RealtimeSyncStatus.error) {
      return RealtimeSyncStatus.error;
    }
    if (_checkInChannelStatus == RealtimeSyncStatus.subscribed &&
        (_spaceChannelStatus == RealtimeSyncStatus.subscribed ||
            _spaceChannelStatus == RealtimeSyncStatus.connecting)) {
      return RealtimeSyncStatus.subscribed;
    }
    if (_checkInChannelStatus == RealtimeSyncStatus.connecting ||
        _spaceChannelStatus == RealtimeSyncStatus.connecting) {
      return RealtimeSyncStatus.connecting;
    }
    return RealtimeSyncStatus.disconnected;
  }

  PartnerRole get otherRole => _profile.currentRole == PartnerRole.partnerA
      ? PartnerRole.partnerB
      : PartnerRole.partnerA;

  String get otherPartnerName => _profile.nameFor(otherRole);

  String get currentWeekIso => WeekDateUtils.toIsoDate(_clock());
  String get previousWeekIso => WeekDateUtils.shiftWeeks(currentWeekIso, -1);

  List<WeeklyCheckIn> get sortedHistory {
    final list = _weeksByIso.values
        .where((week) => week.hasAnyContent)
        .toList(growable: false);
    list.sort((a, b) => b.weekStartIso.compareTo(a.weekStartIso));
    return list;
  }

  bool hasCheckInFor(String weekStartIso) {
    final normalized = WeekDateUtils.normalizeIsoMonday(weekStartIso);
    final week = _weeksByIso[normalized];
    return week != null && week.hasAnyContent;
  }

  WeeklyCheckIn checkInFor(String weekStartIso) {
    final normalized = WeekDateUtils.normalizeIsoMonday(weekStartIso);
    return _weeksByIso[normalized] ?? WeeklyCheckIn.empty(normalized);
  }

  WeeklyCheckIn get activeWidgetCheckIn {
    final current = _weeksByIso[currentWeekIso];
    if (current != null &&
        current.entryFor(_profile.currentRole).hasScoredCommitments) {
      return current;
    }
    final pastOrCurrent = sortedHistory.where(
      (week) => week.weekStartIso.compareTo(currentWeekIso) <= 0,
    );
    for (final candidate in pastOrCurrent) {
      if (candidate.entryFor(_profile.currentRole).hasScoredCommitments) {
        return candidate;
      }
    }
    if (pastOrCurrent.isNotEmpty) {
      return pastOrCurrent.first;
    }
    return WeeklyCheckIn.empty(currentWeekIso);
  }

  WidgetSnapshot get currentWidgetSnapshot => WidgetSnapshot.forCurrentOwner(
    checkIn: activeWidgetCheckIn,
    profile: _profile,
  );

  String get defaultRateWeekIso {
    if (hasCheckInFor(previousWeekIso)) {
      return previousWeekIso;
    }
    if (hasCheckInFor(currentWeekIso)) {
      return currentWeekIso;
    }
    final pastOrCurrent = sortedHistory
        .where((week) => week.weekStartIso.compareTo(currentWeekIso) <= 0)
        .toList(growable: false);
    return pastOrCurrent.isNotEmpty
        ? pastOrCurrent.first.weekStartIso
        : previousWeekIso;
  }

  int get consecutiveWeekStreak {
    var cursor = hasCheckInFor(currentWeekIso)
        ? currentWeekIso
        : previousWeekIso;
    var streak = 0;
    while (hasCheckInFor(cursor)) {
      streak++;
      cursor = WeekDateUtils.shiftWeeks(cursor, -1);
    }
    return streak;
  }

  double get overallAverageRating {
    final eligible = sortedHistory
        .where(
          (week) =>
              week.hasAnyScoredCommitments &&
              (week.weekStartIso.compareTo(currentWeekIso) < 0 ||
                  week.hasAnyRatedProgress),
        )
        .toList(growable: false);
    if (eligible.isEmpty) {
      return 0;
    }
    final total = eligible.fold<double>(
      0,
      (sum, week) => sum + week.combinedAverageRating,
    );
    return total / eligible.length;
  }

  double averageRatingForRole(PartnerRole role) {
    final eligible = sortedHistory
        .where((week) {
          final entry = week.entryFor(role);
          return entry.hasScoredCommitments &&
              (week.weekStartIso.compareTo(currentWeekIso) < 0 ||
                  entry.hasRatedProgress);
        })
        .toList(growable: false);
    if (eligible.isEmpty) {
      return 0;
    }
    final total = eligible.fold<double>(
      0,
      (sum, week) => sum + week.entryFor(role).averageRating,
    );
    return total / eligible.length;
  }

  int get completedFunWeeksCount =>
      sortedHistory.where((week) => week.anyFunCompleted).length;

  Future<void> initialize() async {
    _loadFromPreferences();
    await _widgetBridge.initialize();
    _canPinHomeWidget = await _widgetBridge.canPinWidget();
    await _publishWidgetSnapshot();

    _isInitialized = true;
    _notifySafely();

    if (_remoteGateway.isConfigured && _profile.isPairedRemotely) {
      await _bindRemoteSpace(_profile.spaceId!);
    }
  }

  Future<void> requestPinHomeWidget() async {
    await _publishWidgetSnapshot();
    await _widgetBridge.requestPinWidget();
  }

  Future<void> syncNow({bool forceReconnect = false}) {
    if (forceReconnect) {
      _pendingForceReconnect = true;
    }
    final existing = _activeSyncFuture;
    if (existing != null) {
      return existing;
    }
    final spaceId = _profile.spaceId;
    if (!_remoteGateway.isConfigured || spaceId == null || spaceId.isEmpty) {
      _pendingForceReconnect = false;
      return Future<void>.value();
    }

    final future = _performSyncNow(spaceId: spaceId);
    _activeSyncFuture = future.whenComplete(() {
      _activeSyncFuture = null;
    });
    return _activeSyncFuture!;
  }

  Future<void> _performSyncNow({required String spaceId}) async {
    final startGeneration = _bindGeneration;
    _syncOpCount++;
    _syncError = null;
    _notifySafely();

    try {
      await _pushQueue;
      if (_disposed ||
          startGeneration != _bindGeneration ||
          _profile.spaceId != spaceId) {
        return;
      }

      final spaceInfo = await _remoteGateway.fetchSpace(
        spaceId,
        _profile.currentRole,
      );
      if (_disposed ||
          startGeneration != _bindGeneration ||
          _profile.spaceId != spaceId) {
        return;
      }
      if (spaceInfo != null &&
          (spaceInfo.partnerAName != _profile.partnerAName ||
              spaceInfo.partnerBName != _profile.partnerBName)) {
        _profile = _profile.copyWith(
          partnerAName: spaceInfo.partnerAName,
          partnerBName: spaceInfo.partnerBName,
        );
        await _persistProfile();
      }

      final remoteWeeks = await _remoteGateway.fetchCheckIns(spaceId);
      if (_disposed ||
          startGeneration != _bindGeneration ||
          _profile.spaceId != spaceId) {
        return;
      }

      final remoteByIso = {
        for (final week in remoteWeeks) week.weekStartIso: week,
      };
      var changed = false;

      for (final remote in remoteWeeks) {
        if (_mergeRemoteWeek(remote)) {
          changed = true;
        }
      }

      for (final localWeek in List<WeeklyCheckIn>.of(_weeksByIso.values)) {
        if (!localWeek.hasAnyContent) {
          continue;
        }
        final remote = remoteByIso[localWeek.weekStartIso];
        final pushA =
            localWeek.partnerA.hasContent &&
            (remote == null ||
                localWeek.partnerAUpdatedAt.isAfter(remote.partnerAUpdatedAt));
        final pushB =
            localWeek.partnerB.hasContent &&
            (remote == null ||
                localWeek.partnerBUpdatedAt.isAfter(remote.partnerBUpdatedAt));
        final pushFun =
            localWeek.funItems.isNotEmpty &&
            (remote == null ||
                localWeek.funUpdatedAt.isAfter(remote.funUpdatedAt));

        if (!pushA && !pushB && !pushFun) {
          continue;
        }

        final serverStamped = await _remoteGateway.upsertSlices(
          spaceId: spaceId,
          weekStartIso: localWeek.weekStartIso,
          partnerA: pushA ? localWeek.partnerA : null,
          partnerB: pushB ? localWeek.partnerB : null,
          funItems: pushFun ? localWeek.funItems : null,
        );
        if (_disposed ||
            startGeneration != _bindGeneration ||
            _profile.spaceId != spaceId) {
          return;
        }
        if (_mergeRemoteWeek(serverStamped)) {
          changed = true;
        }
      }

      _lastSyncedAt = _clock().toUtc();
      if (changed) {
        await _persistWeeks();
      }
      await _publishWidgetSnapshot();

      final shouldReconnect =
          _pendingForceReconnect ||
          _checkInSubscription == null ||
          _spaceSubscription == null ||
          realtimeStatus != RealtimeSyncStatus.subscribed;
      _pendingForceReconnect = false;
      if (shouldReconnect) {
        await _subscribeRealtime(spaceId, ++_bindGeneration);
      }
    } catch (error) {
      _pendingForceReconnect = false;
      if (!_disposed && _profile.spaceId == spaceId) {
        _syncError = error.toString();
      }
    } finally {
      _syncOpCount = (_syncOpCount - 1).clamp(0, 1000);
      _notifySafely();
    }
  }

  Future<void> updateProfile({
    required String partnerAName,
    required String partnerBName,
    required PartnerRole currentRole,
  }) async {
    _profile = _profile.copyWith(
      partnerAName: partnerAName,
      partnerBName: partnerBName,
      currentRole: currentRole,
    );
    await _persistProfile();
    await _publishWidgetSnapshot();
    _notifySafely();

    final spaceId = _profile.spaceId;
    if (_remoteGateway.isConfigured && spaceId != null && spaceId.isNotEmpty) {
      try {
        final updatedRemote = await _remoteGateway.updateSpaceNames(
          spaceId: spaceId,
          partnerAName: _profile.partnerAName,
          partnerBName: _profile.partnerBName,
          currentRole: _profile.currentRole,
        );
        if (!_disposed && _profile.spaceId == spaceId) {
          _profile = _profile.copyWith(
            partnerAName: updatedRemote.partnerAName,
            partnerBName: updatedRemote.partnerBName,
          );
          await _persistProfile();
          await _publishWidgetSnapshot();
          _notifySafely();
        }
      } catch (error) {
        if (!_disposed && _profile.spaceId == spaceId) {
          _syncError = error.toString();
          _notifySafely();
        }
      }
    }
  }

  static DateTime _monotonicStamp(DateTime candidateUtc, DateTime previousUtc) {
    if (candidateUtc.isAfter(previousUtc)) {
      return candidateUtc;
    }
    return previousUtc.add(const Duration(milliseconds: 1));
  }

  Future<void> saveCheckInSlices({
    required String weekStartIso,
    PartnerCheckIn? partnerA,
    PartnerCheckIn? partnerB,
    List<FunItem>? funItems,
  }) async {
    if (partnerA == null && partnerB == null && funItems == null) {
      return;
    }
    final normalized = WeekDateUtils.normalizeIsoMonday(weekStartIso);
    final nowUtc = _clock().toUtc();
    var next = checkInFor(normalized);
    if (partnerA != null) {
      next = next.withPartnerEntry(
        PartnerRole.partnerA,
        partnerA,
        timestamp: _monotonicStamp(nowUtc, next.partnerAUpdatedAt),
      );
    }
    if (partnerB != null) {
      next = next.withPartnerEntry(
        PartnerRole.partnerB,
        partnerB,
        timestamp: _monotonicStamp(nowUtc, next.partnerBUpdatedAt),
      );
    }
    if (funItems != null) {
      next = next.withFunItems(
        funItems,
        timestamp: _monotonicStamp(nowUtc, next.funUpdatedAt),
      );
    }

    _weeksByIso[normalized] = next;
    await _persistWeeks();
    await _publishWidgetSnapshot();
    _notifySafely();

    await _enqueueSlicePush(
      weekStartIso: normalized,
      partnerA: partnerA,
      partnerB: partnerB,
      funItems: funItems,
    );
  }

  Future<void> saveWeeklyCheckIn(WeeklyCheckIn updated) async {
    await saveCheckInSlices(
      weekStartIso: updated.weekStartIso,
      partnerA: updated.partnerA,
      partnerB: updated.partnerB,
      funItems: updated.funItems,
    );
  }

  RatedCommitment createCommitment(String title) {
    return RatedCommitment(id: _uuid.v4(), title: title.trim());
  }

  FunItem createFunItem(String title) {
    return FunItem(id: _uuid.v4(), title: title.trim());
  }

  Future<void> updateFocusRating({
    required String weekStartIso,
    required PartnerRole role,
    required int rating,
  }) async {
    final week = checkInFor(weekStartIso);
    final entry = week.entryFor(role);
    final updatedEntry = entry.copyWith(focus: entry.focus.withRating(rating));
    await saveCheckInSlices(
      weekStartIso: week.weekStartIso,
      partnerA: role == PartnerRole.partnerA ? updatedEntry : null,
      partnerB: role == PartnerRole.partnerB ? updatedEntry : null,
    );
  }

  Future<void> toggleFocusCompleted({
    required String weekStartIso,
    required PartnerRole role,
  }) async {
    final week = checkInFor(weekStartIso);
    final entry = week.entryFor(role);
    final updatedEntry = entry.copyWith(
      focus: entry.focus.withCompleted(!entry.focus.isCompleted),
    );
    await saveCheckInSlices(
      weekStartIso: week.weekStartIso,
      partnerA: role == PartnerRole.partnerA ? updatedEntry : null,
      partnerB: role == PartnerRole.partnerB ? updatedEntry : null,
    );
  }

  Future<void> updateTaskRating({
    required String weekStartIso,
    required PartnerRole role,
    required String taskId,
    required int rating,
  }) async {
    final week = checkInFor(weekStartIso);
    final entry = week.entryFor(role);
    final updatedTasks = entry.tasks
        .map((task) => task.id == taskId ? task.withRating(rating) : task)
        .toList(growable: false);
    final updatedEntry = entry.copyWith(tasks: updatedTasks);
    await saveCheckInSlices(
      weekStartIso: week.weekStartIso,
      partnerA: role == PartnerRole.partnerA ? updatedEntry : null,
      partnerB: role == PartnerRole.partnerB ? updatedEntry : null,
    );
  }

  Future<void> toggleTaskCompleted({
    required String weekStartIso,
    required PartnerRole role,
    required String taskId,
  }) async {
    final week = checkInFor(weekStartIso);
    final entry = week.entryFor(role);
    final updatedTasks = entry.tasks
        .map(
          (task) => task.id == taskId
              ? task.withCompleted(!task.isCompleted)
              : task,
        )
        .toList(growable: false);
    final updatedEntry = entry.copyWith(tasks: updatedTasks);
    await saveCheckInSlices(
      weekStartIso: week.weekStartIso,
      partnerA: role == PartnerRole.partnerA ? updatedEntry : null,
      partnerB: role == PartnerRole.partnerB ? updatedEntry : null,
    );
  }

  Future<void> toggleFunItemCompleted({
    required String weekStartIso,
    required String funItemId,
  }) async {
    final week = checkInFor(weekStartIso);
    final updatedFun = week.funItems
        .map(
          (item) => item.id == funItemId
              ? item.copyWith(isCompleted: !item.isCompleted)
              : item,
        )
        .toList(growable: false);
    await saveCheckInSlices(
      weekStartIso: week.weekStartIso,
      funItems: updatedFun,
    );
  }

  Future<void> createPairSpace({
    required String myName,
    required String partnerName,
  }) async {
    _syncOpCount++;
    _syncError = null;
    _notifySafely();

    try {
      final info = await _remoteGateway.createSpace(
        myName: myName,
        partnerPlaceholderName: partnerName,
      );
      _profile = SpaceProfile(
        partnerAName: info.partnerAName,
        partnerBName: info.partnerBName,
        currentRole: info.assignedRole,
        spaceId: info.spaceId,
        inviteCode: info.inviteCode,
      );
      await _persistProfile();
      await _publishWidgetSnapshot();

      for (final localWeek in List<WeeklyCheckIn>.of(_weeksByIso.values)) {
        if (!localWeek.hasAnyContent) {
          continue;
        }
        final serverStamped = await _remoteGateway.upsertSlices(
          spaceId: info.spaceId,
          weekStartIso: localWeek.weekStartIso,
          partnerA: localWeek.partnerA.hasContent ? localWeek.partnerA : null,
          partnerB: localWeek.partnerB.hasContent ? localWeek.partnerB : null,
          funItems: localWeek.funItems.isNotEmpty ? localWeek.funItems : null,
        );
        _mergeRemoteWeek(serverStamped);
      }
      await _persistWeeks();
      await _bindRemoteSpace(info.spaceId);
    } catch (error) {
      if (!_disposed) {
        _syncError = error.toString();
      }
      rethrow;
    } finally {
      _syncOpCount = (_syncOpCount - 1).clamp(0, 1000);
      _notifySafely();
    }
  }

  Future<void> joinPairSpace({
    required String inviteCode,
    required String myName,
  }) async {
    _syncOpCount++;
    _syncError = null;
    _notifySafely();

    try {
      final info = await _remoteGateway.joinSpace(
        inviteCode: inviteCode,
        myName: myName,
      );
      _profile = SpaceProfile(
        partnerAName: info.partnerAName,
        partnerBName: info.partnerBName,
        currentRole: info.assignedRole,
        spaceId: info.spaceId,
        inviteCode: info.inviteCode,
      );
      await _persistProfile();

      for (final localWeek in List<WeeklyCheckIn>.of(_weeksByIso.values)) {
        final myLocalSlice = localWeek.entryFor(info.assignedRole);
        if (!myLocalSlice.hasContent) {
          continue;
        }
        final serverStamped = await _remoteGateway.upsertSlices(
          spaceId: info.spaceId,
          weekStartIso: localWeek.weekStartIso,
          partnerA: info.assignedRole == PartnerRole.partnerA
              ? myLocalSlice
              : null,
          partnerB: info.assignedRole == PartnerRole.partnerB
              ? myLocalSlice
              : null,
        );
        _mergeRemoteWeek(serverStamped);
      }

      await _bindRemoteSpace(info.spaceId);
      await _publishWidgetSnapshot();
    } catch (error) {
      if (!_disposed) {
        _syncError = error.toString();
      }
      rethrow;
    } finally {
      _syncOpCount = (_syncOpCount - 1).clamp(0, 1000);
      _notifySafely();
    }
  }

  Future<void> unlinkRemoteSpace() async {
    _bindGeneration++;
    _pendingForceReconnect = false;
    await _cancelSubscriptions();
    final previousSpaceId = _profile.spaceId;
    _profile = _profile.copyWith(clearRemoteSpace: true);
    _checkInChannelStatus = RealtimeSyncStatus.disconnected;
    _spaceChannelStatus = RealtimeSyncStatus.disconnected;
    _lastSyncedAt = null;
    _syncError = null;
    await _persistProfile();
    _notifySafely();

    if (_remoteGateway.isConfigured &&
        previousSpaceId != null &&
        previousSpaceId.isNotEmpty) {
      try {
        await _remoteGateway.leaveSpace(previousSpaceId);
      } catch (error) {
        debugPrint('leaveSpace failed during unlink: $error');
      }
    }
  }

  Future<void> _bindRemoteSpace(String spaceId) async {
    final generation = ++_bindGeneration;
    await _cancelSubscriptions();

    try {
      final remoteWeeks = await _remoteGateway.fetchCheckIns(spaceId);
      if (_disposed ||
          generation != _bindGeneration ||
          _profile.spaceId != spaceId) {
        return;
      }

      var changed = false;
      for (final remote in remoteWeeks) {
        if (_mergeRemoteWeek(remote)) {
          changed = true;
        }
      }
      _lastSyncedAt = _clock().toUtc();
      if (changed) {
        await _persistWeeks();
        await _publishWidgetSnapshot();
      }
      _notifySafely();

      await _subscribeRealtime(spaceId, generation);
    } catch (error) {
      if (!_disposed &&
          generation == _bindGeneration &&
          _profile.spaceId == spaceId) {
        _syncError = error.toString();
        _checkInChannelStatus = RealtimeSyncStatus.error;
        _notifySafely();
      }
    }
  }

  Future<void> _subscribeRealtime(String spaceId, int generation) async {
    await _cancelSubscriptions();
    if (_disposed ||
        generation != _bindGeneration ||
        _profile.spaceId != spaceId) {
      return;
    }

    _checkInSubscription = _remoteGateway
        .watchCheckIns(
          spaceId,
          onStatusChanged: (status) {
            if (_disposed ||
                generation != _bindGeneration ||
                _profile.spaceId != spaceId) {
              return;
            }
            _checkInChannelStatus = status;
            _notifySafely();
          },
        )
        .listen(
          (incoming) async {
            if (_disposed ||
                generation != _bindGeneration ||
                _profile.spaceId != spaceId) {
              return;
            }
            _lastSyncedAt = _clock().toUtc();
            if (_mergeRemoteWeek(incoming)) {
              await _persistWeeks();
              await _publishWidgetSnapshot();
            }
            _notifySafely();
          },
          onError: (Object error) {
            if (!_disposed &&
                generation == _bindGeneration &&
                _profile.spaceId == spaceId) {
              _syncError = error.toString();
              _checkInChannelStatus = RealtimeSyncStatus.error;
              _notifySafely();
            }
          },
        );

    _spaceSubscription = _remoteGateway
        .watchSpace(
          spaceId,
          _profile.currentRole,
          onStatusChanged: (status) {
            if (_disposed ||
                generation != _bindGeneration ||
                _profile.spaceId != spaceId) {
              return;
            }
            _spaceChannelStatus = status;
            _notifySafely();
          },
        )
        .listen(
          (spaceInfo) async {
            if (_disposed ||
                generation != _bindGeneration ||
                _profile.spaceId != spaceId) {
              return;
            }
            _profile = _profile.copyWith(
              partnerAName: spaceInfo.partnerAName,
              partnerBName: spaceInfo.partnerBName,
            );
            _lastSyncedAt = _clock().toUtc();
            await _persistProfile();
            await _publishWidgetSnapshot();
            _notifySafely();
          },
          onError: (Object error) {
            if (!_disposed &&
                generation == _bindGeneration &&
                _profile.spaceId == spaceId) {
              _syncError = error.toString();
              _spaceChannelStatus = RealtimeSyncStatus.error;
              _notifySafely();
            }
          },
        );
  }

  bool _mergeRemoteWeek(WeeklyCheckIn remote) {
    final existing = _weeksByIso[remote.weekStartIso];
    if (existing == null) {
      _weeksByIso[remote.weekStartIso] = remote;
      return true;
    }
    final merged = existing.mergeSlices(remote);
    final changed =
        merged.partnerAUpdatedAt != existing.partnerAUpdatedAt ||
        merged.partnerBUpdatedAt != existing.partnerBUpdatedAt ||
        merged.funUpdatedAt != existing.funUpdatedAt;
    if (changed) {
      _weeksByIso[remote.weekStartIso] = merged;
    }
    return changed;
  }

  Future<void> _enqueueSlicePush({
    required String weekStartIso,
    PartnerCheckIn? partnerA,
    PartnerCheckIn? partnerB,
    List<FunItem>? funItems,
  }) {
    final spaceId = _profile.spaceId;
    if (!_remoteGateway.isConfigured || spaceId == null || spaceId.isEmpty) {
      return Future<void>.value();
    }

    final scheduled = _pushQueue.then((_) async {
      if (_disposed || _profile.spaceId != spaceId) {
        return;
      }
      try {
        final serverStamped = await _remoteGateway.upsertSlices(
          spaceId: spaceId,
          weekStartIso: weekStartIso,
          partnerA: partnerA,
          partnerB: partnerB,
          funItems: funItems,
        );
        if (!_disposed && _profile.spaceId == spaceId) {
          _lastSyncedAt = _clock().toUtc();
          if (_mergeRemoteWeek(serverStamped)) {
            await _persistWeeks();
          }
          _syncError = null;
          _notifySafely();
        }
      } catch (error) {
        if (!_disposed && _profile.spaceId == spaceId) {
          _syncError = error.toString();
          _notifySafely();
        }
      }
    });
    _pushQueue = scheduled;
    return scheduled;
  }

  void _loadFromPreferences() {
    final rawProfile = _preferences.getString(_profileStorageKey);
    if (rawProfile != null && rawProfile.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawProfile);
        if (decoded is Map<String, dynamic>) {
          _profile = SpaceProfile.fromJson(decoded);
        }
      } on Object catch (error) {
        debugPrint('Resetting corrupt stored profile: $error');
        _profile = SpaceProfile.initial;
      }
    }

    final rawWeeks = _preferences.getString(_weeksStorageKey);
    if (rawWeeks != null && rawWeeks.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawWeeks);
        if (decoded is List<dynamic>) {
          for (final entry in decoded.whereType<Map<String, dynamic>>()) {
            try {
              final week = WeeklyCheckIn.fromJson(entry);
              _weeksByIso[week.weekStartIso] = week;
            } on Object catch (error) {
              debugPrint('Skipping corrupt stored week entry: $error');
            }
          }
        }
      } on Object catch (error) {
        debugPrint('Resetting corrupt stored weeks list: $error');
        _weeksByIso.clear();
      }
    }
  }

  Future<void> _persistProfile() async {
    await _preferences.setString(
      _profileStorageKey,
      jsonEncode(_profile.toJson()),
    );
  }

  Future<void> _persistWeeks() async {
    final allWeeks = _weeksByIso.values
        .where((week) => week.hasAnyContent)
        .map((week) => week.toJson())
        .toList(growable: false);
    await _preferences.setString(_weeksStorageKey, jsonEncode(allWeeks));
  }

  Future<void> _publishWidgetSnapshot() async {
    await _widgetBridge.publishSnapshot(currentWidgetSnapshot);
  }

  Future<void> _cancelSubscriptions() async {
    final checkInSub = _checkInSubscription;
    _checkInSubscription = null;
    final spaceSub = _spaceSubscription;
    _spaceSubscription = null;
    await checkInSub?.cancel();
    await spaceSub?.cancel();
  }

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _bindGeneration++;
    unawaited(
      _cancelSubscriptions().whenComplete(() => _remoteGateway.dispose()),
    );
    super.dispose();
  }
}
