import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../../../core/constants/api_constants.dart';

class RaidRankSnapshot {
  final String userId;
  final String nickname;
  final double distanceKm;
  final int durationSec;
  final double? avgPaceSec;

  const RaidRankSnapshot({
    required this.userId,
    required this.nickname,
    required this.distanceKm,
    this.durationSec = 0,
    this.avgPaceSec,
  });

  factory RaidRankSnapshot.fromJson(Map<String, dynamic> json) {
    return RaidRankSnapshot(
      userId: (json['userId'] ?? json['user_id'] ?? '').toString(),
      nickname: (json['nickname'] ?? '러너').toString(),
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ??
          (json['contributed_km'] as num?)?.toDouble() ??
          0.0,
      durationSec: (json['durationSec'] as num?)?.toInt() ??
          (json['duration_sec'] as num?)?.toInt() ??
          0,
      avgPaceSec: (json['avgPaceSec'] as num?)?.toDouble() ??
          (json['avg_pace'] as num?)?.toDouble(),
    );
  }
}

class BossHpUpdateEvent {
  final String? raidId;
  final String? bossName;
  final String? difficultyTier;
  final double remainingHp;
  final double? totalHp;
  final DateTime? endTime;
  final int? participantCount;
  final String? status;
  final String lastAttacker;
  final double damage;
  final List<RaidRankSnapshot> rankings;
  final String? mvpNickname;

  const BossHpUpdateEvent({
    this.raidId,
    this.bossName,
    this.difficultyTier,
    required this.remainingHp,
    this.totalHp,
    this.endTime,
    this.participantCount,
    this.status,
    required this.lastAttacker,
    required this.damage,
    this.rankings = const [],
    this.mvpNickname,
  });
}

class RaidChatMessageEvent {
  final String id;
  final String senderId;
  final String nickname;
  final String tier;
  final String text;
  final DateTime timestamp;
  final bool isSystem;

  const RaidChatMessageEvent({
    required this.id,
    required this.senderId,
    required this.nickname,
    this.tier = 'SILVER II',
    required this.text,
    required this.timestamp,
    this.isSystem = false,
  });
}

class RaidPlayerLeftEvent {
  final String nickname;
  final int remainingPlayers;
  final List<RaidRankSnapshot> rankings;

  const RaidPlayerLeftEvent({
    required this.nickname,
    required this.remainingPlayers,
    this.rankings = const [],
  });
}

class RaidSocketService {
  io.Socket? _socket;
  bool _isConnected = false;
  String? _lastRaidId;
  String? _lastNickname;

  final _hpController = StreamController<BossHpUpdateEvent>.broadcast();
  final _cheatController = StreamController<String>.broadcast();
  final _chatController = StreamController<RaidChatMessageEvent>.broadcast();
  final _kickedController = StreamController<String>.broadcast();
  final _playerLeftController = StreamController<RaidPlayerLeftEvent>.broadcast();
  final _connectionController = StreamController<bool>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _timeoutController = StreamController<String>.broadcast();

  Stream<BossHpUpdateEvent> get hpStream => _hpController.stream;
  Stream<String> get cheatWarningStream => _cheatController.stream;
  Stream<RaidChatMessageEvent> get chatStream => _chatController.stream;
  Stream<String> get kickedStream => _kickedController.stream;
  Stream<RaidPlayerLeftEvent> get playerLeftStream => _playerLeftController.stream;
  Stream<bool> get connectionStream => _connectionController.stream;
  Stream<String> get errorStream => _errorController.stream;
  Stream<String> get timeoutStream => _timeoutController.stream;
  bool get isConnected => _isConnected;

  dynamic _normalizeRaidId(String raidId) {
    final parsed = int.tryParse(raidId.trim());
    return parsed ?? raidId;
  }

