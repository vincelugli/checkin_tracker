import 'dart:async';

import 'package:checkin_track/models/checkin_models.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum RealtimeSyncStatus {
  disconnected,
  connecting,
  subscribed,
  error,
}

class RemoteSpaceInfo {
  const RemoteSpaceInfo({
    required this.spaceId,
    required this.inviteCode,
    required this.partnerAName,
    required this.partnerBName,
    required this.assignedRole,
  });

  final String spaceId;
  final String inviteCode;
  final String partnerAName;
  final String partnerBName;
  final PartnerRole assignedRole;
}

abstract class RemoteSyncGateway {
  bool get isConfigured;

  Future<RemoteSpaceInfo> createSpace({
    required String myName,
    required String partnerPlaceholderName,
  });

  Future<RemoteSpaceInfo> joinSpace({
    required String inviteCode,
    required String myName,
  });

  Future<RemoteSpaceInfo?> fetchSpace(
    String spaceId,
    PartnerRole currentRole,
  );

  Future<RemoteSpaceInfo> updateSpaceNames({
    required String spaceId,
    required String partnerAName,
    required String partnerBName,
    required PartnerRole currentRole,
  });

  Future<void> leaveSpace(String spaceId);

  Future<List<WeeklyCheckIn>> fetchCheckIns(String spaceId);

  Future<WeeklyCheckIn> upsertSlices({
    required String spaceId,
    required String weekStartIso,
    PartnerCheckIn? partnerA,
    PartnerCheckIn? partnerB,
    List<FunItem>? funItems,
  });

  Stream<WeeklyCheckIn> watchCheckIns(
    String spaceId, {
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  });

  Stream<RemoteSpaceInfo> watchSpace(
    String spaceId,
    PartnerRole currentRole, {
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  });

  Future<void> dispose();
}

class NoopRemoteSyncGateway implements RemoteSyncGateway {
  @override
  bool get isConfigured => false;

  @override
  Future<RemoteSpaceInfo> createSpace({
    required String myName,
    required String partnerPlaceholderName,
  }) {
    throw StateError('Supabase credentials are not configured.');
  }

  @override
  Future<RemoteSpaceInfo> joinSpace({
    required String inviteCode,
    required String myName,
  }) {
    throw StateError('Supabase credentials are not configured.');
  }

  @override
  Future<RemoteSpaceInfo?> fetchSpace(
    String spaceId,
    PartnerRole currentRole,
  ) async => null;

  @override
  Future<RemoteSpaceInfo> updateSpaceNames({
    required String spaceId,
    required String partnerAName,
    required String partnerBName,
    required PartnerRole currentRole,
  }) {
    throw StateError('Supabase credentials are not configured.');
  }

  @override
  Future<void> leaveSpace(String spaceId) async {}

  @override
  Future<List<WeeklyCheckIn>> fetchCheckIns(String spaceId) async => const [];

  @override
  Future<WeeklyCheckIn> upsertSlices({
    required String spaceId,
    required String weekStartIso,
    PartnerCheckIn? partnerA,
    PartnerCheckIn? partnerB,
    List<FunItem>? funItems,
  }) {
    throw StateError('Supabase credentials are not configured.');
  }

  @override
  Stream<WeeklyCheckIn> watchCheckIns(
    String spaceId, {
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  }) => const Stream.empty();

  @override
  Stream<RemoteSpaceInfo> watchSpace(
    String spaceId,
    PartnerRole currentRole, {
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  }) => const Stream.empty();

  @override
  Future<void> dispose() async {}
}

class SupabaseSyncGateway implements RemoteSyncGateway {
  SupabaseSyncGateway(this._client) {
    _authSubscription = _client.auth.onAuthStateChange.listen((authState) {
      final token = authState.session?.accessToken;
      if (token != null && token.isNotEmpty) {
        unawaited(_client.realtime.setAuth(token));
      }
    });
  }

  final SupabaseClient _client;
  final Set<RealtimeChannel> _channels = {};
  final List<StreamController<dynamic>> _controllers = [];
  StreamSubscription<AuthState>? _authSubscription;
  Future<User>? _inFlightAuth;
  int _nextChannelId = 0;

