import 'dart:convert';

import 'package:checkin_track/models/week_date_utils.dart';

enum PartnerRole {
  partnerA,
  partnerB;

  String toJson() => name;

  static PartnerRole fromJson(String raw) {
    return PartnerRole.values.firstWhere(
      (role) => role.name == raw,
      orElse: () => PartnerRole.partnerA,
    );
  }
}

class SpaceProfile {
  const SpaceProfile({
    required this.partnerAName,
    required this.partnerBName,
    required this.currentRole,
    this.spaceId,
    this.inviteCode,
  });

  final String partnerAName;
  final String partnerBName;
  final PartnerRole currentRole;
  final String? spaceId;
  final String? inviteCode;

  String get currentOwnerName =>
      currentRole == PartnerRole.partnerA ? partnerAName : partnerBName;

  String nameFor(PartnerRole role) =>
      role == PartnerRole.partnerA ? partnerAName : partnerBName;

  String partnerNameFor(PartnerRole role) =>
      role == PartnerRole.partnerA ? partnerBName : partnerAName;

  bool get isPairedRemotely => spaceId != null && spaceId!.isNotEmpty;

  SpaceProfile copyWith({
    String? partnerAName,
    String? partnerBName,
    PartnerRole? currentRole,
    String? spaceId,
    String? inviteCode,
    bool clearRemoteSpace = false,
  }) {
    final cleanA = (partnerAName ?? this.partnerAName).trim();
    final cleanB = (partnerBName ?? this.partnerBName).trim();
    return SpaceProfile(
      partnerAName: cleanA.isEmpty ? 'Partner A' : cleanA,
      partnerBName: cleanB.isEmpty ? 'Partner B' : cleanB,
      currentRole: currentRole ?? this.currentRole,
      spaceId: clearRemoteSpace ? null : (spaceId ?? this.spaceId),
      inviteCode: clearRemoteSpace ? null : (inviteCode ?? this.inviteCode),
    );
  }

  Map<String, dynamic> toJson() => {
    'partnerAName': partnerAName,
    'partnerBName': partnerBName,
    'currentRole': currentRole.toJson(),
    'spaceId': spaceId,
    'inviteCode': inviteCode,
  };

  factory SpaceProfile.fromJson(Map<String, dynamic> json) {
    final rawA = json['partnerAName'];
    final rawB = json['partnerBName'];
    final rawRole = json['currentRole'];
    final rawSpaceId = json['spaceId'];
    final rawInvite = json['inviteCode'];
    final a = rawA is String ? rawA.trim() : '';
    final b = rawB is String ? rawB.trim() : '';
    return SpaceProfile(
      partnerAName: a.isEmpty ? 'Alex' : a,
      partnerBName: b.isEmpty ? 'Sam' : b,
      currentRole: PartnerRole.fromJson(
        rawRole is String ? rawRole : PartnerRole.partnerA.name,
      ),
      spaceId: rawSpaceId is String ? rawSpaceId : null,
      inviteCode: rawInvite is String ? rawInvite : null,
    );
  }

  static const SpaceProfile initial = SpaceProfile(
    partnerAName: 'Alex',
    partnerBName: 'Sam',
    currentRole: PartnerRole.partnerA,
  );
}

class RatedCommitment {
  RatedCommitment({
    required this.id,
    required this.title,
    this.rating = 0,
    this.isCompleted = false,
  }) {
    RangeError.checkValueInInterval(rating, 0, 10, 'rating');
  }

  final String id;
  final String title;
  final int rating;
  final bool isCompleted;

  bool get hasContent => title.trim().isNotEmpty;

  RatedCommitment withTitle(String newTitle) {
    final trimmed = newTitle.trim();
    if (trimmed.isEmpty) {
      return RatedCommitment(id: id, title: '', rating: 0, isCompleted: false);
    }
    return RatedCommitment(
      id: id,
      title: trimmed,
      rating: rating,
      isCompleted: isCompleted,
    );
  }

  RatedCommitment withRating(int newRating) {
    RangeError.checkValueInInterval(newRating, 0, 10, 'newRating');
    final nextCompleted = switch (newRating) {
      10 => true,
      0 => false,
      _ => isCompleted,
    };
    return RatedCommitment(
      id: id,
      title: title,
      rating: newRating,
      isCompleted: nextCompleted,
    );
  }

