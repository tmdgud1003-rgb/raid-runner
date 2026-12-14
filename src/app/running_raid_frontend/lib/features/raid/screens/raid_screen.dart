import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/pixel_theme.dart';
import '../../../core/widgets/pixel_ui.dart';
import '../../auth/providers/auth_provider.dart';
import '../../mypage/providers/mypage_provider.dart';
import '../providers/raid_provider.dart';
import '../services/raid_socket_service.dart';

enum _BossVisualElement { fire, ice, abyss }

String _resolveBossImageAsset(_BossVisualElement element) {
  switch (element) {
    case _BossVisualElement.fire:
      return 'assets/images/boss_fire_golem.png';
    case _BossVisualElement.ice:
      return 'assets/images/boss_frost_wyvern.png';
    case _BossVisualElement.abyss:
      return 'assets/images/boss_abyss_hydra.png';
  }
}

Color _resolveBossAccentByName(String bossName) {
  if (bossName.contains('서리') ||
      bossName.contains('와이번') ||
      bossName.contains('빙결') ||
      bossName.contains('글라시아')) {
    return const Color(0xFF4CE5FF);
  }
  if (bossName.contains('심연') ||
      bossName.contains('히드라') ||
      bossName.contains('어둠') ||
      bossName.contains('카이저')) {
    return const Color(0xFFB46CFF);
  }
  return const Color(0xFFFF6A3D);
}

_BossVisualElement _resolveBossElementByName(String bossName, [int index = 0]) {
  if (bossName.contains('서리') ||
      bossName.contains('와이번') ||
      bossName.contains('빙결') ||
      bossName.contains('글라시아')) {
    return _BossVisualElement.ice;
  }
  if (bossName.contains('심연') ||
      bossName.contains('히드라') ||
      bossName.contains('어둠') ||
      bossName.contains('카이저')) {
    return _BossVisualElement.abyss;
  }
  if (bossName.contains('화염') ||
      bossName.contains('골렘') ||
      bossName.contains('이그니스')) {
    return _BossVisualElement.fire;
  }
  return _BossVisualElement.values[index % _BossVisualElement.values.length];
}

class RaidScreen extends ConsumerStatefulWidget {
  const RaidScreen({super.key});

  @override
  ConsumerState<RaidScreen> createState() => _RaidScreenState();
}

class _RaidScreenState extends ConsumerState<RaidScreen> {
  static const Color _bgDark = PixelTheme.deepForest;
  static const Color _cardDark = PixelTheme.darkSlate;
  static const Color _goldBorder = PixelTheme.gold;
  static const Color _goldBright = PixelTheme.ivory;

