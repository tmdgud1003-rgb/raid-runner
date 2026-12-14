class RunRecordItem {
  final int runId;
  final String date;
  final double distanceKm;
  final String avgPace;
  final int durationSeconds;
  final String mode;
  final String? bossName;
  final int? earnedRp;
  final bool? raidCleared;
  final bool isDisqualified;
  final String? raidStatus;

  const RunRecordItem({
    required this.runId,
    required this.date,
    required this.distanceKm,
    required this.avgPace,
    required this.durationSeconds,
    required this.mode,
    this.bossName,
    this.earnedRp,
    this.raidCleared,
    this.isDisqualified = false,
    this.raidStatus,
  });

  bool get isRaid => mode.toUpperCase() == 'RAID';

  factory RunRecordItem.fromJson(Map<String, dynamic> json) {
    final mode = (json['mode'] ?? json['run_mode'])?.toString().toUpperCase();
    final isRaid = mode == 'RAID' || json.containsKey('contributed_km');
    final rawDistance =
        json['distanceKm'] ?? json['distance_km'] ?? json['contributed_km'];
    final rawDate = json['date'] ?? json['created_at'] ?? json['joined_at'];
    final rawStatus = (json['raidStatus'] ?? json['status'])?.toString().toUpperCase();
    final disqualified = json['isDisqualified'] == true || json['is_disqualified'] == true;
    final bool? cleared = isRaid
        ? (json['raidCleared'] is bool
            ? json['raidCleared'] as bool
            : (rawStatus == 'CLEARED' && !disqualified))
        : null;

    return RunRecordItem(
      runId: _toInt(json['runId'] ?? json['id']),
      date: _formatDate(rawDate),
      distanceKm: _toDouble(rawDistance),
      avgPace: _formatPace(json['avgPace'] ?? json['avg_pace']),
      durationSeconds: _toInt(json['durationSeconds'] ?? json['duration_sec']),
      mode: isRaid
          ? 'RAID'
          : mode == 'TIER' || mode == 'TIER_TEST'
          ? 'TIER'
          : 'FREE',
      bossName: (json['bossName'] ?? json['boss_name'])?.toString(),
      earnedRp: _toNullableInt(json['earnedRp'] ?? json['earned_rp']),
      raidCleared: cleared,
      isDisqualified: disqualified,
      raidStatus: rawStatus,
    );
  }

  static int? paceSeconds(String value) {
    final text = value.trim();
    final match = RegExp(r"^(\d+)\s*[:']\s*(\d{1,2})").firstMatch(text);
    if (match != null) {
      return int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
    }

    final numeric = double.tryParse(text);
    if (numeric == null || numeric <= 0) return null;
    return numeric <= 30 ? (numeric * 60).round() : numeric.round();
  }

  static String _formatPace(dynamic value) {
    if (value == null) return "--'--\"";
    final text = value.toString().trim();
    if (text.isEmpty || text == '0' || text == '0.0') return "--'--\"";

    final seconds = paceSeconds(text);
    if (seconds == null) return text;
    return "${seconds ~/ 60}'${(seconds % 60).toString().padLeft(2, '0')}\"";
  }

  static String _formatDate(dynamic value) {
    final text = value?.toString() ?? '';
    final parsed = DateTime.tryParse(text);
    return parsed == null
        ? text
        : parsed.toLocal().toIso8601String().split('T').first;
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static int? _toNullableInt(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}

class MyPageSummary {
  final String nickname;
  final String? profileImageUrl;
  final double soloDistanceKm;
  final double raidDistanceKm;
  final int attendanceStreak;
  final bool isCheckedInToday;
  final int totalRaidCount;
  final int raidParticipationCount;
  final int? bestRaidRank;
  final int mvpCount;
  final String tier;
  final String avgPace;
  final String raidAvgPace;
  final List<RunRecordItem> recentRuns;

  const MyPageSummary({
    required this.nickname,
    this.profileImageUrl,
    required this.soloDistanceKm,
    required this.raidDistanceKm,
    required this.attendanceStreak,
    required this.isCheckedInToday,
    required this.totalRaidCount,
    this.raidParticipationCount = 0,
    this.bestRaidRank,
    this.mvpCount = 0,
    required this.tier,
    required this.avgPace,
    this.raidAvgPace = "--'--\"",
    required this.recentRuns,
  });

  double get totalDistanceKm => soloDistanceKm + raidDistanceKm;

  MyPageSummary copyWith({
    String? profileImageUrl,
    int? attendanceStreak,
    bool? isCheckedInToday,
    int? raidParticipationCount,
    int? bestRaidRank,
    int? mvpCount,
    String? raidAvgPace,
  }) {
    return MyPageSummary(
      nickname: nickname,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      soloDistanceKm: soloDistanceKm,
      raidDistanceKm: raidDistanceKm,
      attendanceStreak: attendanceStreak ?? this.attendanceStreak,
      isCheckedInToday: isCheckedInToday ?? this.isCheckedInToday,
      totalRaidCount: totalRaidCount,
      raidParticipationCount:
          raidParticipationCount ?? this.raidParticipationCount,
      bestRaidRank: bestRaidRank ?? this.bestRaidRank,
      mvpCount: mvpCount ?? this.mvpCount,
      tier: tier,
      avgPace: avgPace,
      raidAvgPace: raidAvgPace ?? this.raidAvgPace,
      recentRuns: recentRuns,
    );
  }

  factory MyPageSummary.fromJson(
    Map<String, dynamic> json, {
    String fallbackNickname = '러너',
  }) {
    final user = _asMap(json['user']);
    final stats = _asMap(json['stats']);
    final runsRaw = _asList(json['runLogs'] ?? json['recentRuns']);
    final raidRunsRaw = _asList(json['raidLogs']);
    final runs = [
      ...runsRaw.map((e) => RunRecordItem.fromJson(_asMap(e))),
      ...raidRunsRaw.map((e) => RunRecordItem.fromJson(_asMap(e))),
    ]..sort((a, b) => b.date.compareTo(a.date));

    final soloRuns = runs.where((run) => !run.isRaid);
    final raidRuns = runs.where((run) => run.isRaid);

    final rawSoloPace = json['avgPace'] ?? stats['avgPace'];
    final formattedSoloPace = _formatPace(rawSoloPace);
    final resolvedSoloPace = formattedSoloPace != "--'--\""
        ? formattedSoloPace
        : weightedAveragePace(soloRuns);

    final rawRaidPace = json['raidAvgPace'] ?? stats['raidAvgPace'];
    final formattedRaidPace = _formatPace(rawRaidPace);
    final resolvedRaidPace = formattedRaidPace != "--'--\""
        ? formattedRaidPace
        : weightedAveragePace(raidRuns);

    final lastAttendedDate = stats['lastAttendedDate']?.toString();
    final clearCount = _toInt(json['totalRaidCount'] ?? stats['raidClearCount']);
    final parsedParticipation = _toInt(
      json['raidParticipationCount'] ?? stats['raidParticipationCount'],
    );
    final participationCount = parsedParticipation > 0
        ? parsedParticipation
        : (raidRuns.length > clearCount ? raidRuns.length : clearCount);

    final bestRankRaw = json['bestRaidRank'] ?? stats['bestRaidRank'];
    final parsedBestRank = bestRankRaw is num
        ? bestRankRaw.toInt()
        : int.tryParse(bestRankRaw?.toString() ?? '');
    final parsedMvpCount = _toInt(json['mvpCount'] ?? stats['mvpCount']);

    return MyPageSummary(
      nickname:
          (json['nickname'] ?? user['nickname'])?.toString() ??
          fallbackNickname,
      profileImageUrl: (json['profileImageUrl'] ?? user['profileImageUrl'])
          ?.toString(),
      soloDistanceKm: _toDouble(
        json['soloDistanceKm'] ?? stats['personalDistanceKm'],
      ),
      raidDistanceKm: _toDouble(
        json['raidDistanceKm'] ?? stats['raidDistanceKm'],
      ),
      attendanceStreak: _toInt(json['attendanceStreak'] ?? stats['streakDays']),
      isCheckedInToday:
          json['isCheckedInToday'] as bool? ?? _isToday(lastAttendedDate),
      totalRaidCount: clearCount,
      raidParticipationCount: participationCount,
      bestRaidRank: parsedBestRank,
      mvpCount: parsedMvpCount,
      tier: (json['tier'] ?? user['tier'])?.toString() ?? 'BRONZE',
      avgPace: resolvedSoloPace,
      raidAvgPace: resolvedRaidPace,
      recentRuns: runs,
    );
  }

  static String weightedAveragePace(Iterable<RunRecordItem> runs) {
    var totalSeconds = 0.0;
    var totalDistance = 0.0;
    for (final run in runs) {
      final seconds = RunRecordItem.paceSeconds(run.avgPace);
      if (seconds == null || run.distanceKm <= 0) continue;
      totalSeconds += seconds * run.distanceKm;
      totalDistance += run.distanceKm;
    }
    if (totalDistance == 0) return "--'--\"";
    return _formatPace((totalSeconds / totalDistance).round());
  }

  static String _formatPace(dynamic value) {
    return RunRecordItem._formatPace(value);
  }

  static bool _isToday(String? date) {
    if (date == null || date.isEmpty) return false;
    final trimmed = date.trim();
    final today = DateTime.now();
    final ymdMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
    if (ymdMatch != null) {
      return int.parse(ymdMatch.group(1)!) == today.year &&
          int.parse(ymdMatch.group(2)!) == today.month &&
          int.parse(ymdMatch.group(3)!) == today.day;
    }
    final parsed = DateTime.tryParse(trimmed)?.toLocal();
    if (parsed == null) return false;
    return parsed.year == today.year &&
        parsed.month == today.month &&
        parsed.day == today.day;
  }
}

double _toDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

int _toInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const <String, dynamic>{};
}

List<dynamic> _asList(dynamic value) =>
    value is List<dynamic> ? value : const <dynamic>[];
