import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mypage/repositories/mypage_repository.dart';

class PendingSoloRun {
  final double distanceKm;
  final int durationSec;
  final String avgPace;
  final int avgSpm;
  final List<Map<String, double>> routeJson;
  final String createdAtIso;

  const PendingSoloRun({
    required this.distanceKm,
    required this.durationSec,
    required this.avgPace,
    required this.avgSpm,
    required this.routeJson,
    required this.createdAtIso,
  });

  Map<String, dynamic> toJson() => {
        'distanceKm': distanceKm,
        'durationSec': durationSec,
        'avgPace': avgPace,
        'avgSpm': avgSpm,
        'routeJson': routeJson,
        'createdAtIso': createdAtIso,
      };

  factory PendingSoloRun.fromJson(Map<String, dynamic> json) {
    final rawRoute = json['routeJson'] is List ? json['routeJson'] as List : const [];
    final route = rawRoute.whereType<Map>().map((pt) {
      return <String, double>{
        'latitude': (pt['latitude'] as num?)?.toDouble() ?? 0.0,
        'longitude': (pt['longitude'] as num?)?.toDouble() ?? 0.0,
      };
    }).toList();

    return PendingSoloRun(
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0.0,
      durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
      avgPace: (json['avgPace'] ?? "--'--\"").toString(),
      avgSpm: (json['avgSpm'] as num?)?.toInt() ?? 0,
      routeJson: route,
      createdAtIso: (json['createdAtIso'] ?? '').toString(),
    );
  }
}

class PendingRunSyncService {
  static const String storageKey = 'pending_solo_runs_v1';
  static const int _maxQueuedRuns = 50;

  static Future<List<PendingSoloRun>> loadQueue() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => PendingSoloRun.fromJson(Map<String, dynamic>.from(item)))
          .where((run) => run.distanceKm > 0 && run.durationSec > 0)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _saveQueue(List<PendingSoloRun> queue) async {
    final prefs = await SharedPreferences.getInstance();
    if (queue.isEmpty) {
      await prefs.remove(storageKey);
      return;
    }
    final trimmed = queue.length > _maxQueuedRuns
        ? queue.sublist(queue.length - _maxQueuedRuns)
        : queue;
    await prefs.setString(
      storageKey,
      jsonEncode(trimmed.map((item) => item.toJson()).toList()),
    );
  }

  static Future<void> enqueue(PendingSoloRun run) async {
    if (run.distanceKm <= 0 || run.durationSec <= 0) return;
    final current = await loadQueue();
    await _saveQueue([...current, run]);
  }

  static Future<int> syncPending(MyPageRepository repo) async {
    final queue = await loadQueue();
    if (queue.isEmpty) return 0;

    final remaining = <PendingSoloRun>[];
    var syncedCount = 0;
    var networkFailed = false;

    for (final item in queue) {
      if (networkFailed) {
        remaining.add(item);
        continue;
      }
      try {
        await repo.submitSoloRun(
          distanceKm: item.distanceKm,
          durationSec: item.durationSec,
          avgPace: item.avgPace,
          avgSpm: item.avgSpm,
          routeJson: item.routeJson,
        );
        syncedCount += 1;
      } on DioException {
        networkFailed = true;
        remaining.add(item);
      } on ArgumentError {
        // Invalid payload should not block the rest of the queue forever
      }
    }

    await _saveQueue(remaining);
    return syncedCount;
  }

  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
  }
}
