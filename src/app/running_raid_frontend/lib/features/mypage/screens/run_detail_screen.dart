import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../models/mypage_summary.dart';

class RunDetailScreen extends StatelessWidget {
  final RunRecordItem run;
  const RunDetailScreen({super.key, required this.run});

  String _formatDuration(int sec) {
    if (sec <= 0) return '—';
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m분 $s초';
  }

  String _modeBadgeLabel(String mode) {
    switch (mode.toUpperCase()) {
      case 'TIER':
      case 'TIER_TEST':
        return '티어 상승용 러닝';
      case 'RAID':
        return '보스 레이드';
      default:
        return '자유 러닝';
    }
  }

  String get _recordSummaryLabel {
    final title = run.isRaid ? '레이드 기록' : '러닝 기록';
    final prefix = run.date.trim().isNotEmpty
        ? '$title (${run.date.trim()})'
        : title;
    return '$prefix · ${run.distanceKm.toStringAsFixed(2)} km · ${run.avgPace}';
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B191E),
        appBar: AppBar(
          leading: Padding(
            padding: const EdgeInsets.all(8.0),
            child: InkWell(
              onTap: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/mypage');
                }
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                  border: Border.all(
                    color: const Color(0xFF4DD0E1).withValues(alpha: 0.35),
                  ),
                ),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
          title: const Text(
            '러닝 상세 기록',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              color: Colors.white,
              letterSpacing: 0.4,
            ),
          ),
          centerTitle: true,
          backgroundColor: const Color(0xFF0D2127),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0D2127), Color(0xFF0A171C), Color(0xFF0E231D)],
            ),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildMainRecordCard(),
                const SizedBox(height: 16),
                _buildSubMetricsRow(),
                const SizedBox(height: 20),
                _buildActionNoteCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainRecordCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF16323B).withValues(alpha: 0.94),
            const Color(0xFF193B32).withValues(alpha: 0.94),
          ],
        ),
        border: Border.all(
          color: const Color(0xFF4DD0E1).withValues(alpha: 0.45),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF26C6DA).withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF4DD0E1).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFF4DD0E1).withValues(alpha: 0.65),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.bolt_rounded,
                  size: 15,
                  color: Color(0xFF80DEEA),
                ),
                const SizedBox(width: 4),
                Text(
                  _modeBadgeLabel(run.mode),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF80DEEA),
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF80DEEA).withValues(alpha: 0.28),
              ),
            ),
            child: Text(
              _recordSummaryLabel,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFFB2EBF2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${run.distanceKm.toStringAsFixed(2)} km',
            style: const TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            run.date,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.62),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Divider(
              height: 1,
              color: const Color(0xFF4DD0E1).withValues(alpha: 0.22),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _MetricColumn(
                  icon: Icons.speed_rounded,
                  iconColor: const Color(0xFF4DD0E1),
                  label: '평균 페이스',
                  value: run.avgPace,
                ),
              ),
              Container(
                width: 1,
                height: 44,
                color: Colors.white.withValues(alpha: 0.12),
              ),
              Expanded(
                child: _MetricColumn(
                  icon: Icons.timer_outlined,
                  iconColor: const Color(0xFFFFB74D),
                  label: '소요 시간',
                  value: _formatDuration(run.durationSeconds),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSubMetricsRow() {
    final estimatedKcal = (run.distanceKm * 62).round();

    return Row(
      children: [
        Expanded(
          child: _HudMiniCard(
            icon: Icons.local_fire_department_rounded,
            accentColor: const Color(0xFFFF7043),
            title: '추정 소모 열량',
            value: '$estimatedKcal kcal',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _HudMiniCard(
            icon: Icons.verified_rounded,
            accentColor: const Color(0xFF81C784),
            title: '기록 상태',
            value: run.isRaid ? '참여 기록' : '정상 완주',
          ),
        ),
      ],
    );
  }

  Widget _buildActionNoteCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF112329).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF81C784).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: const Color(0xFF81C784).withValues(alpha: 0.15),
            ),
            child: const Icon(
              Icons.trending_up_rounded,
              color: Color(0xFF81C784),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              run.isRaid
                  ? '보스 레이드 참여 기록입니다.'
                  : '개인 러닝 누적 거리 및 티어 산정에 반영된 공식 기록입니다.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: Colors.white.withValues(alpha: 0.78),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricColumn extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _MetricColumn({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: iconColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.65),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

class _HudMiniCard extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String title;
  final String value;

  const _HudMiniCard({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF112329).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accentColor),
              const SizedBox(width: 5),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.68),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