  @override
  bool get isConfigured => true;

  Future<User> _ensureSignedIn() {
    final active = _inFlightAuth;
    if (active != null) {
      return active;
    }
    final future = _performSignIn();
    _inFlightAuth = future.whenComplete(() {
      _inFlightAuth = null;
    });
    return _inFlightAuth!;
  }

  Future<User> _performSignIn() async {
    final existingUser = _client.auth.currentUser;
    if (existingUser != null) {
      var session = _client.auth.currentSession;
      if (session == null || session.isExpired) {
        final refreshed = await _client.auth.refreshSession();
        session = refreshed.session;
      }
      final token = session?.accessToken;
      if (token != null && token.isNotEmpty) {
        await _client.realtime.setAuth(token);
      }
      return _client.auth.currentUser ?? existingUser;
    }

    final response = await _client.auth.signInAnonymously();
    final user = response.user;
    if (user == null) {
      throw StateError(
        'Anonymous sign-in did not return an authenticated user.',
      );
    }
    final token = response.session?.accessToken;
    if (token != null && token.isNotEmpty) {
      await _client.realtime.setAuth(token);
    }
    return user;
  }

  @override
  Future<RemoteSpaceInfo> createSpace({
    required String myName,
    required String partnerPlaceholderName,
  }) async {
    await _ensureSignedIn();
    final cleanMyName = myName.trim();
    final cleanPartner = partnerPlaceholderName.trim().isEmpty
        ? 'Partner'
        : partnerPlaceholderName.trim();
    if (cleanMyName.isEmpty) {
      throw ArgumentError.value(myName, 'myName', 'Display name required');
    }

    final row = await _client.rpc<Map<String, dynamic>>(
      'create_space',
      params: {
        'p_my_name': cleanMyName,
        'p_partner_placeholder': cleanPartner,
      },
    );

    return RemoteSpaceInfo(
      spaceId: row['id'] as String,
      inviteCode: row['invite_code'] as String,
      partnerAName: row['partner_a_name'] as String,
      partnerBName: (row['partner_b_name'] as String?) ?? cleanPartner,
      assignedRole: PartnerRole.partnerA,
    );
  }

  @override
  Future<RemoteSpaceInfo> joinSpace({
    required String inviteCode,
    required String myName,
  }) async {
    final user = await _ensureSignedIn();
    final cleanCode = inviteCode.trim().toUpperCase();
    final cleanName = myName.trim();
    if (cleanCode.isEmpty) {
      throw ArgumentError.value(inviteCode, 'inviteCode', 'Invite code required');
    }
    if (cleanName.isEmpty) {
      throw ArgumentError.value(myName, 'myName', 'Display name required');
    }

    final row = await _client.rpc<Map<String, dynamic>>(
      'join_space_by_code',
      params: {
        'p_invite_code': cleanCode,
        'p_display_name': cleanName,
      },
    );

    final isPartnerA = row['partner_a_id'] == user.id;
    return RemoteSpaceInfo(
      spaceId: row['id'] as String,
      inviteCode: row['invite_code'] as String,
      partnerAName: row['partner_a_name'] as String,
      partnerBName: (row['partner_b_name'] as String?) ?? 'Partner',
      assignedRole: isPartnerA ? PartnerRole.partnerA : PartnerRole.partnerB,
    );
  }

  @override
  Future<RemoteSpaceInfo?> fetchSpace(
    String spaceId,
    PartnerRole currentRole,
  ) async {
    final user = await _ensureSignedIn();
    final row = await _client
        .from('spaces')
        .select('id, invite_code, partner_a_id, partner_a_name, partner_b_name')
        .eq('id', spaceId)
        .maybeSingle();
    if (row == null) {
      return null;
    }
    final resolvedRole = row['partner_a_id'] == user.id
        ? PartnerRole.partnerA
        : PartnerRole.partnerB;
    return RemoteSpaceInfo(
      spaceId: (row['id'] as String?) ?? spaceId,
      inviteCode: (row['invite_code'] as String?) ?? '',
      partnerAName: (row['partner_a_name'] as String?) ?? 'Partner A',
      partnerBName: (row['partner_b_name'] as String?) ?? 'Partner B',
      assignedRole: resolvedRole,
    );
  }