  RatedCommitment withCompleted(bool completed) {
    final nextRating = completed
        ? (rating == 0 ? 10 : rating)
        : (rating == 10 ? 0 : rating);
    return RatedCommitment(
      id: id,
      title: title,
      rating: nextRating,
      isCompleted: completed,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'rating': rating,
    'isCompleted': isCompleted,
  };

  factory RatedCommitment.fromJson(Map<String, dynamic> json) {
    final rawRating = json['rating'];
    final intRating = rawRating is num ? rawRating.toInt() : 0;
    final clampedRating = intRating.clamp(0, 10);
    final rawId = json['id'];
    final rawTitle = json['title'];
    final rawCompleted = json['isCompleted'];
    return RatedCommitment(
      id: rawId is String ? rawId : '',
      title: rawTitle is String ? rawTitle : '',
      rating: clampedRating,
      isCompleted: rawCompleted is bool ? rawCompleted : (clampedRating == 10),
    );
  }
}

class FunItem {
  const FunItem({
    required this.id,
    required this.title,
    this.isCompleted = false,
  });

  final String id;
  final String title;
  final bool isCompleted;

  FunItem copyWith({String? title, bool? isCompleted}) {
    return FunItem(
      id: id,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'isCompleted': isCompleted,
  };

  factory FunItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawTitle = json['title'];
    final rawCompleted = json['isCompleted'];
    return FunItem(
      id: rawId is String ? rawId : '',
      title: rawTitle is String ? rawTitle : '',
      isCompleted: rawCompleted is bool ? rawCompleted : false,
    );
  }
}

class PartnerCheckIn {
  const PartnerCheckIn({
    required this.gratitude,
    required this.focus,
    required this.tasks,
  });

  final String gratitude;
  final RatedCommitment focus;
  final List<RatedCommitment> tasks;

  bool get hasContent =>
      gratitude.trim().isNotEmpty ||
      focus.hasContent ||
      tasks.any((task) => task.hasContent);

  bool get hasScoredCommitments =>
      focus.hasContent || tasks.any((task) => task.hasContent);

  bool get hasRatedProgress =>
      (focus.hasContent && (focus.rating > 0 || focus.isCompleted)) ||
      tasks.any((task) => task.hasContent && (task.rating > 0 || task.isCompleted));

  List<RatedCommitment> get visibleTasks =>
      tasks.where((task) => task.hasContent).toList(growable: false);

  int get visibleTaskCount => visibleTasks.length;

  int get completedTaskCount =>
      visibleTasks.where((task) => task.isCompleted).length;

  double get averageRating {
    final scoredItems = <RatedCommitment>[
      if (focus.hasContent) focus,
      ...tasks.where((task) => task.hasContent),
    ];
    if (scoredItems.isEmpty) {
      return 0;
    }
    final total = scoredItems.fold<int>(0, (sum, item) => sum + item.rating);
    return total / scoredItems.length;
  }

  PartnerCheckIn copyWith({
    String? gratitude,
    RatedCommitment? focus,
    List<RatedCommitment>? tasks,
  }) {
    return PartnerCheckIn(
      gratitude: gratitude ?? this.gratitude,
      focus: focus ?? this.focus,
      tasks: tasks != null
          ? List<RatedCommitment>.unmodifiable(tasks)
          : this.tasks,
    );
  }

  Map<String, dynamic> toJson() => {
    'gratitude': gratitude,
    'focus': focus.toJson(),
    'tasks': tasks.map((task) => task.toJson()).toList(),
  };

  factory PartnerCheckIn.fromJson(Map<String, dynamic> json) {
    final rawTasks = json['tasks'];
    final rawGratitude = json['gratitude'];
    final rawFocus = json['focus'];
    return PartnerCheckIn(
      gratitude: rawGratitude is String ? rawGratitude : '',
      focus: rawFocus is Map<String, dynamic>
          ? RatedCommitment.fromJson(rawFocus)
          : RatedCommitment(id: 'focus', title: ''),
      tasks: List<RatedCommitment>.unmodifiable(
        rawTasks is List
            ? rawTasks
                  .whereType<Map<String, dynamic>>()
                  .map(RatedCommitment.fromJson)
            : const <RatedCommitment>[],
      ),
    );
  }

