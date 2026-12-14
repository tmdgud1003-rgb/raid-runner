import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/network/dio_client.dart';
import '../../auth/providers/auth_provider.dart';
import '../../mypage/providers/mypage_provider.dart';
import '../../running/services/running_tracker_service.dart';
import '../services/raid_socket_service.dart';

class RaidRoom {
  final String id;
  final String bossName;
  final DateTime startTime;
  final DateTime? endTime;
  final int durationMinutes;
  final double targetHpKm;
  final List<String> participantTiers;
  final bool hasFirstTimeRunner;

  const RaidRoom({
    required this.id,
    required this.bossName,
    required this.startTime,
    this.endTime,
    required this.durationMinutes,
    required this.targetHpKm,
    this.participantTiers = const ['SILVER II', 'GOLD III', 'SILVER I'],
    this.hasFirstTimeRunner = false,
  });

  DateTime get effectiveEndTime =>
      endTime ?? startTime.add(Duration(minutes: durationMinutes));

  RaidRoom copyWith({DateTime? endTime, double? targetHpKm}) {
    return RaidRoom(
      id: id,
      bossName: bossName,
      startTime: startTime,
      endTime: endTime ?? this.endTime,
      durationMinutes: durationMinutes,
      targetHpKm: targetHpKm ?? this.targetHpKm,
      participantTiers: participantTiers,
      hasFirstTimeRunner: hasFirstTimeRunner,
    );
  }

  String get calculatedDifficulty {
    if (hasFirstTimeRunner) {
      return '하급 (Tier 2 보정 적용 · 입문자 포함)';
    }
    if (targetHpKm >= 25.0) return '상급 (Tier 4 · 정예 토벌)';
    if (targetHpKm >= 15.0) return '중급 (Tier 3 · 표준 레이드)';
    return '하급 (Tier 2 · 협동 입문)';
  }

