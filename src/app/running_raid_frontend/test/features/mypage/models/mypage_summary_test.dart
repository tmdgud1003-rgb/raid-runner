import 'package:flutter_test/flutter_test.dart';
import 'package:running_raid_frontend/features/mypage/models/mypage_summary.dart';

void main() {
  group('MyPageSummary.fromJson', () {
    test('maps API run and raid logs into newest-first activity records', () {
      final summary = MyPageSummary.fromJson({
        'user': {'nickname': 'Runner', 'tier': 'BRONZE'},
        'stats': {
          'personalDistanceKm': 2.0,
          'raidDistanceKm': 0.5,
          'streakDays': 3,
          'raidClearCount': 1,
        },
        'runLogs': [
          {
            'id': '10',
            'run_mode': 'FREE',
            'distance_km': '2.0',
            'duration_sec': 780,
            'avg_pace': '6.5',
            'created_at': '2025-01-02T10:00:00.000Z',
          },
        ],
        'raidLogs': [
          {
            'id': '11',
            'boss_name': '화염 골렘',
            'contributed_km': '0.5',
            'status': 'CLEARED',
            'joined_at': '2025-01-03T10:00:00.000Z',
          },
        ],
      });

      expect(summary.nickname, 'Runner');
      expect(summary.totalRaidCount, 1);
      expect(summary.avgPace, "6'30\"");
      expect(summary.recentRuns, hasLength(2));
      expect(summary.recentRuns.first.isRaid, isTrue);
      expect(summary.recentRuns.first.bossName, '화염 골렘');
      expect(summary.recentRuns.last.isRaid, isFalse);
      expect(summary.recentRuns.last.distanceKm, 2.0);
    });

    test('keeps an empty activity list empty when there are no logs', () {
      final summary = MyPageSummary.fromJson({
        'user': {'nickname': 'Runner'},
        'stats': {'personalDistanceKm': 0, 'raidDistanceKm': 0},
        'runLogs': [],
        'raidLogs': [],
      });

      expect(summary.recentRuns, isEmpty);
      expect(summary.avgPace, "--'--\"");
    });

    test('formats the server average pace for tier progress', () {
      final summary = MyPageSummary.fromJson({
        'user': {'nickname': 'Runner'},
        'stats': {'avgPace': 6.25},
        'runLogs': [],
        'raidLogs': [],
      });

      expect(summary.avgPace, "6'15\"");
    });

    test('keeps raid average pace and clear/participation checks separate from solo runs', () {
      final today = DateTime.now();
      final todayYmd =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      final summary = MyPageSummary.fromJson({
        'user': {'nickname': 'Runner', 'tier': 'SILVER'},
        'stats': {
          'personalDistanceKm': 5.0,
          'raidDistanceKm': 3.5,
          'streakDays': 4,
          'lastAttendedDate': todayYmd,
          'raidParticipationCount': 3,
          'raidClearCount': 2,
          'avgPace': 360,
          'raidAvgPace': 315,
          'bestRaidRank': 1,
          'mvpCount': 2,
        },
        'runLogs': [
          {
            'id': '1',
            'run_mode': 'FREE',
            'distance_km': '5.0',
            'duration_sec': 1800,
            'avg_pace': '360',
            'created_at': '2026-12-12T10:00:00.000Z',
          },
        ],
        'raidLogs': [
          {
            'id': '2',
            'boss_name': '화염 골렘',
            'contributed_km': '2.0',
            'duration_sec': 600,
            'avg_pace': '300',
            'status': 'CLEARED',
            'is_disqualified': false,
            'raidCleared': true,
            'joined_at': '2026-12-13T10:00:00.000Z',
          },
          {
            'id': '3',
            'boss_name': '서리 와이번',
            'contributed_km': '1.5',
            'duration_sec': 502,
            'avg_pace': '335',
            'status': 'FAILED',
            'is_disqualified': true,
            'raidCleared': false,
            'joined_at': '2026-12-11T10:00:00.000Z',
          },
        ],
      });

      expect(summary.isCheckedInToday, isTrue);
      expect(summary.attendanceStreak, 4);
      expect(summary.avgPace, "6'00\"");
      expect(summary.raidAvgPace, "5'15\"");
      expect(summary.totalRaidCount, 2);
      expect(summary.raidParticipationCount, 3);
      expect(summary.bestRaidRank, 1);
      expect(summary.mvpCount, 2);
      final clearedRaid = summary.recentRuns.firstWhere((r) => r.runId == 2);
      final failedRaid = summary.recentRuns.firstWhere((r) => r.runId == 3);
      expect(clearedRaid.raidCleared, isTrue);
      expect(clearedRaid.avgPace, "5'00\"");
      expect(failedRaid.raidCleared, isFalse);
      expect(failedRaid.isDisqualified, isTrue);
    });
  });
}