  factory PartnerCheckIn.empty(String focusId) {
    return PartnerCheckIn(
      gratitude: '',
      focus: RatedCommitment(id: focusId, title: ''),
      tasks: const [],
    );
  }
}

class WeeklyCheckIn {
  WeeklyCheckIn({
    required String weekStartIso,
    required this.partnerA,
    required this.partnerB,
    required List<FunItem> funItems,
    DateTime? updatedAt,
    DateTime? partnerAUpdatedAt,
    DateTime? partnerBUpdatedAt,
    DateTime? funUpdatedAt,
  }) : weekStartIso = WeekDateUtils.normalizeIsoMonday(weekStartIso),
       funItems = List<FunItem>.unmodifiable(funItems),
       partnerAUpdatedAt = (partnerAUpdatedAt ?? updatedAt ?? _epochUtc).toUtc(),
       partnerBUpdatedAt = (partnerBUpdatedAt ?? updatedAt ?? _epochUtc).toUtc(),
       funUpdatedAt = (funUpdatedAt ?? updatedAt ?? _epochUtc).toUtc();

  static final DateTime _epochUtc = DateTime.fromMillisecondsSinceEpoch(
    0,
    isUtc: true,
  );

  final String weekStartIso;
  final PartnerCheckIn partnerA;
  final PartnerCheckIn partnerB;
  final List<FunItem> funItems;
  final DateTime partnerAUpdatedAt;
  final DateTime partnerBUpdatedAt;
  final DateTime funUpdatedAt;

  DateTime get updatedAt {
    var latest = partnerAUpdatedAt;
    if (partnerBUpdatedAt.isAfter(latest)) {
      latest = partnerBUpdatedAt;
    }
    if (funUpdatedAt.isAfter(latest)) {
      latest = funUpdatedAt;
    }
    return latest;
  }

  bool get hasAnyContent =>
      partnerA.hasContent ||
      partnerB.hasContent ||
      funItems.any((item) => item.title.trim().isNotEmpty);

  bool get hasAnyScoredCommitments =>
      partnerA.hasScoredCommitments || partnerB.hasScoredCommitments;

  bool get hasAnyRatedProgress =>
      partnerA.hasRatedProgress || partnerB.hasRatedProgress || anyFunCompleted;

  String get weekRangeLabel => WeekDateUtils.formatWeekRange(weekStartIso);

  PartnerCheckIn entryFor(PartnerRole role) =>
      role == PartnerRole.partnerA ? partnerA : partnerB;

  DateTime updatedAtFor(PartnerRole role) =>
      role == PartnerRole.partnerA ? partnerAUpdatedAt : partnerBUpdatedAt;

  double get combinedAverageRating {
    final scored = <RatedCommitment>[
      if (partnerA.focus.hasContent) partnerA.focus,
      ...partnerA.tasks.where((t) => t.hasContent),
      if (partnerB.focus.hasContent) partnerB.focus,
      ...partnerB.tasks.where((t) => t.hasContent),
    ];
    if (scored.isEmpty) {
      return 0;
    }
    final sum = scored.fold<int>(0, (acc, item) => acc + item.rating);
    return sum / scored.length;
  }

  bool get anyFunCompleted => funItems.any((item) => item.isCompleted);

  WeeklyCheckIn withPartnerEntry(
    PartnerRole role,
    PartnerCheckIn entry, {
    required DateTime timestamp,
  }) {
    final utc = timestamp.toUtc();
    return WeeklyCheckIn(
      weekStartIso: weekStartIso,
      partnerA: role == PartnerRole.partnerA ? entry : partnerA,
      partnerB: role == PartnerRole.partnerB ? entry : partnerB,
      funItems: funItems,
      partnerAUpdatedAt: role == PartnerRole.partnerA ? utc : partnerAUpdatedAt,
      partnerBUpdatedAt: role == PartnerRole.partnerB ? utc : partnerBUpdatedAt,
      funUpdatedAt: funUpdatedAt,
    );
  }

  WeeklyCheckIn withFunItems(
    List<FunItem> nextFunItems, {
    required DateTime timestamp,
  }) {
    return WeeklyCheckIn(
      weekStartIso: weekStartIso,
      partnerA: partnerA,
      partnerB: partnerB,
      funItems: nextFunItems,
      partnerAUpdatedAt: partnerAUpdatedAt,
      partnerBUpdatedAt: partnerBUpdatedAt,
      funUpdatedAt: timestamp.toUtc(),
    );
  }

