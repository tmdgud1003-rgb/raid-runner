import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../auth/providers/auth_provider.dart';
import '../../running/services/pending_run_sync_service.dart';
import '../models/mypage_summary.dart';
import '../repositories/mypage_repository.dart';
import '../widgets/gear_management_sheet.dart';

const String kInitialStarterTier = 'BRONZE';

MyPageSummary createInitialMyPageSummary(String nickname) {
  return MyPageSummary(
    nickname: nickname,
    profileImageUrl: null,
    soloDistanceKm: 0.0,
    raidDistanceKm: 0.0,
    attendanceStreak: 0,
    isCheckedInToday: false,
    totalRaidCount: 0,
    tier: kInitialStarterTier,
    avgPace: "--'--\"",
    recentRuns: const <RunRecordItem>[],
  );
}

final mypageProvider =
    StateNotifierProvider<MyPageNotifier, AsyncValue<MyPageSummary>>((ref) {
      final authState = ref.watch(authProvider);
      final nickname = authState.user?.nickname ?? '러너';
      final hasToken = authState.token != null && authState.token!.isNotEmpty;
      return MyPageNotifier(
        ref.watch(mypageRepositoryProvider),
        nickname,
        hasToken: hasToken,
      );
    });

class MyPageNotifier extends StateNotifier<AsyncValue<MyPageSummary>> {
  final MyPageRepository _repo;
  final String _nickname;
  int _nextRunId = 1;

  MyPageNotifier(this._repo, this._nickname, {bool hasToken = false})
    : super(AsyncValue.data(createInitialMyPageSummary(_nickname))) {
    if (hasToken) {
      load();
    }
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      await PendingRunSyncService.syncPending(_repo);
      final summary = await _repo.fetchSummary(_nickname);
      _setNextRunId(summary);
      state = AsyncValue.data(summary);
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }

  Future<void> resetMyPageRecords() async {
    state = const AsyncValue.loading();
    try {
      final summary = await _repo.resetRecords(_nickname);
      _setNextRunId(summary);
      state = AsyncValue.data(summary);
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
      rethrow;
    }
  }

  void _setNextRunId(MyPageSummary summary) {
    _nextRunId = 1;
    for (final run in summary.recentRuns) {
      if (run.runId >= _nextRunId) _nextRunId = run.runId + 1;
    }
  }

  Future<void> checkIn() async {
    final current = state.value ?? createInitialMyPageSummary(_nickname);
    if (current.isCheckedInToday) return;

    try {
      final result = await _repo.checkInAttendance();
      final serverStreak = result?['streak_days'];
      final nextStreak = serverStreak is num
          ? serverStreak.toInt()
          : (result?['alreadyCheckedIn'] == true
              ? current.attendanceStreak
              : current.attendanceStreak + 1);
      state = AsyncValue.data(
        current.copyWith(
          attendanceStreak: nextStreak,
          isCheckedInToday: true,
        ),
      );
    } catch (_) {
      // 서버 연결 실패 시 기존 상태 유지
    }
  }

  Future<void> updateProfileImage(String imageUrlOrDataUri) async {
    final current = state.value ?? createInitialMyPageSummary(_nickname);
    final savedUrl = await _repo.uploadProfileImage(imageUrlOrDataUri);
    state = AsyncValue.data(
      current.copyWith(profileImageUrl: savedUrl ?? imageUrlOrDataUri),
    );
  }

  Future<void> _addDistanceToEquippedGears(double deltaKm) async {
    if (deltaKm <= 0) return;
    final gears = await GearStorageService.loadGears();
    final updated = <String, GearItem>{};

    for (final entry in gears.entries) {
      final item = entry.value;
      final nextKm = double.parse(
        (item.accumulatedKm + deltaKm).toStringAsFixed(1),
      );
      updated[entry.key] = item.copyWith(accumulatedKm: nextKm);
    }

    await GearStorageService.saveGears(updated);
  }