  @override
  Future<RemoteSpaceInfo> updateSpaceNames({
    required String spaceId,
    required String partnerAName,
    required String partnerBName,
    required PartnerRole currentRole,
  }) async {
    await _ensureSignedIn();
    final row = await _client.rpc<Map<String, dynamic>>(
      'update_space_names',
      params: {
        'p_space_id': spaceId,
        'p_partner_a_name': partnerAName.trim(),
        'p_partner_b_name': partnerBName.trim(),
      },
    );
    return RemoteSpaceInfo(
      spaceId: row['id'] as String,
      inviteCode: row['invite_code'] as String,
      partnerAName: row['partner_a_name'] as String,
      partnerBName: (row['partner_b_name'] as String?) ?? partnerBName,
      assignedRole: currentRole,
    );
  }

  @override
  Future<void> leaveSpace(String spaceId) async {
    await _ensureSignedIn();
    await _client.rpc<void>(
      'leave_space',
      params: {'p_space_id': spaceId},
    );
  }

  @override
  Future<List<WeeklyCheckIn>> fetchCheckIns(String spaceId) async {
    await _ensureSignedIn();
    final rows = await _client
        .from('weekly_checkins')
        .select(
          'week_start, partner_a, partner_a_updated_at, partner_b, partner_b_updated_at, fun_items, fun_updated_at',
        )
        .eq('space_id', spaceId)
        .order('week_start', ascending: false);

    final parsed = <WeeklyCheckIn>[];
    for (final row in rows) {
      try {
        parsed.add(WeeklyCheckIn.fromRemoteRow(row));
      } on Object catch (error) {
        debugPrint('Skipping malformed remote weekly_checkins row: $error');
      }
    }
    return parsed;
  }

  @override
  Future<WeeklyCheckIn> upsertSlices({
    required String spaceId,
    required String weekStartIso,
    PartnerCheckIn? partnerA,
    PartnerCheckIn? partnerB,
    List<FunItem>? funItems,
  }) async {
    await _ensureSignedIn();
    final row = await _client.rpc<Map<String, dynamic>>(
      'upsert_checkin_slices',
      params: {
        'p_space_id': spaceId,
        'p_week_start': weekStartIso,
        'p_partner_a': partnerA?.toJson(),
        'p_partner_b': partnerB?.toJson(),
        'p_fun_items': funItems?.map((item) => item.toJson()).toList(),
      },
    );
    return WeeklyCheckIn.fromRemoteRow(row);
  }

  Future<void> _releaseChannel(RealtimeChannel channel) async {
    if (_channels.remove(channel)) {
      await _client.removeChannel(channel);
    }
  }

  void _reportSubscribeStatus(
    RealtimeSubscribeStatus status,
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  ) {
    if (onStatusChanged == null) {
      return;
    }
    switch (status) {
      case RealtimeSubscribeStatus.subscribed:
        onStatusChanged(RealtimeSyncStatus.subscribed);
      case RealtimeSubscribeStatus.closed:
        onStatusChanged(RealtimeSyncStatus.disconnected);
      case RealtimeSubscribeStatus.channelError:
      case RealtimeSubscribeStatus.timedOut:
        onStatusChanged(RealtimeSyncStatus.error);
    }
  }