  WeeklyCheckIn mergeSlices(WeeklyCheckIn incoming) {
    if (incoming.weekStartIso != weekStartIso) {
      throw ArgumentError('Cannot merge different weeks');
    }
    final takeA = !incoming.partnerAUpdatedAt.isBefore(partnerAUpdatedAt);
    final takeB = !incoming.partnerBUpdatedAt.isBefore(partnerBUpdatedAt);
    final takeFun = !incoming.funUpdatedAt.isBefore(funUpdatedAt);

    return WeeklyCheckIn(
      weekStartIso: weekStartIso,
      partnerA: takeA ? incoming.partnerA : partnerA,
      partnerB: takeB ? incoming.partnerB : partnerB,
      funItems: takeFun ? incoming.funItems : funItems,
      partnerAUpdatedAt: takeA
          ? incoming.partnerAUpdatedAt
          : partnerAUpdatedAt,
      partnerBUpdatedAt: takeB
          ? incoming.partnerBUpdatedAt
          : partnerBUpdatedAt,
      funUpdatedAt: takeFun ? incoming.funUpdatedAt : funUpdatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'weekStartIso': weekStartIso,
    'partnerA': partnerA.toJson(),
    'partnerB': partnerB.toJson(),
    'funItems': funItems.map((item) => item.toJson()).toList(),
    'partnerAUpdatedAt': partnerAUpdatedAt.toUtc().toIso8601String(),
    'partnerBUpdatedAt': partnerBUpdatedAt.toUtc().toIso8601String(),
    'funUpdatedAt': funUpdatedAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static DateTime _parseTimestamp(Object? raw, DateTime fallback) {
    if (raw is String && raw.isNotEmpty) {
      return DateTime.parse(raw).toUtc();
    }
    return fallback;
  }

  factory WeeklyCheckIn.fromJson(Map<String, dynamic> json) {
    final rawWeek = json['weekStartIso'];
    if (rawWeek is! String || rawWeek.isEmpty) {
      throw const FormatException('Missing weekStartIso');
    }
    final fallbackUpdated = _parseTimestamp(json['updatedAt'], _epochUtc);
    final rawFun = json['funItems'];
    final rawA = json['partnerA'];
    final rawB = json['partnerB'];

    return WeeklyCheckIn(
      weekStartIso: WeekDateUtils.normalizeIsoMonday(rawWeek),
      partnerA: PartnerCheckIn.fromJson(
        rawA is Map<String, dynamic> ? rawA : const {},
      ),
      partnerB: PartnerCheckIn.fromJson(
        rawB is Map<String, dynamic> ? rawB : const {},
      ),
      funItems: rawFun is List
          ? rawFun.whereType<Map<String, dynamic>>().map(FunItem.fromJson).toList()
          : const <FunItem>[],
      partnerAUpdatedAt: _parseTimestamp(
        json['partnerAUpdatedAt'],
        fallbackUpdated,
      ),
      partnerBUpdatedAt: _parseTimestamp(
        json['partnerBUpdatedAt'],
        fallbackUpdated,
      ),
      funUpdatedAt: _parseTimestamp(json['funUpdatedAt'], fallbackUpdated),
    );
  }

  factory WeeklyCheckIn.fromRemoteRow(Map<String, dynamic> row) {
    final rawWeek = row['week_start'];
    if (rawWeek is! String || rawWeek.isEmpty) {
      throw const FormatException('Missing week_start');
    }
    final rawA = row['partner_a'];
    final rawB = row['partner_b'];
    final rawFun = row['fun_items'];

    return WeeklyCheckIn(
      weekStartIso: WeekDateUtils.normalizeIsoMonday(rawWeek),
      partnerA: PartnerCheckIn.fromJson(
        rawA is Map<String, dynamic> ? rawA : const {},
      ),
      partnerB: PartnerCheckIn.fromJson(
        rawB is Map<String, dynamic> ? rawB : const {},
      ),
      funItems: rawFun is List
          ? rawFun.whereType<Map<String, dynamic>>().map(FunItem.fromJson).toList()
          : const <FunItem>[],
      partnerAUpdatedAt: _parseTimestamp(row['partner_a_updated_at'], _epochUtc),
      partnerBUpdatedAt: _parseTimestamp(row['partner_b_updated_at'], _epochUtc),
      funUpdatedAt: _parseTimestamp(row['fun_updated_at'], _epochUtc),
    );
  }

  factory WeeklyCheckIn.empty(String weekStartIso) {
    return WeeklyCheckIn(
      weekStartIso: weekStartIso,
      partnerA: PartnerCheckIn.empty('focus-a'),
      partnerB: PartnerCheckIn.empty('focus-b'),
      funItems: const [],
      updatedAt: _epochUtc,
    );
  }
}

class WidgetTaskItem {
  const WidgetTaskItem({
    required this.title,
    required this.rating,
    required this.isCompleted,
  });

  final String title;
  final int rating;
  final bool isCompleted;

  Map<String, dynamic> toJson() => {
    'title': title,
    'rating': rating,
    'isCompleted': isCompleted,
  };

  factory WidgetTaskItem.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    final rawRating = json['rating'];
    final rawCompleted = json['isCompleted'];
    return WidgetTaskItem(
      title: rawTitle is String ? rawTitle : '',
      rating: (rawRating is num ? rawRating.toInt() : 0).clamp(0, 10),
      isCompleted: rawCompleted is bool ? rawCompleted : false,
    );
  }
}

class WidgetSnapshot {
  const WidgetSnapshot({
    required this.weekStartIso,
    required this.weekLabel,
    required this.ownerName,
    required this.averageRating,
    required this.focusTitle,
    required this.focusRating,
    required this.focusCompleted,
    required this.completedTaskCount,
    required this.totalTaskCount,
    required this.tasks,
  });