  List<RaidRankSnapshot> _parseRankings(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => RaidRankSnapshot.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  void connectAndJoin({
    required String raidId,
    required String nickname,
    String? accessToken,
  }) {
    disconnect();
    _lastRaidId = raidId;
    _lastNickname = nickname;

    if (accessToken == null || accessToken.isEmpty) {
      _connectionController.add(false);
      return;
    }

    final socketOrigin = ApiConstants.socketUrl.replaceFirst(RegExp(r'/api/?$'), '');
    _socket = io.io(
      socketOrigin,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .enableReconnection()
          .setReconnectionAttempts(10)
          .setReconnectionDelay(2000)
          .disableAutoConnect()
          .setAuth({'token': accessToken})
          .setExtraHeaders({'Authorization': 'Bearer $accessToken'})
          .build(),
    );

    _socket!.onConnect((_) {
      _isConnected = true;
      _connectionController.add(true);
      if (_lastRaidId != null) {
        _socket!.emit('join_raid', {
          'raidId': _normalizeRaidId(_lastRaidId!),
          'nickname': _lastNickname,
        });
      }
    });

    // 네트워크 끊김 후 재연결 시 자동 복구
    _socket!.onReconnect((_) {
      _isConnected = true;
      _connectionController.add(true);
      if (_lastRaidId != null && _lastNickname != null) {
        _socket!.emit('join_raid', {
          'raidId': _normalizeRaidId(_lastRaidId!),
          'nickname': _lastNickname,
        });
      }
    });

    _socket!.on('boss_hp_update', (data) {
      if (data is Map) {
        final rawRemaining = data['remainingHpKm'] ?? data['remainingHp'];
        final rawTotal = data['totalHpKm'] ?? data['totalHp'];
        final parsedEndTime = data['endTime'] != null
            ? DateTime.tryParse(data['endTime'].toString())?.toLocal()
            : null;
        _hpController.add(
          BossHpUpdateEvent(
            raidId: data['raidId']?.toString(),
            bossName: data['bossName']?.toString(),
            difficultyTier: data['difficultyTier']?.toString(),
            remainingHp: (rawRemaining as num?)?.toDouble() ?? 0.0,
            totalHp: (rawTotal as num?)?.toDouble(),
            endTime: parsedEndTime,
            participantCount: (data['participantCount'] as num?)?.toInt(),
            status: data['status']?.toString(),
            lastAttacker: data['lastAttacker']?.toString() ?? '파티원',
            damage: (data['damage'] as num?)?.toDouble() ?? 0.0,
            rankings: _parseRankings(data['rankings']),
            mvpNickname: data['mvpNickname']?.toString(),
          ),
        );
      }
    });

    _socket!.on('raid_timeout', (data) {
      final msg = (data is Map ? data['message']?.toString() : data?.toString()) ??
          '제한 시간이 종료되어 보스가 도주했습니다.';
      _timeoutController.add(msg);
    });

    _socket!.on('raid_error', (data) {
      final msg = (data is Map ? data['error']?.toString() : data?.toString());
      if (msg != null && msg.isNotEmpty) {
        _errorController.add(msg);
      }
    });

    _socket!.on('cheat_warning', (data) {
      final msg = (data is Map ? data['message']?.toString() : data?.toString()) ??
          '비정상적인 이동 속도 및 케이던스가 감지되어 공격이 무효화되었습니다.';
      _cheatController.add(msg);
    });

    // REQ-RAID-07: 대기실 실시간 채팅 수신
    _socket!.on('raid_chat_message', (data) {
      if (data is Map) {
        _chatController.add(
          RaidChatMessageEvent(
            id: data['id']?.toString() ??
                DateTime.now().millisecondsSinceEpoch.toString(),
            senderId: data['senderId']?.toString() ?? 'unknown',
            nickname: data['nickname']?.toString() ?? '러너',
            tier: data['tier']?.toString() ?? 'SILVER II',
            text: data['text']?.toString() ?? '',
            timestamp: DateTime.tryParse(data['timestamp']?.toString() ?? '') ??
                DateTime.now(),
            isSystem: data['isSystem'] == true,
          ),
        );
      }
    });

    // REQ-RAID-08: 신고 누적/관리자 강제 퇴장 이벤트 수신
    _socket!.on('user_kicked', (data) {
      final reason = (data is Map ? data['reason']?.toString() : data?.toString()) ??
          '비속어 사용 및 신고 누적으로 레이드 대기실에서 퇴장 처리되었습니다.';
      _kickedController.add(reason);
    });

    // REQ-RAID-09: 레이드 중도 이탈 발생 시 남은 인원 보정 수신
    _socket!.on('player_left', (data) {
      if (data is Map) {
        _playerLeftController.add(
          RaidPlayerLeftEvent(
            nickname: data['nickname']?.toString() ?? '파티원',
            remainingPlayers: (data['remainingPlayers'] as num?)?.toInt() ?? 1,
            rankings: _parseRankings(data['rankings']),
          ),
        );
      }
    });

    _socket!.onDisconnect((_) {
      _isConnected = false;
      _connectionController.add(false);
    });

    _socket!.connect();
  }

  void sendRunDelta({
    required String raidId,
    required String userId,
    required double deltaKm,
    required double speedKmh,
    required int stepCount,
    required int spm,
    int elapsedSeconds = 0,
  }) {
    if (_socket != null && _isConnected && deltaKm > 0) {
      _socket!.emit('send_run_delta', {
        'raidId': _normalizeRaidId(raidId),
        'userId': userId,
        'deltaKm': double.parse(deltaKm.toStringAsFixed(4)),
        'speedKmh': double.parse(speedKmh.toStringAsFixed(1)),
        'stepCount': stepCount,
        'spm': spm,
        'elapsedSeconds': elapsedSeconds,
      });
    }
  }

  void sendChatMessage({
    required String raidId,
    required String senderId,
    required String nickname,
    required String tier,
    required String text,
  }) {
    if (_socket != null && _isConnected) {
      _socket!.emit('send_raid_chat', {
        'raidId': _normalizeRaidId(raidId),
        'senderId': senderId,
        'nickname': nickname,
        'tier': tier,
        'text': text,
      });
    }
  }

  void reportUser({
    required String raidId,
    required String targetUserId,
    required String targetNickname,
    required String reason,
  }) {
    if (_socket != null && _isConnected) {
      _socket!.emit('report_chat_user', {
        'raidId': _normalizeRaidId(raidId),
        'targetUserId': targetUserId,
        'targetNickname': targetNickname,
        'reason': reason,
      });
    }
  }

  void emitAbandonPenalty({
    required String raidId,
    required String userId,
    required String nickname,
  }) {
    if (_socket != null && _isConnected) {
      _socket!.emit('abandon_raid', {
        'raidId': _normalizeRaidId(raidId),
        'userId': userId,
        'nickname': nickname,
      });
    }
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
    _isConnected = false;
  }

  void dispose() {
    disconnect();
    _hpController.close();
    _cheatController.close();
    _chatController.close();
    _kickedController.close();
    _playerLeftController.close();
    _connectionController.close();
    _errorController.close();
    _timeoutController.close();
  }
}