  @override
  Stream<WeeklyCheckIn> watchCheckIns(
    String spaceId, {
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  }) {
    final streamController = StreamController<WeeklyCheckIn>();
    _controllers.add(streamController);
    var isCancelled = false;
    onStatusChanged?.call(RealtimeSyncStatus.connecting);

    final channelId = ++_nextChannelId;
    final channel = _client.channel('checkins:$spaceId:$channelId');
    _channels.add(channel);

    unawaited(
      _ensureSignedIn().then((_) async {
        if (isCancelled || streamController.isClosed) {
          await _releaseChannel(channel);
          return;
        }
        channel
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'weekly_checkins',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'space_id',
                value: spaceId,
              ),
              callback: (payload) {
                if (isCancelled || streamController.isClosed) {
                  return;
                }
                final record = payload.newRecord;
                if (record.isEmpty) {
                  return;
                }
                try {
                  streamController.add(WeeklyCheckIn.fromRemoteRow(record));
                } on Object catch (error) {
                  debugPrint(
                    'Ignoring malformed Realtime check-in event: $error',
                  );
                }
              },
            )
            .subscribe((status, [error]) {
              if (!isCancelled && !streamController.isClosed) {
                _reportSubscribeStatus(status, onStatusChanged);
              }
            });
      }).catchError((Object error) {
        if (!isCancelled && !streamController.isClosed) {
          onStatusChanged?.call(RealtimeSyncStatus.error);
          streamController.addError(error);
        }
      }),
    );

    streamController.onCancel = () async {
      isCancelled = true;
      _controllers.remove(streamController);
      await _releaseChannel(channel);
      if (!streamController.isClosed) {
        await streamController.close();
      }
    };
    return streamController.stream;
  }

  @override
  Stream<RemoteSpaceInfo> watchSpace(
    String spaceId,
    PartnerRole currentRole, {
    ValueChanged<RealtimeSyncStatus>? onStatusChanged,
  }) {
    final streamController = StreamController<RemoteSpaceInfo>();
    _controllers.add(streamController);
    var isCancelled = false;
    onStatusChanged?.call(RealtimeSyncStatus.connecting);

    final channelId = ++_nextChannelId;
    final channel = _client.channel('space:$spaceId:$channelId');
    _channels.add(channel);

    unawaited(
      _ensureSignedIn().then((user) async {
        if (isCancelled || streamController.isClosed) {
          await _releaseChannel(channel);
          return;
        }
        channel
            .onPostgresChanges(
              event: PostgresChangeEvent.update,
              schema: 'public',
              table: 'spaces',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'id',
                value: spaceId,
              ),
              callback: (payload) {
                if (isCancelled || streamController.isClosed) {
                  return;
                }
                final row = payload.newRecord;
                if (row.isNotEmpty) {
                  final resolvedRole = row['partner_a_id'] == user.id
                      ? PartnerRole.partnerA
                      : (row['partner_b_id'] == user.id
                            ? PartnerRole.partnerB
                            : currentRole);
                  streamController.add(
                    RemoteSpaceInfo(
                      spaceId: (row['id'] is String)
                          ? row['id'] as String
                          : spaceId,
                      inviteCode: (row['invite_code'] is String)
                          ? row['invite_code'] as String
                          : '',
                      partnerAName: (row['partner_a_name'] is String)
                          ? row['partner_a_name'] as String
                          : 'Partner A',
                      partnerBName: (row['partner_b_name'] is String)
                          ? row['partner_b_name'] as String
                          : 'Partner B',
                      assignedRole: resolvedRole,
                    ),
                  );
                }
              },
            )
            .subscribe((status, [error]) {
              if (!isCancelled && !streamController.isClosed) {
                _reportSubscribeStatus(status, onStatusChanged);
              }
            });
      }).catchError((Object error) {
        if (!isCancelled && !streamController.isClosed) {
          onStatusChanged?.call(RealtimeSyncStatus.error);
          streamController.addError(error);
        }
      }),
    );

    streamController.onCancel = () async {
      isCancelled = true;
      _controllers.remove(streamController);
      await _releaseChannel(channel);
      if (!streamController.isClosed) {
        await streamController.close();
      }
    };
    return streamController.stream;
  }

  @override
  Future<void> dispose() async {
    await _authSubscription?.cancel();
    _authSubscription = null;

    final openControllers = List<StreamController<dynamic>>.of(_controllers);
    _controllers.clear();
    for (final controller in openControllers) {
      if (!controller.isClosed) {
        await controller.close();
      }
    }
    final activeChannels = List<RealtimeChannel>.of(_channels);
    _channels.clear();
    for (final channel in activeChannels) {
      await _client.removeChannel(channel);
    }
  }
}