  final String weekStartIso;
  final String weekLabel;
  final String ownerName;
  final double averageRating;
  final String focusTitle;
  final int focusRating;
  final bool focusCompleted;
  final int completedTaskCount;
  final int totalTaskCount;
  final List<WidgetTaskItem> tasks;

  factory WidgetSnapshot.forCurrentOwner({
    required WeeklyCheckIn checkIn,
    required SpaceProfile profile,
  }) {
    final mine = checkIn.entryFor(profile.currentRole);
    final visibleTasks = mine.tasks
        .where((task) => task.hasContent)
        .map(
          (task) => WidgetTaskItem(
            title: task.title,
            rating: task.rating,
            isCompleted: task.isCompleted,
          ),
        )
        .toList(growable: false);

    return WidgetSnapshot(
      weekStartIso: checkIn.weekStartIso,
      weekLabel: checkIn.weekRangeLabel,
      ownerName: profile.currentOwnerName,
      averageRating: double.parse(mine.averageRating.toStringAsFixed(1)),
      focusTitle: mine.focus.title,
      focusRating: mine.focus.rating,
      focusCompleted: mine.focus.isCompleted,
      completedTaskCount: visibleTasks.where((task) => task.isCompleted).length,
      totalTaskCount: visibleTasks.length,
      tasks: visibleTasks,
    );
  }

  Map<String, dynamic> toJson() => {
    'weekStartIso': weekStartIso,
    'weekLabel': weekLabel,
    'ownerName': ownerName,
    'averageRating': averageRating,
    'focusTitle': focusTitle,
    'focusRating': focusRating,
    'focusCompleted': focusCompleted,
    'completedTaskCount': completedTaskCount,
    'totalTaskCount': totalTaskCount,
    'tasks': tasks.map((task) => task.toJson()).toList(),
  };

  String toJsonString() => jsonEncode(toJson());

  factory WidgetSnapshot.fromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('WidgetSnapshot expected JSON object');
    }
    final rawTasks = decoded['tasks'];
    return WidgetSnapshot(
      weekStartIso: decoded['weekStartIso'] is String
          ? decoded['weekStartIso'] as String
          : '',
      weekLabel: decoded['weekLabel'] is String
          ? decoded['weekLabel'] as String
          : '',
      ownerName: decoded['ownerName'] is String
          ? decoded['ownerName'] as String
          : '',
      averageRating: decoded['averageRating'] is num
          ? (decoded['averageRating'] as num).toDouble()
          : 0.0,
      focusTitle: decoded['focusTitle'] is String
          ? decoded['focusTitle'] as String
          : '',
      focusRating: (decoded['focusRating'] is num
              ? (decoded['focusRating'] as num).toInt()
              : 0)
          .clamp(0, 10),
      focusCompleted: decoded['focusCompleted'] is bool
          ? decoded['focusCompleted'] as bool
          : false,
      completedTaskCount: decoded['completedTaskCount'] is num
          ? (decoded['completedTaskCount'] as num).toInt()
          : 0,
      totalTaskCount: decoded['totalTaskCount'] is num
          ? (decoded['totalTaskCount'] as num).toInt()
          : 0,
      tasks: rawTasks is List
          ? rawTasks
                .whereType<Map<String, dynamic>>()
                .map(WidgetTaskItem.fromJson)
                .toList(growable: false)
          : const <WidgetTaskItem>[],
    );
  }
}