  bool _didConnectLobby = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureLobbySocketConnected();
    });
  }

  void _ensureLobbySocketConnected() {
    if (!mounted) return;
    final authUser = ref.read(authProvider).user;
    final userId = authUser?.id ?? 'user_local';
    final nickname = authUser?.nickname ?? '러너';
    ref
        .read(raidProvider.notifier)
        .connectLobbySocket(userId: userId, nickname: nickname);
    _didConnectLobby = true;
  }

  void _showMatchingRestrictedDialog(
    BuildContext context,
    RaidBattleState state,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        title: const Row(
          children: [
            Icon(Icons.timer_off_rounded, color: Colors.red, size: 24),
            SizedBox(width: 8),
            Text(
              '매칭 제한 적용 중',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          '무단 이탈 패널티로 레이드 입장이 제한되어 있습니다.\n\n'
          '• 누적 RP 보정: ${state.penaltyRpDelta} RP (이탈 ${state.abandonCount}회)\n'
          '• ${state.matchingRestrictionLabel ?? "제한 시간 남음"}',
          style: const TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          PixelButton(
            onPressed: () => Navigator.pop(ctx),
            color: PixelTheme.gold,
            borderColor: PixelTheme.ivory,
            child: const Text(
              '확인',
              style: TextStyle(color: PixelTheme.deepForest),
            ),
          ),
        ],
      ),
    );
  }

  void _showCreateRaidDialog(BuildContext context, WidgetRef ref) {
    final bossNameController = TextEditingController(text: '심연의 카이저');
    final durationController = TextEditingController(text: '45');
    final targetHpController = TextEditingController(text: '5.0');
    String selectedRaidType = 'TIER_RESTRICTED';
    String selectedMinTier = 'SILVER';
    String selectedLimitedMinTier = 'ALL';
    int selectedMaxParticipants = 4;
    int startAfterMinutes = 0;

    const tierOptions = [
      'IRON',
      'BRONZE',
      'SILVER',
      'GOLD',
      'PLATINUM',
      'DIAMOND',
      'CHALLENGER',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: PixelTheme.deepForest,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final isAutoBoss = selectedRaidType == 'RANDOM_AUTO_BOSS';
            final isLimited = selectedRaidType == 'LIMITED_PARTY';

            Widget buildModeChip(String type, String title, Color color) {
              final active = selectedRaidType == type;
              return Expanded(
                child: PixelButton(
                  onPressed: () => setModalState(() => selectedRaidType = type),
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  color: active ? color : PixelTheme.darkSlate,
                  borderColor: active ? PixelTheme.ivory : color.withValues(alpha: 0.6),
                  shadowColor: PixelTheme.deepForest,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: active ? PixelTheme.deepForest : PixelTheme.ivory,
                    ),
                  ),
                ),
              );
            }

            final modeDescription = isAutoBoss
                ? '모든 티어가 인원 제한 없이 무작위 참여! 참가자들의 평균 티어를 계산해 시스템이 보스와 목표 거리를 자동 생성합니다.'
                : isLimited
                ? '최대 인원수를 제한해 소규모 정예 파티 느낌으로 진행하는 규칙 지정 레이드입니다.'
                : '지정한 최소 티어 이상 유저만 참여 가능한 공식 레이드입니다. (인원 무제한)';

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: Colors.grey.shade300),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Row(
                    children: [
                      Icon(Icons.shield_rounded, color: Colors.deepOrange),
                      SizedBox(width: 8),
                      Text(
                        'ADMIN · 신규 보스 레이드 개설',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      buildModeChip('TIER_RESTRICTED', '지정 티어', PixelTheme.gold),
                      const SizedBox(width: 6),
                      buildModeChip('RANDOM_AUTO_BOSS', '무작위 자동', PixelTheme.mint),
                      const SizedBox(width: 6),
                      buildModeChip('LIMITED_PARTY', '소규모 규칙', PixelTheme.aqua),
                    ],
                  ),
                  const SizedBox(height: 10),
                  PixelPanel(
                    padding: const EdgeInsets.all(10),
                    color: PixelTheme.darkSlate,
                    borderColor: isAutoBoss
                        ? PixelTheme.mint
                        : isLimited
                        ? PixelTheme.aqua
                        : PixelTheme.gold,
                    child: Text(
                      modeDescription,
                      style: const TextStyle(
                        color: PixelTheme.ivory,
                        fontSize: 11.5,
                        height: 1.45,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!isAutoBoss) ...[
                    TextField(
                      controller: bossNameController,
                      decoration: const InputDecoration(
                        labelText: '보스 이름',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: durationController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '진행 시간 (분)',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.zero,
                            ),
                          ),
                        ),
                      ),
                      if (!isAutoBoss) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: targetHpController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: '1인당 목표 거리 (km)',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (selectedRaidType == 'TIER_RESTRICTED') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedMinTier,
                      decoration: const InputDecoration(
                        labelText: '최소 참여 가능 티어 (인원 무제한)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                      items: tierOptions
                          .map(
                            (tier) => DropdownMenuItem(
                              value: tier,
                              child: Text('$tier 티어 이상'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => selectedMinTier = v);
                      },
                    ),
                  ],
                  if (isLimited) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: selectedMaxParticipants,
                            decoration: const InputDecoration(
                              labelText: '최대 정원 (소규모)',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            items: const [2, 3, 4, 5, 6, 8, 10]
                                .map(
                                  (n) => DropdownMenuItem(
                                    value: n,
                                    child: Text('최대 $n명'),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => selectedMaxParticipants = v);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedLimitedMinTier,
                            decoration: const InputDecoration(
                              labelText: '참여 티어 규칙',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: 'ALL',
                                child: Text('전 티어 허용'),
                              ),
                              ...tierOptions.map(
                                (tier) => DropdownMenuItem(
                                  value: tier,
                                  child: Text('$tier 이상'),
                                ),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => selectedLimitedMinTier = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: startAfterMinutes,
                    decoration: const InputDecoration(
                      labelText: '레이드 시작 시간 설정',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('즉시 시작 (바로 입장)')),
                      DropdownMenuItem(
                        value: 15,
                        child: Text('15분 후 시작 (30분 전 대기실)'),
                      ),
                      DropdownMenuItem(
                        value: 30,
                        child: Text('30분 후 시작 (정규 대기실)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => startAfterMinutes = v);
                    },
                  ),
                  const SizedBox(height: 18),
                  PixelButton(
                    onPressed: () async {
                      final authUser = ref.read(authProvider).user;
                      final bossName = isAutoBoss
                          ? '미지의 보스 (평균 티어 자동 생성)'
                          : (bossNameController.text.trim().isEmpty
                              ? '신규 레이드 보스'
                              : bossNameController.text.trim());
                      final duration =
                          int.tryParse(durationController.text.trim()) ?? 45;
                      final targetHp = isAutoBoss
                          ? 3.0
                          : (double.tryParse(targetHpController.text.trim()) ??
                              5.0);
                      final String? minTierParam = selectedRaidType == 'TIER_RESTRICTED'
                          ? selectedMinTier
                          : (isLimited && selectedLimitedMinTier != 'ALL'
                              ? selectedLimitedMinTier
                              : null);
                      final int? maxParticipantsParam =
                          isLimited ? selectedMaxParticipants : null;

                      final created = await ref
                          .read(raidProvider.notifier)
                          .createAdminRaid(
                            bossName: bossName,
                            startTime: DateTime.now().add(
                              Duration(minutes: startAfterMinutes),
                            ),
                            durationMinutes: duration,
                            targetHpKm: targetHp,
                            raidType: selectedRaidType,
                            minTier: minTierParam,
                            maxParticipants: maxParticipantsParam,
                            requesterId: authUser?.id,
                            requesterIsAdmin: authUser?.isAdmin,
                          );

                      if (!created && context.mounted) {
                        final errMsg = ref.read(raidProvider).toastNoticeMessage ??
                            '관리자 ID만 레이드를 개설할 수 있습니다.';
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(errMsg),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                      }

                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    color: PixelTheme.fire,
                    borderColor: PixelTheme.ivory,
                    shadowColor: const Color(0xFF641B16),
                    child: Text(
                      isAutoBoss
                          ? '무작위 자동 보스 방 오픈'
                          : isLimited
                          ? '소규모 규칙 레이드 방 오픈'
                          : '지정 티어 레이드 방 오픈',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: PixelTheme.ivory,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        bossNameController.dispose();
        durationController.dispose();
        targetHpController.dispose();
      });
    });
  }

  void _showLobbyChatAndParticipantsSheet(BuildContext context, WidgetRef ref) {
    _ensureLobbySocketConnected();
    final chatController = TextEditingController();
    final scrollController = ScrollController();
    final authUser = ref.read(authProvider).user;
    final myUserId = authUser?.id ?? 'user_local';
    final myNickname = authUser?.nickname ?? '러너';

    final initialState = ref.read(raidProvider);
    var participants = List<RaidLobbyParticipant>.from(
      initialState.lobbyParticipants,
    );
    var messages = List<RaidChatMessageEvent>.from(initialState.chatMessages);
    final isSocketConnected = initialState.isSocketConnected;

    Color resolveTierAccent(String tier) {
      final upper = tier.toUpperCase();
      if (upper.startsWith('PLATINUM')) return const Color(0xFF6EF3D6);
      if (upper.startsWith('GOLD')) return const Color(0xFFE5C57B);
      if (upper.startsWith('SILVER')) return const Color(0xFFBCCAD6);
      return const Color(0xFFC88A5B);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            void scrollToBottom() {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (scrollController.hasClients) {
                  scrollController.animateTo(
                    scrollController.position.maxScrollExtent,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                  );
                }
              });
            }

            void syncFromProvider() {
              final latest = ref.read(raidProvider);
              setSheetState(() {
                participants = List<RaidLobbyParticipant>.from(
                  latest.lobbyParticipants,
                );
                messages = List<RaidChatMessageEvent>.from(latest.chatMessages);
              });
            }

            void submitMessage() {
              final blockReason = ref
                  .read(raidProvider.notifier)
                  .sendLobbyChat(
                    userId: myUserId,
                    nickname: myNickname,
                    rawText: chatController.text,
                  );

              if (blockReason != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(blockReason),
                    backgroundColor: const Color(0xFFFF6B5B),
                  ),
                );
              } else {
                syncFromProvider();
                chatController.clear();
                scrollToBottom();
              }
            }

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.82,
              decoration: BoxDecoration(
                color: _bgDark,
                border: Border.all(
                  color: _goldBorder.withValues(alpha: 0.75),
                  width: 1.5,
                ),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  12,
                  18,
                  MediaQuery.of(ctx).viewInsets.bottom + 18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_goldBorder, _goldBright],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '대기실 참여자 프로필 & 실시간 채팅',
                          style: TextStyle(
                            color: _goldBright,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        PixelBadge(
                          label: isSocketConnected ? '소켓 연결됨' : '로컬/대기중',
                          color: isSocketConnected
                              ? PixelTheme.mint
                              : PixelTheme.gold,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 76,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: participants.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final p = participants[idx];
                          final tierAccent = resolveTierAccent(p.tier);
                          return GestureDetector(
                            onTap: () => _showParticipantProfileDialog(ctx, p),
                            child: PixelPanel(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              color: _cardDark,
                              borderColor: tierAccent,
                              child: Row(
                                children: [
                                  PixelPanel(
                                    padding: const EdgeInsets.all(5),
                                    color: _bgDark,
                                    borderColor: tierAccent,
                                    child: PixelIcon(
                                      PixelIconKind.shield,
                                      size: 24,
                                      color: tierAccent,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.nickname,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${p.tier} · 프로필 보기 >',
                                        style: TextStyle(
                                          color: tierAccent,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      height: 1,
                      color: _goldBorder.withValues(alpha: 0.35),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView.builder(
                        controller: scrollController,
                        itemCount: messages.length,
                        itemBuilder: (_, idx) {
                          final msg = messages[idx];
                          if (msg.isSystem) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: PixelPanel(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                color: _cardDark,
                                borderColor: _goldBorder,
                                child: Text(
                                  msg.text,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: _goldBright,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            );
                          }

                          final isMe = msg.senderId == myUserId;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              crossAxisAlignment: isMe
                                  ? CrossAxisAlignment.end
                                  : CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${msg.nickname} (${msg.tier})',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white70,
                                      ),
                                    ),
                                    if (!isMe) ...[
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        onTap: () => _showReportDialog(
                                          ctx,
                                          ref,
                                          msg,
                                          onAfterKick: () {
                                            syncFromProvider();
                                            scrollToBottom();
                                          },
                                        ),
                                        child: const Text(
                                          '[신고/퇴장]',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFFFF7B6B),
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 5),
                                PixelPanel(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  color: isMe
                                      ? const Color(0xFF1F382B)
                                      : _cardDark,
                                  borderColor: isMe ? _goldBright : _goldBorder,
                                  child: Text(
                                    msg.text,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: _cardDark,
                              border: Border.all(color: _goldBorder, width: 2),
                            ),
                            child: TextField(
                              controller: chatController,
                              textInputAction: TextInputAction.send,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                              onSubmitted: (_) => submitMessage(),
                              decoration: const InputDecoration(
                                hintText: '파티원에게 메시지 보내기 (비속어 자동 차단)',
                                hintStyle: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white54,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        PixelButton(
                          onPressed: submitMessage,
                          color: PixelTheme.amber,
                          borderColor: PixelTheme.ivory,
                          shadowColor: const Color(0xFF6D3B08),
                          padding: const EdgeInsets.all(10),
                          child: const PixelIcon(
                            PixelIconKind.flag,
                            size: 20,
                            color: PixelTheme.deepForest,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        chatController.dispose();
        scrollController.dispose();
      });
    });
  }

  void _showParticipantProfileDialog(
    BuildContext context,
    RaidLobbyParticipant p,
  ) {
    final upperTier = p.tier.toUpperCase();
    final tierAccent = upperTier.startsWith('PLATINUM')
        ? const Color(0xFF6EF3D6)
        : upperTier.startsWith('GOLD')
        ? const Color(0xFFE5C57B)
        : upperTier.startsWith('SILVER')
        ? const Color(0xFFBCCAD6)
        : const Color(0xFFC88A5B);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _bgDark,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: _goldBorder.withValues(alpha: 0.8),
            width: 1.5,
          ),
        ),
        title: Row(
          children: [
            PixelPanel(
              padding: const EdgeInsets.all(8),
              color: _cardDark,
              borderColor: tierAccent,
              child: PixelIcon(
                PixelIconKind.shield,
                color: tierAccent,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.nickname,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.tier,
                  style: TextStyle(
                    fontSize: 12,
                    color: tierAccent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
        content: PixelPanel(
          padding: const EdgeInsets.all(14),
          color: _cardDark,
          borderColor: _goldBorder,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '• 총 누적 주행 거리: ${p.totalDistanceKm.toStringAsFixed(1)} km',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '• 보스 레이드 토벌 성공: ${p.raidClearCount}회',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '• 착용 러닝화: ${p.mainShoe}',
                style: const TextStyle(
                  color: _goldBright,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            style: TextButton.styleFrom(
              foregroundColor: _goldBright,
              textStyle: const TextStyle(fontWeight: FontWeight.w800),
            ),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
  }

  void _showReportDialog(
    BuildContext context,
    WidgetRef ref,
    RaidChatMessageEvent msg, {
    VoidCallback? onAfterKick,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          '채팅 신고 및 퇴장 처리',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
        ),
        content: Text(
          '[${msg.nickname}] 님의 메시지("${msg.text}")를 비매너/비속어 사유로 신고하고 대기실에서 퇴장시킬까요?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () {
              ref
                  .read(raidProvider.notifier)
                  .reportAndKickParticipant(
                    targetMessage: msg,
                    reason: '비속어 및 비매너 채팅 신고',
                  );
              onAfterKick?.call();
              Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('신고 및 퇴장'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final raidState = ref.watch(raidProvider);
    final authUser = ref.watch(authProvider).user;
    final isAdmin = ref
        .read(raidProvider.notifier)
        .isAuthorizedAdmin(
          userId: authUser?.id,
          isAdminFlag: authUser?.isAdmin,
        );

    if (!_didConnectLobby) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _ensureLobbySocketConnected();
      });
    }

    ref.listen<int>(raidProvider.select((s) => s.cheatEventCount), (
      prev,
      next,
    ) {
      final message = ref.read(raidProvider).cheatWarningMessage;
      if (next > (prev ?? 0) && message != null) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
            title: const Row(
              children: [
                Icon(Icons.gpp_bad_rounded, color: Colors.red, size: 26),
                SizedBox(width: 8),
                Text('부정 주행 경고', style: TextStyle(fontWeight: FontWeight.w900)),
              ],
            ),
            content: Text(message, style: const TextStyle(height: 1.4)),
            actions: [
              FilledButton(
                onPressed: () {
                  ref.read(raidProvider.notifier).dismissCheatWarning();
                  Navigator.pop(ctx);
                },
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('확인 (공격 무효화)'),
              ),
            ],
          ),
        );
      }
    });

    ref.listen<String?>(raidProvider.select((s) => s.kickedReasonMessage), (
      prev,
      next,
    ) {
      if (next != null && next != prev) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text(
              '대기실 강제 퇴장 안내',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            content: Text(next),
            actions: [
              FilledButton(
                onPressed: () {
                  ref.read(raidProvider.notifier).dismissKickedReason();
                  ref.read(raidProvider.notifier).exitRaidBattle();
                  Navigator.pop(ctx);
                },
                child: const Text('확인'),
              ),
            ],
          ),
        );
      }
    });

    ref.listen<String?>(raidProvider.select((s) => s.toastNoticeMessage), (
      prev,
      next,
    ) {
      if (next != null && next != prev) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next),
            duration: const Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
          ),
        );
        ref.read(raidProvider.notifier).clearToastNotice();
      }
    });

    if (raidState.isInBattle && raidState.activeRoom != null) {
      return const _RaidBattleScreen();
    }

    return Scaffold(
      backgroundColor: _bgDark,
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          PixelButton(
            onPressed: () => _showLobbyChatAndParticipantsSheet(context, ref),
            color: PixelTheme.amber,
            borderColor: PixelTheme.ivory,
            shadowColor: const Color(0xFF6D3B08),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const PixelIcon(
                  PixelIconKind.chat,
                  size: 18,
                  color: PixelTheme.deepForest,
                ),
                const SizedBox(width: 8),
                Text(
                  '채팅 · 파티원 (${raidState.lobbyParticipants.length})',
                  style: const TextStyle(
                    color: PixelTheme.deepForest,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(height: 10),
            PixelButton(
              onPressed: () => _showCreateRaidDialog(context, ref),
              color: PixelTheme.fire,
              borderColor: PixelTheme.ivory,
              shadowColor: const Color(0xFF641B16),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PixelIcon(
                    PixelIconKind.sword,
                    size: 18,
                    color: PixelTheme.ivory,
                  ),
                  SizedBox(width: 6),
                  Text(
                    '레이드 개설',
                    style: TextStyle(
                      color: PixelTheme.ivory,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: _goldBorder.withValues(alpha: 0.65),
                        width: 3,
                      ),
                    ),
                    padding: const EdgeInsets.all(4),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: _goldBorder.withValues(alpha: 0.28),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      PixelButton(
                        onPressed: () => context.go('/home'),
                        padding: const EdgeInsets.all(8),
                        color: PixelTheme.darkSlate,
                        borderColor: PixelTheme.gold,
                        shadowColor: PixelTheme.deepForest,
                        child: const PixelIcon(
                          PixelIconKind.close,
                          size: 18,
                          color: PixelTheme.gold,
                        ),
                      ),
                      const Text(
                        '보스 레이드 대기실',
                        style: TextStyle(
                          color: _goldBright,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(width: 38),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 46,
                        height: 1,
                        color: _goldBorder.withValues(alpha: 0.45),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '◆  레이드 대기실  ◆',
                          style: TextStyle(
                            color: _goldBright,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        width: 46,
                        height: 1,
                        color: _goldBorder.withValues(alpha: 0.45),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (raidState.penaltyRpDelta != 0 ||
                      raidState.isMatchingRestricted) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: SizedBox(
                        width: double.infinity,
                        child: PixelPanel(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          color: const Color(0xFF2B1314),
                          borderColor: PixelTheme.fire,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '이탈 패널티: ${raidState.penaltyRpDelta} RP (${raidState.abandonCount}회)',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFFF8A80),
                                ),
                              ),
                              if (raidState.matchingRestrictionLabel != null)
                                Text(
                                  raidState.matchingRestrictionLabel!,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFFFB74D),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 125),
                      itemCount: raidState.rooms.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 14),
                      itemBuilder: (context, index) {
                        final room = raidState.rooms[index];
                        final element = _resolveBossElementByName(
                          room.bossName,
                          index,
                        );
                        return _ElementalRaidRoomCard(
                          index: index,
                          room: room,
                          element: element,
                          onTap: () async {
                            final entered = await ref
                                .read(raidProvider.notifier)
                                .enterRaidBattle(
                                  room: room,
                                  userId: authUser?.id ?? 'user_local',
                                  nickname: authUser?.nickname ?? '러너',
                                );
                            if (!entered && context.mounted) {
                              _showMatchingRestrictedDialog(
                                context,
                                ref.read(raidProvider),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ElementalRaidRoomCard extends StatelessWidget {
  final int index;
  final dynamic room;
  final _BossVisualElement element;
  final VoidCallback onTap;

  const _ElementalRaidRoomCard({
    required this.index,
    required this.room,
    required this.element,
    required this.onTap,
  });

  Color get _accentColor {
    switch (element) {
      case _BossVisualElement.fire:
        return const Color(0xFFFF6A3D);
      case _BossVisualElement.ice:
        return const Color(0xFF4CE5FF);
      case _BossVisualElement.abyss:
        return const Color(0xFFB46CFF);
    }
  }

  List<Color> get _bgGradient {
    switch (element) {
      case _BossVisualElement.fire:
        return const [Color(0xFF2D1610), Color(0xFF171110)];
      case _BossVisualElement.ice:
        return const [Color(0xFF102833), Color(0xFF0E1921)];
      case _BossVisualElement.abyss:
        return const [Color(0xFF221333), Color(0xFF120D1C)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentColor;
    final tiers = (room.participantTiers as List).cast<String>();

    return GestureDetector(
      onTap: onTap,
      child: PixelCard(
        padding: EdgeInsets.zero,
        color: _bgGradient.first,
        borderColor: accent,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _RaidCardBackdropPainter(accent: accent),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      PixelPanel(
                        padding: EdgeInsets.zero,
                        color: Colors.black.withValues(alpha: 0.35),
                        borderColor: accent,
                        highlightColor: accent,
                        shadowColor: PixelTheme.deepForest,
                        child: SizedBox(
                          width: 72,
                          height: 72,
                          child: ClipRect(
                            child: Transform.scale(
                              scale: 1.18,
                              child: Image.asset(
                                _resolveBossImageAsset(element),
                                width: 72,
                                height: 72,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => CustomPaint(
                                  painter: _RaidBossEmblemPainter(
                                    element: element,
                                    accent: accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '레이드 ${index + 1} · ${room.bossName}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                RichText(
                                  text: TextSpan(
                                    children: [
                                      const TextSpan(
                                        text: 'HP ',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      TextSpan(
                                        text:
                                            '${(room.targetHpKm as double).toStringAsFixed(1)}km',
                                        style: TextStyle(
                                          color: accent,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                PixelBadge(
                                  label: room.raidTypeLabel,
                                  color: room.raidType == 'RANDOM_AUTO_BOSS'
                                      ? PixelTheme.mint
                                      : room.raidType == 'LIMITED_PARTY'
                                      ? PixelTheme.aqua
                                      : PixelTheme.gold,
                                ),
                                PixelBadge(
                                  label: '난이도: ${room.calculatedDifficulty}',
                                  color: accent,
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${room.ruleSummaryText} (${room.durationMinutes}분 제한)',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: tiers
                              .map((tier) => _RaidTierBadge(tier: tier))
                              .toList(),
                        ),
                      ),
                      PixelButton(
                        onPressed: room.isFull == true ? null : onTap,
                        color: room.isFull == true
                            ? const Color(0xFF3A1616)
                            : PixelTheme.darkSlate,
                        borderColor: room.isFull == true
                            ? const Color(0xFFE57373)
                            : accent,
                        highlightColor: accent,
                        shadowColor: PixelTheme.deepForest,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              room.isFull == true
                                  ? '정원 마감'
                                  : '${room.remainingTimeBadgeText} · 입장',
                              style: TextStyle(
                                color: room.isFull == true
                                    ? const Color(0xFFFFCDD2)
                                    : accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(width: 4),
                            PixelIcon(
                              PixelIconKind.flag,
                              size: 14,
                              color: accent,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RaidTierBadge extends StatelessWidget {
  final String tier;

  const _RaidTierBadge({required this.tier});

  Color get _tierColor {
    if (tier.startsWith('PLATINUM')) return const Color(0xFF6EF3D6);
    if (tier.startsWith('GOLD')) return const Color(0xFFFFD15C);
    if (tier.startsWith('SILVER')) return const Color(0xFFD5E1EB);
    return const Color(0xFFCD8B5B);
  }

  @override
  Widget build(BuildContext context) {
    final color = _tierColor;
    return PixelBadge(label: tier, color: color, icon: PixelIconKind.shield);
  }
}

class _RaidBossEmblemPainter extends CustomPainter {
  final _BossVisualElement element;
  final Color accent;

  _RaidBossEmblemPainter({required this.element, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final paint = Paint()
      ..color = accent
      ..style = PaintingStyle.fill;

    if (element == _BossVisualElement.fire) {
      final flame = Path()
        ..moveTo(cx, cy - 18)
        ..quadraticBezierTo(cx + 16, cy - 6, cx + 12, cy + 12)
        ..lineTo(cx - 12, cy + 12)
        ..quadraticBezierTo(cx - 16, cy - 6, cx, cy - 18)
        ..close();
      canvas.drawPath(flame, paint);
      final eyePaint = Paint()..color = const Color(0xFF1A0D0A);
      canvas.drawCircle(Offset(cx - 4, cy - 2), 2.2, eyePaint);
      canvas.drawCircle(Offset(cx + 4, cy - 2), 2.2, eyePaint);
    } else if (element == _BossVisualElement.ice) {
      final wing = Path()
        ..moveTo(cx, cy - 15)
        ..lineTo(cx + 16, cy - 4)
        ..lineTo(cx + 7, cy + 14)
        ..lineTo(cx, cy + 7)
        ..lineTo(cx - 7, cy + 14)
        ..lineTo(cx - 16, cy - 4)
        ..close();
      canvas.drawPath(wing, paint);
    } else {
      for (final dx in [-9.0, 0.0, 9.0]) {
        final dy = dx == 0 ? -13.0 : -9.0;
        canvas.drawCircle(Offset(cx + dx, cy + dy), 4.5, paint);
        canvas.drawLine(
          Offset(cx + dx, cy + dy + 3),
          Offset(cx, cy + 14),
          Paint()
            ..color = accent
            ..strokeWidth = 3.2
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RaidBossEmblemPainter oldDelegate) =>
      oldDelegate.element != element || oldDelegate.accent != accent;
}

class _RaidCardBackdropPainter extends CustomPainter {
  final Color accent;

  _RaidCardBackdropPainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.85, -0.3),
        radius: 0.9,
        colors: [accent.withValues(alpha: 0.22), Colors.transparent],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), glowPaint);

    final ringPaint = Paint()
      ..color = accent.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final center = Offset(size.width * 0.84, size.height * 0.42);
    canvas.drawCircle(center, 42, ringPaint);
    canvas.drawCircle(center, 28, ringPaint);

    for (int i = 0; i < 8; i++) {
      final angle = (math.pi * 2 / 8) * i;
      canvas.drawLine(
        Offset(
          center.dx + math.cos(angle) * 28,
          center.dy + math.sin(angle) * 28,
        ),
        Offset(
          center.dx + math.cos(angle) * 42,
          center.dy + math.sin(angle) * 42,
        ),
        ringPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RaidCardBackdropPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

class _RaidBattleScreen extends ConsumerStatefulWidget {
  const _RaidBattleScreen();

  @override
  ConsumerState<_RaidBattleScreen> createState() => _RaidBattleScreenState();
}

class _RaidBattleScreenState extends ConsumerState<_RaidBattleScreen> {
  static const Color _bgDark = Color(0xFF0E1D16);
  static const Color _cardDark = Color(0xFF13261D);
  static const Color _goldBorder = Color(0xFFB8964E);
  static const Color _goldBright = Color(0xFFE5C57B);

  bool _victoryDialogShown = false;
  bool _failedDialogShown = false;
  bool _raidRecordedForBattle = false;

  void _recordRaidToMyPageOnce(
    RaidBattleState state, {
    required bool isDefeated,
  }) {
    if (_raidRecordedForBattle) return;
    if (state.myDistanceKm <= 0 && !isDefeated) return;
    _raidRecordedForBattle = true;

    final bossName = state.activeRoom?.bossName ?? '레이드 보스';
    final myDistanceKm = state.myDistanceKm;
    final myPaceFormatted = state.myPaceFormatted;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(mypageProvider.notifier)
          .recordRaidResult(
            bossName: bossName,
            myDistanceKm: myDistanceKm,
            durationSec: 0,
            paceText: myPaceFormatted,
            isDefeated: isDefeated,
          );
    });
  }

  void _showBossDefeatedDialog(BuildContext context, RaidBattleState state) {
    if (_victoryDialogShown || !mounted) return;
    _victoryDialogShown = true;
    _recordRaidToMyPageOnce(state, isDefeated: true);

    final bossName = state.activeRoom?.bossName ?? '레이드 보스';
    final bossAccent = _resolveBossAccentByName(bossName);
    final bossElement = _resolveBossElementByName(bossName);
    final totalPartyKm = state.rankings.fold<double>(
      0.0,
      (sum, item) => sum + item.distanceKm,
    );
    final myRankIndex = state.rankings.indexWhere((r) => r.isMe);
    final myRank = myRankIndex >= 0 ? myRankIndex + 1 : 1;
    final mvpRunner = state.currentMvp;
    final isMeMvp = mvpRunner?.isMe == true && mvpRunner!.distanceKm > 0;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: _bgDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: bossAccent, width: 1.8),
          ),
          title: const Row(
            children: [
              Icon(Icons.emoji_events_rounded, color: _goldBright, size: 26),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '보스 처치 성공!',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: _goldBright,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 108,
                height: 108,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.35),
                  border: Border.all(color: bossAccent, width: 2.2),
                  boxShadow: [
                    BoxShadow(
                      color: bossAccent.withValues(alpha: 0.45),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Transform.scale(
                    scale: 1.18,
                    child: Image.asset(
                      _resolveBossImageAsset(bossElement),
                      width: 108,
                      height: 108,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => CustomPaint(
                        painter: _RaidBossEmblemPainter(
                          element: bossElement,
                          accent: bossAccent,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '축하합니다! [$bossName] 보스를 처치했습니다!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _cardDark,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _goldBorder.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• 내 기록: ${state.myDistanceKm.toStringAsFixed(2)} km · 페이스 ${state.myPaceFormatted}',
                      style: const TextStyle(
                        color: Color(0xFFA7D469),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '• 파티 순위: ${state.rankings.length}명 중 $myRank위 (파티 총 ${totalPartyKm.toStringAsFixed(2)} km)',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (mvpRunner != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        isMeMvp
                            ? '👑 이번 레이드 MVP 달성! (${mvpRunner.distanceKm.toStringAsFixed(2)} km)'
                            : '👑 MVP: ${mvpRunner.nickname} (${mvpRunner.distanceKm.toStringAsFixed(2)} km)',
                        style: const TextStyle(
                          color: _goldBright,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                '확인을 누르면 레이드 선택 창으로 돌아갑니다.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await ref
                    .read(raidProvider.notifier)
                    .confirmBossDefeatedAndReturnToLobby();
              },
              style: FilledButton.styleFrom(
                backgroundColor: _goldBright,
                foregroundColor: const Color(0xFF14211A),
                textStyle: const TextStyle(fontWeight: FontWeight.w900),
              ),
              child: const Text('확인'),
            ),
          ],
        ),
      );
    });
  }

  void _showBossEscapedDialog(BuildContext context, RaidBattleState state) {
    if (_failedDialogShown || !mounted) return;
    _failedDialogShown = true;
    _recordRaidToMyPageOnce(state, isDefeated: false);

    final bossName = state.activeRoom?.bossName ?? '레이드 보스';
    final myRankIndex = state.rankings.indexWhere((r) => r.isMe);
    final myRank = myRankIndex >= 0 ? myRankIndex + 1 : 1;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: _bgDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0xFFFF6B5B), width: 1.8),
          ),
          title: const Row(
            children: [
              Icon(Icons.timer_off_rounded, color: Color(0xFFFF8A80), size: 26),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '보스 도주 · 토벌 실패',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFF8A80),
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '제한 시간이 종료되어 [$bossName] 보스가 도주했습니다.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _cardDark,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFFF6B5B).withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• 보스 남은 HP: ${state.bossRemainingHp.toStringAsFixed(2)} / ${state.bossMaxHp.toStringAsFixed(1)} km',
                      style: const TextStyle(
                        color: Color(0xFFFFAB91),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '• 내 기여: ${state.myDistanceKm.toStringAsFixed(2)} km · 페이스 ${state.myPaceFormatted}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '• 파티 순위: ${state.rankings.length}명 중 $myRank위 (시간 초과 종료는 이탈 패널티 없음)',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await ref
                    .read(raidProvider.notifier)
                    .confirmRaidFailedAndReturnToLobby();
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF6B5B),
                foregroundColor: Colors.white,
                textStyle: const TextStyle(fontWeight: FontWeight.w900),
              ),
              child: const Text('로비로 돌아가기'),
            ),
          ],
        ),
      );
    });
  }

  void _confirmAbandonPenalty(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _bgDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: _goldBorder.withValues(alpha: 0.8),
            width: 1.5,
          ),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Colors.deepOrange,
              size: 26,
            ),
            SizedBox(width: 8),
            Text(
              '레이드 무단 이탈 경고',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ],
        ),
        content: const Text(
          '보스 토벌이 완료되기 전에 중도 이탈하면:\n\n'
          '• 티어 포인트(-15 RP) 차감 및 30분 매칭 제한 패널티가 부과됩니다.\n'
          '• 남은 파티원들의 목표 거리가 자동 재보정됩니다.\n\n'
          '정말 이탈하시겠습니까?',
          style: TextStyle(fontSize: 13, height: 1.45, color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            style: TextButton.styleFrom(foregroundColor: _goldBright),
            child: const Text('계속 달리기'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(raidProvider.notifier).abandonRaidWithPenalty();
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('패널티 감수 및 이탈'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(raidProvider);
    final room = state.activeRoom!;
    final hpRatio = state.bossMaxHp > 0
        ? (state.bossRemainingHp / state.bossMaxHp).clamp(0.0, 1.0)
        : 0.0;
    final bossAccent = _resolveBossAccentByName(room.bossName);
    final element = _resolveBossElementByName(room.bossName);

    final isDefeated = state.isCompleted || state.bossRemainingHp <= 0.005;
    final isFailed = !isDefeated && state.isFailed;
    if (!isDefeated && !isFailed && (_victoryDialogShown || _failedDialogShown)) {
      _victoryDialogShown = false;
      _failedDialogShown = false;
      _raidRecordedForBattle = false;
    }
    if (isDefeated && !_victoryDialogShown) {
      _showBossDefeatedDialog(context, state);
    } else if (isFailed && !_failedDialogShown) {
      _showBossEscapedDialog(context, state);
    }

    return Scaffold(
      backgroundColor: _bgDark,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isDefeated) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2B2312), Color(0xFF17291E)],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _goldBright, width: 1.6),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.emoji_events_rounded,
                        color: _goldBright,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '🎉 [${room.bossName}] 보스 토벌 완료! 확인을 눌러 레이드 목록으로 돌아가세요.',
                          style: const TextStyle(
                            color: _goldBright,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (state.cheatWarningMessage != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A1315),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFFF6B5B),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.gpp_bad_rounded,
                        color: Color(0xFFFF8A80),
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          state.cheatWarningMessage!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => ref
                            .read(raidProvider.notifier)
                            .dismissCheatWarning(),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white70,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () => _confirmAbandonPenalty(context, ref),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: _cardDark,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _goldBorder.withValues(alpha: 0.55),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.exit_to_app_rounded,
                            size: 14,
                            color: Colors.white70,
                          ),
                          SizedBox(width: 4),
                          Text(
                            '중도 이탈',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE7CA83), Color(0xFFC29B4B)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFD6B263)
                              .withValues(alpha: 0.25),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: const Text(
                      'GPS 보정 · 재연결 보호 ON',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF14211A),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      final latest = ref.read(raidProvider);
                      _recordRaidToMyPageOnce(
                        latest,
                        isDefeated: latest.bossRemainingHp <= 0.005,
                      );
                      ref.read(raidProvider.notifier).finishRaidAndShowResult();
                      _showBossDefeatedDialog(context, ref.read(raidProvider));
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: _cardDark,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _goldBorder.withValues(alpha: 0.65),
                        ),
                      ),
                      child: const Text(
                        '정산 종료',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _goldBright,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  gradient: state.isUrgentTime || isFailed
                      ? const LinearGradient(
                          colors: [Color(0xFF4A1515), Color(0xFF2D0D0D)],
                        )
                      : const LinearGradient(
                          colors: [Color(0xFF1A3125), Color(0xFF12231B)],
                        ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: state.isUrgentTime || isFailed
                        ? const Color(0xFFFF6B5B)
                        : _goldBorder.withValues(alpha: 0.75),
                    width: 1.4,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      state.isUrgentTime || isFailed
                          ? Icons.warning_amber_rounded
                          : Icons.timer_rounded,
                      size: 16,
                      color: state.isUrgentTime || isFailed
                          ? const Color(0xFFFF8A80)
                          : _goldBright,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isDefeated
                          ? '토벌 완료 · 제한 시간 내 성공!'
                          : isFailed
                          ? '시간 초과 · 보스가 도주했습니다'
                          : state.isUrgentTime
                          ? '🚨 보스 도주 임박! ${state.remainingTimeFormatted}'
                          : '보스 도주까지 ${state.remainingTimeFormatted}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                        color: state.isUrgentTime || isFailed
                            ? const Color(0xFFFF8A80)
                            : _goldBright,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _cardDark,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: _goldBorder.withValues(alpha: 0.7)),
                ),
                child: Text(
                  '내 기록: ${state.myDistanceKm.toStringAsFixed(2)}km · 페이스 ${state.myPaceFormatted}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: _goldBright,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _cardDark,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _goldBorder.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  '목표 ${state.bossMaxHp.toStringAsFixed(1)}km / 남은 ${state.bossRemainingHp.toStringAsFixed(2)}km',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF152A20), Color(0xFF0E1D16)],
                  ),
                  border: Border.all(
                    color: bossAccent.withValues(alpha: 0.9),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: bossAccent.withValues(alpha: 0.35),
                      blurRadius: 18,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _RaidBossCardBackdropPainter(
                            accent: bossAccent,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                        child: Column(
                          children: [
                            Text(
                              room.bossName,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              width: 132,
                              height: 132,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withValues(alpha: 0.35),
                                border: Border.all(
                                  color: _goldBorder.withValues(alpha: 0.85),
                                  width: 2.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: bossAccent.withValues(alpha: 0.45),
                                    blurRadius: 18,
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: Transform.scale(
                                  scale: 1.18,
                                  child: Image.asset(
                                    _resolveBossImageAsset(element),
                                    width: 132,
                                    height: 132,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => CustomPaint(
                                      painter: _RaidBossEmblemPainter(
                                        element: element,
                                        accent: bossAccent,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _goldBorder.withValues(alpha: 0.7),
                                ),
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(11),
                                    child: LinearProgressIndicator(
                                      value: hpRatio,
                                      minHeight: 22,
                                      backgroundColor: Colors.black,
                                      valueColor:
                                          const AlwaysStoppedAnimation<Color>(
                                            Color(0xFFE0BD6E),
                                          ),
                                    ),
                                  ),
                                  Text(
                                    'HP ${(hpRatio * 100).toStringAsFixed(1)}%',
                                    style: const TextStyle(
                                      color: Color(0xFF14211A),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _cardDark,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _goldBorder.withValues(alpha: 0.55),
                  ),
                ),
                child: Column(
                  children: [
                    const Text(
                      '실시간 레이드 파티원 순위',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: _goldBright,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: state.isSocketConnected
                                ? const Color(0xFF69F0AE)
                                : Colors.amber,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${state.isSocketConnected ? "LIVE 동기화" : "로컬 측정"} · ${state.rankings.length}명 생존',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(state.rankings.length, (idx) {
                      final r = state.rankings[idx];
                      final isMvpLeader = idx == 0 && r.distanceKm > 0;
                      final badgeColor = idx == 0
                          ? const Color(0xFFE5C57B)
                          : idx == 1
                          ? const Color(0xFFBCCAD6)
                          : const Color(0xFFC88A5B);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: badgeColor,
                              ),
                              child: Text(
                                '${idx + 1}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF14211A),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (isMvpLeader) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF3E3012),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: _goldBright,
                                    width: 1,
                                  ),
                                ),
                                child: const Text(
                                  '👑 MVP',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    color: _goldBright,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                '${r.nickname}${r.isMe ? " (나)" : ""}',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: r.isMe
                                      ? FontWeight.w900
                                      : FontWeight.w700,
                                  color: r.isMe
                                      ? const Color(0xFFA7D469)
                                      : Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '(${r.distanceKm.toStringAsFixed(2)} km · ${r.pace})',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _cardDark,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _goldBorder.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  children: [
                    const Text(
                      '전투 로그',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _goldBright,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...state.combatLogs.reversed
                        .take(4)
                        .map(
                          (log) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              log,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RaidBossCardBackdropPainter extends CustomPainter {
  final Color accent;

  _RaidBossCardBackdropPainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.1),
        radius: 0.85,
        colors: [accent.withValues(alpha: 0.22), Colors.transparent],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), glowPaint);

    final ringPaint = Paint()
      ..color = accent.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final center = Offset(size.width * 0.5, size.height * 0.45);
    canvas.drawCircle(center, 84, ringPaint);
    canvas.drawCircle(center, 68, ringPaint);

    for (int i = 0; i < 8; i++) {
      final angle = (math.pi * 2 / 8) * i;
      canvas.drawLine(
        Offset(
          center.dx + math.cos(angle) * 68,
          center.dy + math.sin(angle) * 68,
        ),
        Offset(
          center.dx + math.cos(angle) * 84,
          center.dy + math.sin(angle) * 84,
        ),
        ringPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RaidBossCardBackdropPainter oldDelegate) =>
      oldDelegate.accent != accent;
}