  Future<void> recordSoloRun({
    required double distanceKm,
    required int durationSec,
    required String avgPace,
    bool isTierChallenge = false,
    bool tierPassed = false,
  }) async {
    final current = state.value ?? createInitialMyPageSummary(_nickname);
    final safeKm = distanceKm < 0 ? 0.0 : distanceKm;
    final updatedSoloKm = double.parse(
      (current.soloDistanceKm + safeKm).toStringAsFixed(2),
    );
    final nextPace = (avgPace.isNotEmpty && avgPace != "--'--\"")
        ? avgPace
        : current.avgPace;

    final newItem = RunRecordItem(
      runId: _nextRunId++,
      date: DateTime.now().toIso8601String().split('T').first,
      distanceKm: double.parse(safeKm.toStringAsFixed(2)),
      avgPace: nextPace,
      durationSeconds: durationSec,
      mode: isTierChallenge ? 'TIER' : 'FREE',
    );

    final updatedRuns = [newItem, ...current.recentRuns];
    final recalculatedSoloPace = MyPageSummary.weightedAveragePace(
      updatedRuns.where((run) => !run.isRaid),
    );

    state = AsyncValue.data(
      MyPageSummary(
        nickname: current.nickname,
        profileImageUrl: current.profileImageUrl,
        soloDistanceKm: updatedSoloKm,
        raidDistanceKm: current.raidDistanceKm,
        attendanceStreak: current.attendanceStreak,
        isCheckedInToday: current.isCheckedInToday,
        totalRaidCount: current.totalRaidCount,
        raidParticipationCount: current.raidParticipationCount,
        bestRaidRank: current.bestRaidRank,
        mvpCount: current.mvpCount,
        tier: current.tier,
        avgPace: recalculatedSoloPace != "--'--\""
            ? recalculatedSoloPace
            : nextPace,
        raidAvgPace: current.raidAvgPace,
        recentRuns: updatedRuns,
      ),
    );

    await _addDistanceToEquippedGears(safeKm);
  }

  Future<void> recordRaidResult({
    required String bossName,
    required double myDistanceKm,
    required int durationSec,
    required String paceText,
    required bool isDefeated,
  }) async {
    final current = state.value ?? createInitialMyPageSummary(_nickname);
    final safeKm = myDistanceKm < 0 ? 0.0 : myDistanceKm;
    final updatedRaidKm = double.parse(
      (current.raidDistanceKm + safeKm).toStringAsFixed(2),
    );
    final updatedRaidCount = isDefeated
        ? current.totalRaidCount + 1
        : current.totalRaidCount;
    final updatedRaidParticipationCount = current.raidParticipationCount + 1;
    final resolvedRaidPace = (paceText.isNotEmpty && paceText != "--'--\"")
        ? paceText
        : "--'--\"";

    final newItem = RunRecordItem(
      runId: _nextRunId++,
      date: DateTime.now().toIso8601String().split('T').first,
      distanceKm: double.parse(safeKm.toStringAsFixed(2)),
      avgPace: resolvedRaidPace,
      durationSeconds: durationSec,
      mode: 'RAID',
      bossName: bossName,
      raidCleared: isDefeated,
      isDisqualified: !isDefeated,
      raidStatus: isDefeated ? 'CLEARED' : 'FAILED',
    );

    final updatedRuns = [newItem, ...current.recentRuns];
    final recalculatedRaidPace = MyPageSummary.weightedAveragePace(
      updatedRuns.where((run) => run.isRaid),
    );

    state = AsyncValue.data(
      MyPageSummary(
        nickname: current.nickname,
        profileImageUrl: current.profileImageUrl,
        soloDistanceKm: current.soloDistanceKm,
        raidDistanceKm: updatedRaidKm,
        attendanceStreak: current.attendanceStreak,
        isCheckedInToday: current.isCheckedInToday,
        totalRaidCount: updatedRaidCount,
        raidParticipationCount: updatedRaidParticipationCount,
        bestRaidRank: current.bestRaidRank,
        mvpCount: current.mvpCount,
        tier: current.tier,
        avgPace: current.avgPace,
        raidAvgPace: recalculatedRaidPace != "--'--\""
            ? recalculatedRaidPace
            : (resolvedRaidPace != "--'--\""
                ? resolvedRaidPace
                : current.raidAvgPace),
        recentRuns: updatedRuns,
      ),
    );

    await _addDistanceToEquippedGears(safeKm);
  }
}