  String get remainingTimeBadgeText {
    final diff = startTime.difference(DateTime.now());
    if (diff.isNegative) return '입장 가능 · 진행중';
    final mins = diff.inMinutes;
    final secs = diff.inSeconds % 60;
    return '대기 ${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}

class RaidLobbyParticipant {
  final String userId;
  final String nickname;
  final String tier;
  final double totalDistanceKm;
  final int raidClearCount;
  final String mainShoe;

  const RaidLobbyParticipant({
    required this.userId,
    required this.nickname,
    required this.tier,
    required this.totalDistanceKm,
    required this.raidClearCount,
    required this.mainShoe,
  });
}

class RaidParticipantRank {
  final String? userId;
  final String nickname;
  final double distanceKm;
  final String pace;
  final bool isMe;

  const RaidParticipantRank({
    this.userId,
    required this.nickname,
    required this.distanceKm,
    required this.pace,
    this.isMe = false,
  });
}

class RaidBattleState {
  final List<RaidRoom> rooms;
  final String activeLobbyRoomId;
  final RaidRoom? activeRoom;
  final bool isInBattle;
  final bool isSocketConnected;
  final double bossMaxHp;
  final double bossRemainingHp;
  final double myDistanceKm;
  final double mySpeedKmh;
  final int mySpm;
  final int elapsedSeconds;
  final int remainingSeconds;
  final List<RaidParticipantRank> rankings;
  final List<String> combatLogs;
  final String? cheatWarningMessage;
  final int cheatEventCount;
  final bool isCompleted;
  final bool isFailed;
  final String? mvpNickname;

  final List<RaidLobbyParticipant> lobbyParticipants;
  final List<RaidChatMessageEvent> chatMessages;
  final String? kickedReasonMessage;
  final String? toastNoticeMessage;

  final int penaltyRpDelta;
  final DateTime? matchingRestrictedUntil;
  final int abandonCount;

  const RaidBattleState({
    this.rooms = const [],
    this.activeLobbyRoomId = 'raid_01',
    this.activeRoom,
    this.isInBattle = false,
    this.isSocketConnected = false,
    this.bossMaxHp = 15.0,
    this.bossRemainingHp = 15.0,
    this.myDistanceKm = 0.0,
    this.mySpeedKmh = 0.0,
    this.mySpm = 0,
    this.elapsedSeconds = 0,
    this.remainingSeconds = 0,
    this.rankings = const [],
    this.combatLogs = const [],
    this.cheatWarningMessage,
    this.cheatEventCount = 0,
    this.isCompleted = false,
    this.isFailed = false,
    this.mvpNickname,
    this.lobbyParticipants = const [],
    this.chatMessages = const [],
    this.kickedReasonMessage,
    this.toastNoticeMessage,
    this.penaltyRpDelta = 0,
    this.matchingRestrictedUntil,
    this.abandonCount = 0,
  });

  bool get isUrgentTime =>
      isInBattle && !isCompleted && !isFailed && remainingSeconds > 0 && remainingSeconds <= 300;

  String get remainingTimeFormatted {
    final safe = remainingSeconds < 0 ? 0 : remainingSeconds;
    final hours = safe ~/ 3600;
    final mins = (safe % 3600) ~/ 60;
    final secs = safe % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  RaidParticipantRank? get currentMvp => rankings.isNotEmpty ? rankings.first : null;

  bool get isMatchingRestricted {
    if (matchingRestrictedUntil == null) return false;
    return DateTime.now().isBefore(matchingRestrictedUntil!);
  }

  String? get matchingRestrictionLabel {
    if (!isMatchingRestricted || matchingRestrictedUntil == null) return null;
    final diff = matchingRestrictedUntil!.difference(DateTime.now());
    final totalSeconds = diff.inSeconds < 0 ? 0 : diff.inSeconds;
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '남은 제한 ${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  String get myPaceFormatted {
    if (myDistanceKm < 0.01 || elapsedSeconds == 0) return "--'--\"";
    final secPerKm = (elapsedSeconds / myDistanceKm).round();
    final min = secPerKm ~/ 60;
    final sec = secPerKm % 60;
    return "$min'${sec.toString().padLeft(2, '0')}\"";
  }

  RaidBattleState copyWith({
    List<RaidRoom>? rooms,
    String? activeLobbyRoomId,
    RaidRoom? activeRoom,
    bool? isInBattle,
    bool? isSocketConnected,
    double? bossMaxHp,
    double? bossRemainingHp,
    double? myDistanceKm,
    double? mySpeedKmh,
    int? mySpm,
    int? elapsedSeconds,
    int? remainingSeconds,
    List<RaidParticipantRank>? rankings,
    List<String>? combatLogs,
    String? cheatWarningMessage,
    bool clearCheatWarning = false,
    int? cheatEventCount,
    bool? isCompleted,
    bool? isFailed,
    String? mvpNickname,
    bool clearMvpNickname = false,
    List<RaidLobbyParticipant>? lobbyParticipants,
    List<RaidChatMessageEvent>? chatMessages,
    String? kickedReasonMessage,
    bool clearKickedReason = false,
    String? toastNoticeMessage,
    bool clearToastNotice = false,
    int? penaltyRpDelta,
    DateTime? matchingRestrictedUntil,
    bool clearMatchingRestriction = false,
    int? abandonCount,
  }) {
    return RaidBattleState(
      rooms: rooms ?? this.rooms,
      activeLobbyRoomId: activeLobbyRoomId ?? this.activeLobbyRoomId,
      activeRoom: activeRoom ?? this.activeRoom,
      isInBattle: isInBattle ?? this.isInBattle,
      isSocketConnected: isSocketConnected ?? this.isSocketConnected,
      bossMaxHp: bossMaxHp ?? this.bossMaxHp,
      bossRemainingHp: bossRemainingHp ?? this.bossRemainingHp,
      myDistanceKm: myDistanceKm ?? this.myDistanceKm,
      mySpeedKmh: mySpeedKmh ?? this.mySpeedKmh,
      mySpm: mySpm ?? this.mySpm,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      rankings: rankings ?? this.rankings,
      combatLogs: combatLogs ?? this.combatLogs,
      cheatWarningMessage: clearCheatWarning
          ? null
          : (cheatWarningMessage ?? this.cheatWarningMessage),
      cheatEventCount: cheatEventCount ?? this.cheatEventCount,
      isCompleted: isCompleted ?? this.isCompleted,
      isFailed: isFailed ?? this.isFailed,
      mvpNickname: clearMvpNickname ? null : (mvpNickname ?? this.mvpNickname),
      lobbyParticipants: lobbyParticipants ?? this.lobbyParticipants,
      chatMessages: chatMessages ?? this.chatMessages,
      kickedReasonMessage: clearKickedReason
          ? null
          : (kickedReasonMessage ?? this.kickedReasonMessage),
      toastNoticeMessage: clearToastNotice
          ? null
          : (toastNoticeMessage ?? this.toastNoticeMessage),
      penaltyRpDelta: penaltyRpDelta ?? this.penaltyRpDelta,
      matchingRestrictedUntil: clearMatchingRestriction
          ? null
          : (matchingRestrictedUntil ?? this.matchingRestrictedUntil),
      abandonCount: abandonCount ?? this.abandonCount,
    );
  }
}

class RaidNotifier extends Notifier<RaidBattleState> {
  final RaidSocketService _socketService = RaidSocketService();
  late final RunningTrackerService _trackerService;

  Timer? _lobbyCountdownTimer;
  Timer? _battleSecondTimer;
  Timer? _delta10SecTimer;
  StreamSubscription? _hpSub;
  StreamSubscription? _cheatSub;
  StreamSubscription? _chatSub;
  StreamSubscription? _kickedSub;
  StreamSubscription? _playerLeftSub;
  StreamSubscription? _connSub;
  StreamSubscription? _errorSub;
  StreamSubscription? _timeoutSub;
  StreamSubscription<TrackingSnapshot>? _trackerSub;

  double _pendingDeltaKm = 0.0;
  int _pendingStepCount = 0;
  double _lastTrackedKm = 0.0;
  int _lastTrackedSteps = 0;
  String _currentUserId = 'user_local';
  String _currentNickname = '러너';
  bool _lobbySocketInitialized = false;

  static const List<String> _profanityWords = [
    '시발',
    '씨발',
    '병신',
    '새끼',
    '개새끼',
    '존나',
    '미친놈',
    '닥쳐',
    '꺼져',
    'fuck',
    'shit',
  ];

  Dio get _dio => ref.read(dioProvider);
  String? get _accessToken => ref.read(authProvider).token;

  bool isAuthorizedAdmin({String? userId, bool? isAdminFlag}) {
    return isAdminFlag == true;
  }

  @override
  RaidBattleState build() {
    _trackerService = RunningTrackerService();

    ref.onDispose(() {
      _lobbyCountdownTimer?.cancel();
      _battleSecondTimer?.cancel();
      _delta10SecTimer?.cancel();
      _hpSub?.cancel();
      _cheatSub?.cancel();
      _chatSub?.cancel();
      _kickedSub?.cancel();
      _playerLeftSub?.cancel();
      _connSub?.cancel();
      _errorSub?.cancel();
      _timeoutSub?.cancel();
      _trackerSub?.cancel();
      _socketService.dispose();
      _trackerService.dispose();
    });

    _lobbyCountdownTimer?.cancel();
    _lobbyCountdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!state.isInBattle) {
        final expired = state.matchingRestrictedUntil != null &&
            DateTime.now().isAfter(state.matchingRestrictedUntil!);
        state = state.copyWith(
          rooms: [...state.rooms],
          clearMatchingRestriction: expired,
        );
      }
    });

    return RaidBattleState(
      activeLobbyRoomId: 'raid_01',
      rooms: [
        RaidRoom(
          id: 'raid_01',
          bossName: '화염 골렘 이그니스',
          startTime:
              DateTime.now().add(const Duration(minutes: 14, seconds: 30)),
          durationMinutes: 45,
          targetHpKm: 15.0,
          participantTiers: const ['SILVER II', 'BRONZE I', 'SILVER I'],
          hasFirstTimeRunner: true,
        ),
        RaidRoom(
          id: 'raid_02',
          bossName: '서리 와이번 글라시아',
          startTime:
              DateTime.now().add(const Duration(minutes: 28, seconds: 10)),
          durationMinutes: 60,
          targetHpKm: 20.0,
          participantTiers: const ['GOLD III', 'SILVER I', 'GOLD II'],
          hasFirstTimeRunner: false,
        ),
        RaidRoom(
          id: 'raid_03',
          bossName: '심연의 히드라',
          startTime:
              DateTime.now().add(const Duration(minutes: 55, seconds: 0)),
          durationMinutes: 90,
          targetHpKm: 30.0,
          participantTiers: const ['PLATINUM IV', 'GOLD I', 'GOLD II'],
          hasFirstTimeRunner: false,
        ),
      ],
      lobbyParticipants: const [
        RaidLobbyParticipant(
          userId: 'user_minsu',
          nickname: '파티원_민수',
          tier: 'GOLD III',
          totalDistanceKm: 148.2,
          raidClearCount: 19,
          mainShoe: '아식스 노바블라스트 4',
        ),
        RaidLobbyParticipant(
          userId: 'user_jieun',
          nickname: '파티원_지은',
          tier: 'SILVER I',
          totalDistanceKm: 84.5,
          raidClearCount: 11,
          mainShoe: '나이키 페가수스 41',
        ),
        RaidLobbyParticipant(
          userId: 'user_junho',
          nickname: '파티원_준호',
          tier: 'BRONZE I',
          totalDistanceKm: 22.0,
          raidClearCount: 2,
          mainShoe: '뉴발란스 1080 v13',
        ),
      ],
      chatMessages: [
        RaidChatMessageEvent(
          id: 'sys_welcome',
          senderId: 'system',
          nickname: 'SYSTEM',
          text: '대기실 채팅에 입장했습니다. 서로 존중하는 러닝 매너를 지켜주세요!',
          timestamp: DateTime.now().subtract(const Duration(minutes: 2)),
          isSystem: true,
        ),
        RaidChatMessageEvent(
          id: 'msg_1',
          senderId: 'user_minsu',
          nickname: '파티원_민수',
          tier: 'GOLD III',
          text: '안녕하세요! 오늘 화염 골렘 5분 초반 페이스로 같이 깨보죠 🔥',
          timestamp: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
        RaidChatMessageEvent(
          id: 'msg_2',
          senderId: 'user_jieun',
          nickname: '파티원_지은',
          tier: 'SILVER I',
          text: '좋습니다! 스트레칭 끝내고 출발 대기 중입니다~',
          timestamp: DateTime.now().subtract(const Duration(seconds: 30)),
        ),
      ],
    );
  }

  void _stopBattleTimersAndTracker() {
    _battleSecondTimer?.cancel();
    _delta10SecTimer?.cancel();
    _trackerSub?.cancel();
    unawaited(_trackerService.stopTracking());
  }

  void _syncRaidToMyPage({required bool isDefeated}) {
    final room = state.activeRoom;
    if (room == null) return;
    ref.read(mypageProvider.notifier).recordRaidResult(
          bossName: room.bossName,
          myDistanceKm: state.myDistanceKm,
          durationSec: state.elapsedSeconds,
          paceText: state.myPaceFormatted,
          isDefeated: isDefeated,
        );
  }

  void _triggerCheatWarning(String reason) {
    state = state.copyWith(
      cheatWarningMessage: reason,
      cheatEventCount: state.cheatEventCount + 1,
      combatLogs: [
        '🚫 [치팅 감지] $_currentNickname 공격 무효화 ($reason)',
        ...state.combatLogs,
      ].take(6).toList(),
    );
  }

  Future<void> loadRaids({String? preferredRoomId}) async {
    try {
      final res = await _dio.get(ApiConstants.raids);
      final data = res.data;
      if (data is! Map || data['raids'] is! List) return;

      final loadedRooms = (data['raids'] as List)
          .whereType<Map>()
          .map((raw) {
            final map = Map<String, dynamic>.from(raw);
            final tiers = (map['participantTiers'] is List)
                ? (map['participantTiers'] as List)
                    .map((e) => e.toString())
                    .toList()
                : <String>[];
            final totalHp = (map['totalHpKm'] as num?)?.toDouble() ??
                (map['targetKmPerUser'] as num?)?.toDouble() ??
                15.0;
            final parsedStart = DateTime.tryParse(
                  (map['startTime'] ?? '').toString(),
                )?.toLocal() ??
                DateTime.now();
            final parsedEnd = map['endTime'] != null
                ? DateTime.tryParse(map['endTime'].toString())?.toLocal()
                : null;
            return RaidRoom(
              id: (map['id'] ?? '').toString(),
              bossName: (map['bossName'] ?? '레이드 보스').toString(),
              startTime: parsedStart,
              endTime: parsedEnd,
              durationMinutes:
                  (map['durationMinutes'] as num?)?.toInt() ?? 45,
              targetHpKm: totalHp > 0 ? totalHp : 15.0,
              participantTiers: tiers,
              hasFirstTimeRunner: map['hasFirstTimeRunner'] == true,
            );
          })
          .where((room) => room.id.isNotEmpty)
          .toList();

      if (loadedRooms.isEmpty) {
        state = state.copyWith(rooms: const [], activeLobbyRoomId: '');
        return;
      }

      final desiredId = preferredRoomId ?? state.activeLobbyRoomId;
      final selectedId = loadedRooms.any((r) => r.id == desiredId)
          ? desiredId
          : loadedRooms.first.id;

      state = state.copyWith(
        rooms: loadedRooms,
        activeLobbyRoomId: selectedId,
      );

      await loadLobbyParticipants(selectedId);
      if (_lobbySocketInitialized && _accessToken != null) {
        _attachSocketListeners();
        _socketService.connectAndJoin(
          raidId: selectedId,
          nickname: _currentNickname,
          accessToken: _accessToken,
        );
      }
    } on DioException {
      // 오프라인이거나 서버 연결 불가 시 기존 상태 유지
    }
  }

  Future<void> loadLobbyParticipants(String raidId) async {
    if (int.tryParse(raidId.trim()) == null) return;
    try {
      final res = await _dio.get(ApiConstants.raidParticipants(raidId));
      final data = res.data;
      if (data is! Map || data['participants'] is! List) return;

      final loaded = (data['participants'] as List)
          .whereType<Map>()
          .map((raw) {
            final map = Map<String, dynamic>.from(raw);
            return RaidLobbyParticipant(
              userId: (map['userId'] ?? '').toString(),
              nickname: (map['nickname'] ?? '러너').toString(),
              tier: (map['tier'] ?? 'BRONZE').toString(),
              totalDistanceKm:
                  (map['totalDistanceKm'] as num?)?.toDouble() ?? 0.0,
              raidClearCount:
                  (map['raidClearCount'] as num?)?.toInt() ?? 0,
              mainShoe: '등록된 러닝화',
            );
          })
          .toList();

      state = state.copyWith(lobbyParticipants: loaded);
    } on DioException {
      // 참가자 목록 로드 실패 시 무시
    }
  }

  void connectLobbySocket({
    required String userId,
    required String nickname,
    String? roomId,
  }) {
    _currentUserId = userId;
    _currentNickname = nickname;
    final targetRoomId = roomId ??
        state.activeLobbyRoomId.ifEmptyOrFallback(
          state.rooms.isNotEmpty ? state.rooms.first.id : '',
        );

    final alreadySame = _lobbySocketInitialized &&
        _socketService.isConnected &&
        state.activeLobbyRoomId == targetRoomId;

    _lobbySocketInitialized = true;
    if (targetRoomId.isNotEmpty) {
      state = state.copyWith(activeLobbyRoomId: targetRoomId);
    }

    unawaited(loadRaids(preferredRoomId: roomId));

    if (!alreadySame && targetRoomId.isNotEmpty) {
      _attachSocketListeners();
      _socketService.connectAndJoin(
        raidId: targetRoomId,
        nickname: nickname,
        accessToken: _accessToken,
      );
    }
  }

  String _formatPaceSec(double? paceSec, double distanceKm, int durationSec) {
    final effectiveSec = (paceSec != null && paceSec > 0)
        ? paceSec.round()
        : (distanceKm >= 0.01 && durationSec > 0
            ? (durationSec / distanceKm).round()
            : 0);
    if (effectiveSec <= 0) return "--'--\"";
    final min = effectiveSec ~/ 60;
    final sec = effectiveSec % 60;
    return "$min'${sec.toString().padLeft(2, '0')}\"";
  }

  List<RaidParticipantRank> _mergeServerRankings(List<RaidRankSnapshot> serverRankings) {
    final merged = serverRankings.map((item) {
      final isMe = (item.userId.isNotEmpty && item.userId == _currentUserId) ||
          item.nickname == _currentNickname;
      final distance = isMe && state.myDistanceKm > item.distanceKm
          ? state.myDistanceKm
          : item.distanceKm;
      final pace = isMe && state.myDistanceKm >= 0.01 && state.elapsedSeconds > 0
          ? state.myPaceFormatted
          : _formatPaceSec(item.avgPaceSec, item.distanceKm, item.durationSec);
      return RaidParticipantRank(
        userId: item.userId,
        nickname: item.nickname,
        distanceKm: distance,
        pace: pace,
        isMe: isMe,
      );
    }).toList();

    if (state.isInBattle && !merged.any((r) => r.isMe)) {
      merged.add(
        RaidParticipantRank(
          userId: _currentUserId,
          nickname: _currentNickname,
          distanceKm: state.myDistanceKm,
          pace: state.myPaceFormatted,
          isMe: true,
        ),
      );
    }

    merged.sort((a, b) => b.distanceKm.compareTo(a.distanceKm));
    return merged;
  }

  void _handleRaidTimeout(String message) {
    if (!state.isInBattle || state.isCompleted || state.isFailed) return;
    _stopBattleTimersAndTracker();
    state = state.copyWith(
      isFailed: true,
      remainingSeconds: 0,
      combatLogs: [
        '⌛ $message',
        ...state.combatLogs,
      ].take(6).toList(),
    );
  }

  void _attachSocketListeners() {
    _connSub?.cancel();
    _connSub = _socketService.connectionStream.listen((connected) {
      state = state.copyWith(isSocketConnected: connected);
    });

    _errorSub?.cancel();
    _errorSub = _socketService.errorStream.listen((errorMsg) {
      state = state.copyWith(toastNoticeMessage: errorMsg);
    });

    _timeoutSub?.cancel();
    _timeoutSub = _socketService.timeoutStream.listen((msg) {
      _handleRaidTimeout(msg);
    });

    _hpSub?.cancel();
    _hpSub = _socketService.hpStream.listen((event) {
      final effectiveMaxHp = (event.totalHp != null && event.totalHp! > 0)
          ? event.totalHp!
          : state.bossMaxHp;
      final nextHp = event.remainingHp.clamp(0.0, effectiveMaxHp);
      final failed = event.status == 'FAILED' && !state.isCompleted;
      final completed =
          !failed &&
          (event.status == 'CLEARED' || (effectiveMaxHp > 0 && nextHp <= 0.005));
      final updatedLogs = event.damage > 0
          ? [
              '⚔️ ${event.lastAttacker}의 타격! -${event.damage.toStringAsFixed(2)}km',
              if (completed) '🎉 [${state.activeRoom?.bossName ?? "보스"}] 토벌 완료!',
              ...state.combatLogs,
            ].take(6).toList()
          : [
              if (completed) '🎉 [${state.activeRoom?.bossName ?? "보스"}] 토벌 완료!',
              ...state.combatLogs,
            ].take(6).toList();

      final updatedRankings = event.rankings.isNotEmpty
          ? _mergeServerRankings(event.rankings)
          : state.rankings;
      final updatedRoom = (state.activeRoom != null && event.endTime != null)
          ? state.activeRoom!.copyWith(endTime: event.endTime)
          : state.activeRoom;
      final nextRemainingSec = updatedRoom != null
          ? updatedRoom.effectiveEndTime.difference(DateTime.now()).inSeconds.clamp(0, 86400)
          : state.remainingSeconds;
      final resolvedMvp = updatedRankings.isNotEmpty
          ? updatedRankings.first.nickname
          : event.mvpNickname;

      if (completed || failed) {
        _stopBattleTimersAndTracker();
      }

      state = state.copyWith(
        activeRoom: updatedRoom,
        bossMaxHp: effectiveMaxHp,
        bossRemainingHp: completed ? 0.0 : nextHp,
        remainingSeconds: failed ? 0 : nextRemainingSec,
        rankings: updatedRankings,
        mvpNickname: resolvedMvp,
        combatLogs: updatedLogs,
        isCompleted: completed,
        isFailed: failed || state.isFailed,
      );
    });

    _cheatSub?.cancel();
    _cheatSub = _socketService.cheatWarningStream.listen((msg) {
      _triggerCheatWarning(msg);
    });

    _chatSub?.cancel();
    _chatSub = _socketService.chatStream.listen((msg) {
      if (msg.senderId == _currentUserId) return;
      final alreadyExists = state.chatMessages.any(
        (m) =>
            m.id == msg.id ||
            (m.senderId == msg.senderId &&
                m.text == msg.text &&
                msg.timestamp.difference(m.timestamp).inSeconds.abs() <= 2),
      );
      if (alreadyExists) return;

      state = state.copyWith(chatMessages: [...state.chatMessages, msg]);
    });

    _kickedSub?.cancel();
    _kickedSub = _socketService.kickedStream.listen((reason) {
      state = state.copyWith(kickedReasonMessage: reason);
    });

    _playerLeftSub?.cancel();
    _playerLeftSub = _socketService.playerLeftStream.listen((event) {
      if (event.rankings.isNotEmpty) {
        final merged = _mergeServerRankings(event.rankings);
        state = state.copyWith(
          rankings: merged,
          mvpNickname: merged.isNotEmpty ? merged.first.nickname : state.mvpNickname,
        );
      }
      _applyPlayerLeftScaleDown(event.nickname);
    });
  }

  Future<bool> createAdminRaid({
    required String bossName,
    required DateTime startTime,
    required int durationMinutes,
    required double targetHpKm,
    String? requesterId,
    bool? requesterIsAdmin,
  }) async {
    final authUser = ref.read(authProvider).user;
    final effectiveId = requesterId ?? authUser?.id;
    final effectiveIsAdmin = requesterIsAdmin ?? authUser?.isAdmin;

    if (!isAuthorizedAdmin(
      userId: effectiveId,
      isAdminFlag: effectiveIsAdmin,
    )) {
      state = state.copyWith(
        toastNoticeMessage: '⛔ 관리자 ID만 보스 레이드를 개설할 수 있습니다.',
      );
      return false;
    }

    final difficultyTier = targetHpKm >= 25.0
        ? 'GOLD'
        : (targetHpKm >= 15.0 ? 'SILVER' : 'BRONZE');

    late final String createdId;
    try {
      final res = await _dio.post(
        ApiConstants.adminRaids,
        data: {
          'bossName': bossName,
          'startTime': startTime.toIso8601String(),
          'durationMinutes': durationMinutes,
          'difficultyTier': difficultyTier,
          'targetKmPerUser': targetHpKm,
        },
      );
      final rawRaid = res.data is Map ? res.data['raid'] : null;
      final serverId = rawRaid is Map ? rawRaid['id']?.toString() : null;
      if (serverId == null || serverId.isEmpty) {
        state = state.copyWith(
          toastNoticeMessage: '서버에서 생성된 레이드 ID를 받지 못했습니다.',
        );
        return false;
      }
      createdId = serverId;
    } on DioException catch (e) {
      final resData = e.response?.data;
      final serverMsg = resData is Map
          ? (resData['message'] ?? resData['error'])?.toString()
          : null;
      state = state.copyWith(
        toastNoticeMessage: serverMsg ?? '레이드 개설에 실패했습니다. 서버 연결과 관리자 권한을 확인해 주세요.',
      );
      return false;
    }

    final newRoom = RaidRoom(
      id: createdId,
      bossName: bossName,
      startTime: startTime,
      durationMinutes: durationMinutes,
      targetHpKm: targetHpKm,
      participantTiers: const [],
      hasFirstTimeRunner: false,
    );

    state = state.copyWith(
      rooms: [newRoom, ...state.rooms],
      activeLobbyRoomId: newRoom.id,
      toastNoticeMessage: '🔥 [$bossName] 레이드가 개설되었습니다.',
    );

    if (_lobbySocketInitialized) {
      _attachSocketListeners();
      _socketService.connectAndJoin(
        raidId: newRoom.id,
        nickname: _currentNickname,
        accessToken: _accessToken,
      );
    }
    return true;
  }

  String? sendLobbyChat({
    required String userId,
    required String nickname,
    required String rawText,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return null;

    final lower = trimmed.toLowerCase();
    final hasProfanity = _profanityWords.any((word) => lower.contains(word));
    if (hasProfanity) {
      return '비속어 및 부적절한 표현이 감지되어 메시지 전송이 차단되었습니다.';
    }

    final roomId = state.activeRoom?.id ??
        (state.activeLobbyRoomId.isNotEmpty
            ? state.activeLobbyRoomId
            : (state.rooms.isNotEmpty ? state.rooms.first.id : 'raid_01'));

    _socketService.sendChatMessage(
      raidId: roomId,
      senderId: userId,
      nickname: nickname,
      tier: 'SILVER II',
      text: trimmed,
    );

    final newMsg = RaidChatMessageEvent(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      senderId: userId,
      nickname: nickname,
      tier: 'SILVER II',
      text: trimmed,
      timestamp: DateTime.now(),
    );

    state = state.copyWith(chatMessages: [...state.chatMessages, newMsg]);
    return null;
  }

  void reportAndKickParticipant({
    required RaidChatMessageEvent targetMessage,
    required String reason,
  }) {
    final roomId = state.activeRoom?.id ??
        (state.activeLobbyRoomId.isNotEmpty
            ? state.activeLobbyRoomId
            : (state.rooms.isNotEmpty ? state.rooms.first.id : 'raid_01'));

    _socketService.reportUser(
      raidId: roomId,
      targetUserId: targetMessage.senderId,
      targetNickname: targetMessage.nickname,
      reason: reason,
    );

    final updatedParticipants = state.lobbyParticipants
        .where((p) => p.userId != targetMessage.senderId)
        .toList();

    final systemMsg = RaidChatMessageEvent(
      id: 'kick_${DateTime.now().millisecondsSinceEpoch}',
      senderId: 'system',
      nickname: 'SYSTEM',
      text:
          '🚨 신고 접수로 [${targetMessage.nickname}] 님이 대기실에서 퇴장 처리되었습니다. (사유: $reason)',
      timestamp: DateTime.now(),
      isSystem: true,
    );

    state = state.copyWith(
      lobbyParticipants: updatedParticipants,
      chatMessages: [...state.chatMessages, systemMsg],
      toastNoticeMessage:
          '${targetMessage.nickname} 님에 대한 신고 및 퇴장 조치가 완료되었습니다.',
    );
  }

  Future<bool> enterRaidBattle({
    required RaidRoom room,
    required String userId,
    required String nickname,
  }) async {
    if (state.isMatchingRestricted) {
      state = state.copyWith(
        toastNoticeMessage:
            '🚫 무단 이탈 패널티로 매칭이 제한되어 있습니다. (${state.matchingRestrictionLabel ?? "30분 제한"})',
      );
      return false;
    }

    final granted = await _trackerService.requestPermissions();
    if (!granted) {
      state = state.copyWith(
        toastNoticeMessage: '위치 및 신체활동 권한을 허용해 주세요.',
      );
      return false;
    }

    _currentUserId = userId;
    _currentNickname = nickname;
    _pendingDeltaKm = 0.0;
    _pendingStepCount = 0;
    _lastTrackedKm = 0.0;
    _lastTrackedSteps = 0;

    _attachSocketListeners();
    _socketService.connectAndJoin(
      raidId: room.id,
      nickname: nickname,
      accessToken: _accessToken,
    );

    final initialRanks = [
      RaidParticipantRank(
          userId: userId,
          nickname: nickname,
          distanceKm: 0.0,
          pace: "--'--\"",
          isMe: true),
      ...state.lobbyParticipants
          .where((p) => p.userId != userId && p.nickname != nickname)
          .map(
            (p) => RaidParticipantRank(
              userId: p.userId,
              nickname: p.nickname,
              distanceKm: 0.0,
              pace: "--'--\"",
            ),
          ),
    ];

    final effectiveRoom = room.endTime != null
        ? room
        : room.copyWith(
            endTime: DateTime.now().add(Duration(minutes: room.durationMinutes)),
          );
    final initialRemainingSec = effectiveRoom.effectiveEndTime
        .difference(DateTime.now())
        .inSeconds
        .clamp(0, 86400);

    state = state.copyWith(
      activeLobbyRoomId: effectiveRoom.id,
      activeRoom: effectiveRoom,
      isInBattle: true,
      bossMaxHp: effectiveRoom.targetHpKm,
      bossRemainingHp: effectiveRoom.targetHpKm,
      myDistanceKm: 0.0,
      mySpeedKmh: 0.0,
      mySpm: 0,
      elapsedSeconds: 0,
      remainingSeconds: initialRemainingSec,
      rankings: initialRanks,
      mvpNickname: initialRanks.isNotEmpty ? initialRanks.first.nickname : null,
      combatLogs: ['🔥 [${effectiveRoom.bossName}] 레이드 전투에 입장했습니다!'],
      clearCheatWarning: true,
      clearToastNotice: true,
      isCompleted: false,
      isFailed: initialRemainingSec <= 0,
    );

    await _trackerSub?.cancel();
    _trackerSub =
        _trackerService.snapshotStream.listen(_onRaidTrackingSnapshot);
    await _trackerService.startTracking(mockMode: false);

    _battleSecondTimer?.cancel();
    _battleSecondTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state.isInBattle && !state.isCompleted && !state.isFailed) {
        final nextRemaining = (state.activeRoom?.effectiveEndTime
                    .difference(DateTime.now())
                    .inSeconds ??
                0)
            .clamp(0, 86400);
        if (nextRemaining <= 0) {
          _handleRaidTimeout(
            '[${state.activeRoom?.bossName ?? "보스"}] 제한 시간이 종료되어 보스가 도주했습니다.',
          );
          return;
        }
        state = state.copyWith(
          elapsedSeconds: state.elapsedSeconds + 1,
          remainingSeconds: nextRemaining,
        );
      }
    });

    _delta10SecTimer?.cancel();
    _delta10SecTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (state.isInBattle &&
          !state.isCompleted &&
          !state.isFailed &&
          state.activeRoom != null &&
          _socketService.isConnected &&
          _pendingDeltaKm > 0) {
        _socketService.sendRunDelta(
          raidId: state.activeRoom!.id,
          userId: _currentUserId,
          deltaKm: _pendingDeltaKm,
          speedKmh: state.mySpeedKmh,
          stepCount: _pendingStepCount,
          spm: state.mySpm,
          elapsedSeconds: state.elapsedSeconds,
        );
        _pendingDeltaKm = 0.0;
        _pendingStepCount = 0;
      }
    });

    return true;
  }

  void _onRaidTrackingSnapshot(TrackingSnapshot snap) {
    if (!state.isInBattle || state.isCompleted) return;

    final rawDeltaKm = (snap.totalKm - _lastTrackedKm).clamp(0.0, 10.0);
    final isSpeedOrCadenceCheat =
        snap.speedKmh >= 28.0 || (rawDeltaKm > 0.05 && snap.spm == 0);

    if (snap.isCheatDetected || isSpeedOrCadenceCheat) {
      _lastTrackedKm = snap.totalKm;
      _lastTrackedSteps = snap.stepCount;

      final reason = snap.cheatReason ??
          (snap.speedKmh >= 28.0
              ? '비정상 이동 속도(${snap.speedKmh.toStringAsFixed(1)} km/h)가 감지되어 보스 타격이 무효화되었습니다.'
              : '걸음 케이던스(SPM) 미감지 상태에서 거리가 급증하여 보스 타격이 무효화되었습니다.');

      _triggerCheatWarning(reason);
      return;
    }

    final deltaKm = rawDeltaKm;
    final deltaSteps = (snap.stepCount - _lastTrackedSteps).clamp(0, 100000);
    _lastTrackedKm = snap.totalKm;
    _lastTrackedSteps = snap.stepCount;

    _pendingDeltaKm += deltaKm;
    _pendingStepCount += deltaSteps;

    final rawNextHp =
        (state.bossRemainingHp - deltaKm).clamp(0.0, state.bossMaxHp);
    final defeated = rawNextHp <= 0.005;
    final nextHp = defeated ? 0.0 : rawNextHp;

    final updatedRanks = state.rankings.map((r) {
      if (r.isMe) {
        return RaidParticipantRank(
          nickname: _currentNickname,
          distanceKm: snap.totalKm,
          pace: state.myPaceFormatted,
          isMe: true,
        );
      }
      return r;
    }).toList()
      ..sort((a, b) => b.distanceKm.compareTo(a.distanceKm));

    final updatedLogs = [
      if (deltaKm > 0)
        '⚔️ $_currentNickname 타격! -${deltaKm.toStringAsFixed(2)}km (${snap.spm} SPM)',
      if (defeated) '🎉 [${state.activeRoom?.bossName ?? "보스"}] 토벌 성공!',
      ...state.combatLogs,
    ].take(6).toList();

    if (defeated) {
      _stopBattleTimersAndTracker();
    }

    state = state.copyWith(
      myDistanceKm: snap.totalKm,
      mySpeedKmh: snap.speedKmh,
      mySpm: snap.spm,
      bossRemainingHp: nextHp,
      rankings: updatedRanks,
      mvpNickname: updatedRanks.isNotEmpty ? updatedRanks.first.nickname : state.mvpNickname,
      combatLogs: updatedLogs,
      isCompleted: defeated,
    );
  }

  void _applyPlayerLeftScaleDown(String leftNickname) {
    final beforeCount = state.rankings.length;
    if (beforeCount <= 1) return;

    final remainingRanks =
        state.rankings.where((r) => r.nickname != leftNickname).toList();
    final afterCount = remainingRanks.length;
    final ratio = afterCount / beforeCount;

    final adjustedMaxHp =
        double.parse((state.bossMaxHp * ratio).toStringAsFixed(2));
    final adjustedRemainingHp =
        double.parse((state.bossRemainingHp * ratio).toStringAsFixed(2));
    final alreadyDefeated = adjustedRemainingHp <= 0.005;

    if (alreadyDefeated) {
      _stopBattleTimersAndTracker();
    }

    state = state.copyWith(
      bossMaxHp: adjustedMaxHp,
      bossRemainingHp: alreadyDefeated ? 0.0 : adjustedRemainingHp,
      rankings: remainingRanks,
      isCompleted: alreadyDefeated,
      toastNoticeMessage:
          '⚠️ [$leftNickname] 중도 이탈! 남은 $afterCount인 기준으로 목표 거리가 ${adjustedMaxHp.toStringAsFixed(1)}km로 보정되었습니다.',
      combatLogs: [
        '⚠️ [$leftNickname] 중도 이탈 → 남은 인원($afterCount명) 기준 목표 HP 하향 보정 완료',
        ...state.combatLogs,
      ].take(6).toList(),
    );
  }

  void dismissCheatWarning() {
    state = state.copyWith(clearCheatWarning: true);
  }

  void dismissKickedReason() {
    state = state.copyWith(clearKickedReason: true);
  }

  void clearToastNotice() {
    state = state.copyWith(clearToastNotice: true);
  }

  void finishRaidAndShowResult() {
    _stopBattleTimersAndTracker();
    state = state.copyWith(
      bossRemainingHp: 0.0,
      isCompleted: true,
    );
  }

  Future<void> confirmBossDefeatedAndReturnToLobby() async {
    final activeRoom = state.activeRoom;
    final defeatedBossName = activeRoom?.bossName ?? '레이드 보스';
    final avgPaceSec = state.myDistanceKm >= 0.01 && state.elapsedSeconds > 0
        ? (state.elapsedSeconds / state.myDistanceKm)
        : null;

    if (activeRoom != null && int.tryParse(activeRoom.id.trim()) != null) {
      if (_pendingDeltaKm > 0 && _socketService.isConnected) {
        _socketService.sendRunDelta(
          raidId: activeRoom.id,
          userId: _currentUserId,
          deltaKm: _pendingDeltaKm,
          speedKmh: state.mySpeedKmh,
          stepCount: _pendingStepCount,
          spm: state.mySpm,
          elapsedSeconds: state.elapsedSeconds,
        );
        _pendingDeltaKm = 0.0;
        _pendingStepCount = 0;
      }
      try {
        await _dio.post(
          ApiConstants.raidFinish(activeRoom.id),
          data: {
            'durationSec': state.elapsedSeconds,
            'avgPace': ?avgPaceSec,
          },
        );
      } catch (_) {}
    }

    _syncRaidToMyPage(isDefeated: true);
    await exitRaidBattle(
      toastMessage: '🏆 [$defeatedBossName] 토벌 완료! 마이페이지와 목록에 반영되었습니다.',
    );
  }

  Future<void> confirmRaidFailedAndReturnToLobby() async {
    final activeRoom = state.activeRoom;
    final bossName = activeRoom?.bossName ?? '레이드 보스';
    final avgPaceSec = state.myDistanceKm >= 0.01 && state.elapsedSeconds > 0
        ? (state.elapsedSeconds / state.myDistanceKm)
        : null;

    if (activeRoom != null && int.tryParse(activeRoom.id.trim()) != null) {
      try {
        await _dio.post(
          ApiConstants.raidFinish(activeRoom.id),
          data: {
            'durationSec': state.elapsedSeconds,
            'avgPace': ?avgPaceSec,
          },
        );
      } catch (_) {}
    }

    _syncRaidToMyPage(isDefeated: false);
    await exitRaidBattle(
      toastMessage: '⌛ [$bossName] 제한 시간이 종료되어 보스가 도주했습니다.',
    );
  }

  Future<void> abandonRaidWithPenalty() async {
    const rpPenalty = -15;
    final restrictedUntil = DateTime.now().add(const Duration(minutes: 30));
    final avgPaceSec = state.myDistanceKm >= 0.01 && state.elapsedSeconds > 0
        ? (state.elapsedSeconds / state.myDistanceKm)
        : null;

    _syncRaidToMyPage(isDefeated: false);

    if (state.activeRoom != null) {
      _socketService.emitAbandonPenalty(
        raidId: state.activeRoom!.id,
        userId: _currentUserId,
        nickname: _currentNickname,
      );
      try {
        await _dio.post(
          ApiConstants.raidAbandonPenalty(state.activeRoom!.id),
          data: {
            'userId': _currentUserId,
            'rpDelta': rpPenalty,
            'matchingRestrictedUntil': restrictedUntil.toIso8601String(),
            'restrictionMinutes': 30,
            'durationSec': state.elapsedSeconds,
            'avgPace': ?avgPaceSec,
          },
        );
      } catch (_) {}
    }

    final nextRpDelta = state.penaltyRpDelta + rpPenalty;
    final nextAbandonCount = state.abandonCount + 1;

    _stopBattleTimersAndTracker();

    state = state.copyWith(
      isInBattle: false,
      activeRoom: null,
      isCompleted: false,
      clearCheatWarning: true,
      penaltyRpDelta: nextRpDelta,
      matchingRestrictedUntil: restrictedUntil,
      abandonCount: nextAbandonCount,
      toastNoticeMessage:
          '🚫 무단 이탈 패널티 적용: 누적 $nextRpDelta RP · 30분 레이드 매칭 제한 (이탈 $nextAbandonCount회)',
    );

    if (_lobbySocketInitialized && state.activeLobbyRoomId.isNotEmpty) {
      _socketService.connectAndJoin(
        raidId: state.activeLobbyRoomId,
        nickname: _currentNickname,
        accessToken: _accessToken,
      );
    }
  }

  Future<void> exitRaidBattle({String? toastMessage}) async {
    _stopBattleTimersAndTracker();

    state = state.copyWith(
      isInBattle: false,
      activeRoom: null,
      isCompleted: false,
      isFailed: false,
      remainingSeconds: 0,
      clearMvpNickname: true,
      clearCheatWarning: true,
      toastNoticeMessage: toastMessage,
    );

    if (_lobbySocketInitialized && state.activeLobbyRoomId.isNotEmpty) {
      _socketService.connectAndJoin(
        raidId: state.activeLobbyRoomId,
        nickname: _currentNickname,
        accessToken: _accessToken,
      );
    }
  }
}

extension _StringFallbackExt on String {
  String ifEmptyOrFallback(String fallback) => isEmpty ? fallback : this;
}

final raidProvider = NotifierProvider<RaidNotifier, RaidBattleState>(() {
  return RaidNotifier();
});