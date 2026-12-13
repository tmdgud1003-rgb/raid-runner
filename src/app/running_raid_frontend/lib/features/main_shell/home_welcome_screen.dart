import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../auth/providers/auth_provider.dart';
import '../mypage/providers/mypage_provider.dart';
import '../running/services/running_tracker_service.dart';
import '../../core/theme/pixel_theme.dart';
import '../../core/widgets/pixel_ui.dart';

final hasShownInitialAttendanceProvider = StateProvider<bool>((ref) => false);

class HomeWelcomeScreen extends ConsumerStatefulWidget {
  const HomeWelcomeScreen({super.key});

  @override
  ConsumerState<HomeWelcomeScreen> createState() => _HomeWelcomeScreenState();
}

class _HomeWelcomeScreenState extends ConsumerState<HomeWelcomeScreen>
    with SingleTickerProviderStateMixin {
  bool _autoCheckedDone = false;
  bool _showRunnerLocationPanel = true;
  late bool _showCalendarOverlay;
  bool _isMenuOpen = false;
  bool _hasCenteredOnce = false;
  bool _hasLivePosition = false;
  bool _mapReady = false;
  Offset? _runnerScreenOffset;

  late DateTime _now;
  Timer? _clockTimer;
  late final AnimationController _menuAnimController;

  GoogleMapController? _mapController;
  StreamSubscription<Position>? _locationSub;
  StreamSubscription<TrackingSnapshot>? _trackerSub;
  final RunningTrackerService _trackerService = RunningTrackerService();

  double _currentBearing = 25.0;
  BitmapDescriptor? _runnerCharacterIcon;

  static const LatLng _fallbackRunnerPosition = LatLng(35.1456, 129.0072);
  LatLng _runnerPosition = _fallbackRunnerPosition;

  static const CameraPosition _initialCamera = CameraPosition(
    target: _fallbackRunnerPosition,
    zoom: 17.2,
    tilt: 45.0,
    bearing: 25.0,
  );

  Set<Circle> _buildCircles() {
    return {
      Circle(
        circleId: const CircleId('runner_radar_outer'),
        center: _runnerPosition,
        radius: 48,
        fillColor: Colors.white.withValues(alpha: 0.10),
        strokeColor: Colors.white.withValues(alpha: 0.75),
        strokeWidth: 2,
      ),
    };
  }

  Set<Marker> _buildMarkers() {
    return {
      if (_runnerCharacterIcon != null)
        Marker(
          markerId: const MarkerId('my_runner_marker'),
          position: _runnerPosition,
          anchor: const Offset(0.5, 1),
          rotation: _currentBearing,
          icon: _runnerCharacterIcon!,
        ),
    };
  }

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _menuAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _initCustomMapMarkers();
    _startLiveLocationTracking();

    final alreadyShown = ref.read(hasShownInitialAttendanceProvider);
    _showCalendarOverlay = !alreadyShown;

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!alreadyShown) {
        ref.read(hasShownInitialAttendanceProvider.notifier).state = true;
      }
      _runAutoCheckIn();
    });
  }

  void _toggleMenu() {
    setState(() {
      _isMenuOpen = !_isMenuOpen;
      if (_isMenuOpen) {
        _menuAnimController.forward();
      } else {
        _menuAnimController.reverse();
      }
    });
  }

  void _closeMenu() {
    if (!_isMenuOpen) return;
    setState(() {
      _isMenuOpen = false;
    });
    _menuAnimController.reverse();
  }

  Future<void> _startLiveLocationTracking() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      try {
        final currentPos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 5),
          ),
        );
        _updateRunnerCoordinate(
          LatLng(currentPos.latitude, currentPos.longitude),
          heading: currentPos.heading,
          moveCameraIfFirst: true,
        );
      } catch (_) {}

      _locationSub?.cancel();
      _locationSub =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 3,
            ),
          ).listen((Position pos) {
            _updateRunnerCoordinate(
              LatLng(pos.latitude, pos.longitude),
              heading: pos.heading,
              moveCameraIfFirst: true,
            );
          });

      _trackerSub?.cancel();
      _trackerSub = _trackerService.snapshotStream.listen((snap) {
        if (snap.latitude != null && snap.longitude != null) {
          _updateRunnerCoordinate(
            LatLng(snap.latitude!, snap.longitude!),
            moveCameraIfFirst: true,
          );
        }
      });
    } catch (_) {}
  }

  void _updateRunnerCoordinate(
    LatLng nextPos, {
    double? heading,
    bool moveCameraIfFirst = false,
  }) {
    if (!mounted) return;
    setState(() {
      _runnerPosition = nextPos;
      _hasLivePosition = true;
      if (heading != null && heading >= 0) {
        _currentBearing = heading;
      }
    });
    if (_mapController != null && _mapReady) {
      _refreshRunnerScreenOffset();
    }

    if (moveCameraIfFirst && !_hasCenteredOnce && _mapController != null) {
      _hasCenteredOnce = true;
      _mapController!.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: _runnerPosition,
            zoom: 17.2,
            tilt: 45.0,
            bearing: _currentBearing,
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _menuAnimController.dispose();
    _locationSub?.cancel();
    _trackerSub?.cancel();
    _trackerService.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _initCustomMapMarkers() async {
    final runnerImage = await rootBundle.load(
      'assets/images/runner_character.png',
    );

    if (!mounted) return;
    setState(() {
      _runnerCharacterIcon = BitmapDescriptor.bytes(
        runnerImage.buffer.asUint8List(),
        width: 64,
        height: 70,
      );
    });
  }

  Future<void> _refreshRunnerScreenOffset() async {
    final controller = _mapController;
    if (controller == null || !_mapReady || !mounted) return;
    final position = _runnerPosition;
    try {
      final coordinate = await controller.getScreenCoordinate(position);
      if (!mounted ||
          controller != _mapController ||
          position != _runnerPosition) {
        return;
      }
      final pixelRatio = kIsWeb ? 1.0 : MediaQuery.devicePixelRatioOf(context);
      final nextOffset = Offset(
        coordinate.x / pixelRatio,
        coordinate.y / pixelRatio,
      );
      if (nextOffset != _runnerScreenOffset) {
        setState(() => _runnerScreenOffset = nextOffset);
      }
    } on PlatformException catch (error) {
      debugPrint('Runner map position is unavailable: $error');
    }
  }

  void _centerOnGps() {
    final controller = _mapController;
    if (controller == null) return;
    if (!_hasLivePosition) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('GPS 위치를 확인하고 있습니다.')));
      return;
    }
    controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: _runnerPosition,
          zoom: 17.2,
          tilt: 45,
          bearing: _currentBearing,
        ),
      ),
    );
  }

  void _resetMapBearing() {
    final controller = _mapController;
    if (controller == null) return;
    setState(() => _currentBearing = 0);
    controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: _runnerPosition,
          zoom: 17.2,
          tilt: 45,
          bearing: 0,
        ),
      ),
    );
  }

  Future<void> _runAutoCheckIn() async {
    if (_autoCheckedDone) return;
    final summary = ref.read(mypageProvider).value;
    if (summary != null && !summary.isCheckedInToday) {
      _autoCheckedDone = true;
      ref.read(mypageProvider.notifier).checkIn();
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('오늘의 자동 출석이 완료되었습니다!'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _navigateTo(String route) {
    _menuAnimController.reset();
    setState(() {
      _isMenuOpen = false;
      _showCalendarOverlay = false;
    });
    context.go(route);
  }

  Widget _buildAnimatedSideAction({
    required Interval interval,
    required Offset closedOffset,
    required Widget child,
  }) {
    final curved = CurvedAnimation(
      parent: _menuAnimController,
      curve: interval,
      reverseCurve: Curves.easeInCubic,
    );

    return AnimatedBuilder(
      animation: curved,
      builder: (context, _) {
        final t = curved.value;
        if (t <= 0.001 && !_isMenuOpen) {
          return const SizedBox.shrink();
        }
        return IgnorePointer(
          ignoring: !_isMenuOpen || t < 0.5,
          child: Transform.translate(
            offset: Offset(
              closedOffset.dx * (1.0 - t),
              closedOffset.dy * (1.0 - t),
            ),
            child: Transform.scale(
              scale: 0.45 + 0.55 * t,
              child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopLeftHud(String dateText) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PixelFrame(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          child: Text(
            dateText,
            style: PixelTheme.numericStyle.copyWith(
              color: PixelTheme.ivory,
              fontSize: 11,
            ),
          ),
        ),
        const SizedBox(height: 5),
        SizedBox(
          width: 44,
          height: 44,
          child: PixelFrameButton(
            onPressed: () => setState(() => _showCalendarOverlay = true),
            padding: const EdgeInsets.all(7),
            child: const PixelIcon(
              PixelIconKind.calendar,
              size: 22,
              color: PixelTheme.mapGoldBorder,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopRightHud(String timeText) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        PixelFrame(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: Text(
            timeText,
            style: PixelTheme.numericStyle.copyWith(
              color: PixelTheme.ivory,
              fontSize: 11,
            ),
          ),
        ),
        const SizedBox(height: 4),
        PixelFrame(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PixelIcon(
                PixelIconKind.sun,
                size: 14,
                color: PixelTheme.gold,
              ),
              const SizedBox(width: 2),
              const PixelIcon(
                PixelIconKind.cloud,
                size: 15,
                color: PixelTheme.ivory,
              ),
              const SizedBox(width: 4),
              Text(
                '14°C',
                style: PixelTheme.numericStyle.copyWith(
                  color: PixelTheme.ivory,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 42,
          height: 42,
          child: PixelFrameButton(
            onPressed: _resetMapBearing,
            padding: const EdgeInsets.all(7),
            child: const PixelIcon(
              PixelIconKind.compass,
              size: 20,
              color: PixelTheme.mapGoldBorder,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomMenu() {
    return SizedBox(
      width: 194,
      height: 56,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 2,
            child: _buildAnimatedSideAction(
              interval: const Interval(0, 1, curve: Curves.easeOutBack),
              closedOffset: const Offset(68, 0),
              child: PointerInterceptor(
                child: SizedBox(
                  width: 62,
                  height: 52,
                  child: PixelFrameButton(
                    onPressed: () => _navigateTo('/raid'),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        PixelIcon(
                          PixelIconKind.fire,
                          size: 15,
                          color: PixelTheme.fire,
                        ),
                        SizedBox(width: 3),
                        Text(
                          '레이드',
                          style: TextStyle(
                            color: PixelTheme.ivory,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 71,
            top: 0,
            child: PointerInterceptor(
              child: SizedBox(
                width: 52,
                height: 52,
                child: PixelFrameButton(
                  onPressed: _toggleMenu,
                  padding: const EdgeInsets.all(8),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: PixelIcon(
                      _isMenuOpen ? PixelIconKind.close : PixelIconKind.menu,
                      key: ValueKey(_isMenuOpen),
                      size: 22,
                      color: PixelTheme.mapGoldBorder,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 2,
            child: _buildAnimatedSideAction(
              interval: const Interval(0, 1, curve: Curves.easeOutBack),
              closedOffset: const Offset(-68, 0),
              child: PointerInterceptor(
                child: SizedBox(
                  width: 62,
                  height: 52,
                  child: PixelFrameButton(
                    onPressed: () => _navigateTo('/running'),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        PixelIcon(
                          PixelIconKind.runner,
                          size: 15,
                          color: PixelTheme.mint,
                        ),
                        SizedBox(width: 3),
                        Text(
                          '러닝',
                          style: TextStyle(
                            color: PixelTheme.ivory,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRunnerLocationBubble(BuildContext context, Size screenSize) {
    final offset = _runnerScreenOffset!;
    const bubbleWidth = 238.0;
    final left = (offset.dx - bubbleWidth / 2)
        .clamp(8.0, math.max(8.0, screenSize.width - bubbleWidth - 8))
        .toDouble();
    final minTop = MediaQuery.paddingOf(context).top + 96;
    final maxTop = math.max(minTop, screenSize.height - 155);
    final top = (offset.dy - 124).clamp(minTop, maxTop).toDouble();

    return Positioned(
      left: left,
      top: top,
      child: PointerInterceptor(
        child: SizedBox(
          width: bubbleWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PixelFrame(
                padding: const EdgeInsets.all(7),
                color: const Color(0xFFF4E8D1),
                innerBorderColor: const Color(0xFF704724),
                outerBorderColor: const Color(0xFF2A1A10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const PixelIcon(
                          PixelIconKind.runner,
                          size: 16,
                          color: Color(0xFF4A321E),
                        ),
                        const SizedBox(width: 4),
                        const Expanded(
                          child: Text(
                            '내 위치 (탐색 중)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color(0xFF4A321E),
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        PixelFrameButton(
                          onPressed: () =>
                              setState(() => _showRunnerLocationPanel = false),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          color: const Color(0xFFF4E8D1),
                          innerBorderColor: const Color(0xFF704724),
                          outerBorderColor: const Color(0xFF2A1A10),
                          child: const Text(
                            '[X]',
                            style: TextStyle(
                              color: Color(0xFF4A321E),
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
              const CustomPaint(
                size: Size(18, 11),
                painter: _PixelSpeechTailPainter(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncSummary = ref.watch(mypageProvider);
    final authUser = ref.watch(authProvider).user;

    asyncSummary.whenData((data) {
      if (!data.isCheckedInToday && !_autoCheckedDone) {
        Future.microtask(_runAutoCheckIn);
      }
    });

    final summary = asyncSummary.value;
    final tier = (summary?.tier ?? 'BRONZE').split(RegExp(r'\s+')).first;
    final streak = summary?.attendanceStreak ?? 1;

    final dateText = DateFormat('yyyy/MM/dd').format(_now);
    final timeText = DateFormat('HH:mm:ss').format(_now);

    return Scaffold(
      backgroundColor: PixelTheme.deepForest,
      body: Stack(
        children: [
          // Pixel-styled vector map.
          Positioned.fill(
            child: PixelMapViewport(
              child: GoogleMap(
                initialCameraPosition: _initialCamera,
                mapType: MapType.normal,
                style: PixelTheme.mapStyle,
                buildingsEnabled: true,
                fortyFiveDegreeImageryEnabled: true,
                circles: _buildCircles(),
                markers: _buildMarkers(),
                myLocationEnabled: false,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                compassEnabled: false,
                mapToolbarEnabled: false,
                onMapCreated: (controller) {
                  _mapController = controller;
                  _mapReady = false;
                  if (_runnerPosition != _fallbackRunnerPosition &&
                      !_hasCenteredOnce) {
                    _hasCenteredOnce = true;
                    controller.animateCamera(
                      CameraUpdate.newLatLng(_runnerPosition),
                    );
                  }
                },
                onCameraIdle: () {
                  _mapReady = true;
                  _refreshRunnerScreenOffset();
                },
              ),
            ),
          ),

          if (_showRunnerLocationPanel && _runnerScreenOffset != null)
            _buildRunnerLocationBubble(context, MediaQuery.sizeOf(context)),

          if (_isMenuOpen)
            Positioned.fill(
              child: PointerInterceptor(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _closeMenu,
                  child: Container(color: Colors.black.withValues(alpha: 0.42)),
                ),
              ),
            ),

          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final medalSize = constraints.maxWidth < 360 ? 88.0 : 100.0;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      top: 8,
                      left: 8,
                      child: PointerInterceptor(
                        child: _buildTopLeftHud(dateText),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: PointerInterceptor(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _navigateTo('/mypage'),
                            child: _BronzeMedal(
                              size: medalSize,
                              tier: tier,
                              nickname: authUser?.nickname ?? '러너',
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: PointerInterceptor(
                        child: _buildTopRightHud(timeText),
                      ),
                    ),
                    Positioned(
                      left: 6,
                      bottom: 8,
                      child: PointerInterceptor(
                        child: _PixelAvatarButton(
                          onPressed: () => _navigateTo('/mypage'),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 8,
                      child: Center(child: _buildBottomMenu()),
                    ),
                    Positioned(
                      right: 6,
                      bottom: 12,
                      child: PointerInterceptor(
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: PixelFrameButton(
                            onPressed: _centerOnGps,
                            padding: const EdgeInsets.all(7),
                            child: const PixelIcon(
                              PixelIconKind.target,
                              size: 22,
                              color: PixelTheme.mapGoldBorder,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // [오버레이 레이어 2] 자동출석 달력
          if (_showCalendarOverlay)
            Positioned.fill(
              child: PointerInterceptor(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.58),
                  child: SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 10, right: 8),
                              child: PixelFrame(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  10,
                                  10,
                                  12,
                                ),
                                color: PixelTheme.mapSlateGreen,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(right: 22),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              '${_now.year}년 ${_now.month}월 출석부',
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 16.5,
                                                fontWeight: FontWeight.w900,
                                                color: Color(0xFFF6E7C1),
                                                letterSpacing: 0.2,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          PixelFrame(
                                            padding: const EdgeInsets.all(4),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const PixelIcon(
                                                  PixelIconKind.fire,
                                                  size: 12,
                                                  color: PixelTheme.gold,
                                                ),
                                                const SizedBox(width: 3),
                                                Text(
                                                  '연속 $streak일째',
                                                  style: const TextStyle(
                                                    color: PixelTheme.ivory,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    const Row(
                                      children: [
                                        _WeekdayLabel('일', isSunday: true),
                                        _WeekdayLabel('월'),
                                        _WeekdayLabel('화'),
                                        _WeekdayLabel('수'),
                                        _WeekdayLabel('목'),
                                        _WeekdayLabel('금'),
                                        _WeekdayLabel('토', isSaturday: true),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    _MiniAttendanceCalendar(
                                      year: _now.year,
                                      month: _now.month,
                                      today: _now.day,
                                      streak: streak,
                                    ),
                                    const SizedBox(height: 8),
                                    PixelFrame(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        '${authUser?.nickname ?? '러너'}님, 오늘 자동 출석이 완료되었습니다!',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: PixelTheme.ivory,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: PixelFrameButton(
                                onPressed: () => setState(
                                  () => _showCalendarOverlay = false,
                                ),
                                padding: const EdgeInsets.all(6),
                                child: const PixelIcon(
                                  PixelIconKind.close,
                                  size: 18,
                                  color: PixelTheme.mapGoldBorder,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BronzeMedal extends StatelessWidget {
  final double size;
  final String tier;
  final String nickname;

  const _BronzeMedal({
    required this.size,
    required this.tier,
    required this.nickname,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x99C89D54),
              blurRadius: 16,
              spreadRadius: 1,
            ),
          ],
        ),
        child: CustomPaint(
          painter: const _BronzeMedalPainter(),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PixelIcon(
                  PixelIconKind.shield,
                  size: size * 0.23,
                  color: PixelTheme.tierColor(tier),
                ),
                const SizedBox(height: 2),
                Text(
                  tier,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PixelTheme.numericStyle.copyWith(
                    color: const Color(0xFFFFE4A4),
                    fontSize: size * 0.105,
                    shadows: const [
                      Shadow(color: Color(0xFF4A2814), offset: Offset(1, 1)),
                    ],
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  nickname.isEmpty ? '러너' : nickname,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: PixelTheme.ivory,
                    fontSize: size * 0.09,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BronzeMedalPainter extends CustomPainter {
  const _BronzeMedalPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final center = bounds.center;
    final radius = size.shortestSide / 2 - 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.5),
          colors: [Color(0xFFF9D796), Color(0xFFCD7F32), Color(0xFF87451F)],
          stops: [0, 0.58, 1],
        ).createShader(bounds),
    );
    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..color = const Color(0xFF1E160D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    canvas.drawCircle(
      center,
      radius - 4,
      Paint()
        ..color = const Color(0xFFE7B85E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final pixelHighlight = Paint()..color = const Color(0xFFFFE7AC);
    canvas.drawRect(
      Rect.fromLTWH(center.dx - 18, center.dy - radius + 10, 9, 3),
      pixelHighlight,
    );
    canvas.drawRect(
      Rect.fromLTWH(center.dx - 21, center.dy - radius + 13, 3, 5),
      pixelHighlight,
    );
    canvas.drawRect(
      Rect.fromLTWH(center.dx + 12, center.dy + radius - 11, 8, 3),
      Paint()..color = const Color(0xFF6D371C),
    );
  }

  @override
  bool shouldRepaint(covariant _BronzeMedalPainter oldDelegate) => false;
}

class _PixelAvatarButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _PixelAvatarButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: SizedBox(
        width: 52,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFF4D487), Color(0xFF8F5A24)],
                ),
                border: Border.all(color: PixelTheme.mapDarkBorder, width: 2),
                boxShadow: const [
                  BoxShadow(color: Color(0xAA1E160D), offset: Offset(2, 3)),
                ],
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/images/runner_avatar.png',
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.none,
                  errorBuilder: (context, error, stackTrace) =>
                      const ColoredBox(
                        color: PixelTheme.mapSlateGreen,
                        child: PixelIcon(
                          PixelIconKind.user,
                          size: 28,
                          color: PixelTheme.ivory,
                        ),
                      ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'MY',
              style: TextStyle(
                color: PixelTheme.ivory,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                shadows: [
                  Shadow(color: PixelTheme.mapDarkBorder, offset: Offset(1, 1)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PixelSpeechTailPainter extends CustomPainter {
  const _PixelSpeechTailPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFF4E8D1));
    final border = Paint()
      ..color = const Color(0xFF2A1A10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.miter;
    canvas.drawLine(Offset.zero, Offset(size.width / 2, size.height), border);
    canvas.drawLine(
      Offset(size.width / 2, size.height),
      Offset(size.width, 0),
      border,
    );
  }

  @override
  bool shouldRepaint(covariant _PixelSpeechTailPainter oldDelegate) => false;
}

class _WeekdayLabel extends StatelessWidget {
  final String label;
  final bool isSunday;
  final bool isSaturday;

  const _WeekdayLabel(
    this.label, {
    this.isSunday = false,
    this.isSaturday = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSunday
        ? const Color(0xFFE57373)
        : isSaturday
        ? const Color(0xFF64B5F6)
        : const Color(0xFFC7B994);

    return Expanded(
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _MiniAttendanceCalendar extends StatelessWidget {
  final int year;
  final int month;
  final int today;
  final int streak;

  const _MiniAttendanceCalendar({
    required this.year,
    required this.month,
    required this.today,
    required this.streak,
  });

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateUtils.getDaysInMonth(year, month);
    final firstWeekdayOffset = DateTime(year, month, 1).weekday % 7;
    final startStreakDay = (today - streak + 1).clamp(1, today);
    final rowCount = ((firstWeekdayOffset + daysInMonth) / 7).ceil();

    return LayoutBuilder(
      builder: (context, constraints) {
        const double crossSpacing = 0.5;
        const double mainSpacing = 4.0;
        final double slotWidth = (constraints.maxWidth - crossSpacing * 6) / 7;
        final double circleSize = (slotWidth * 1.0).clamp(40.0, 68.0);

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: mainSpacing,
            crossAxisSpacing: crossSpacing,
            childAspectRatio: 1.0,
          ),
          itemCount: rowCount * 7,
          itemBuilder: (context, index) {
            final day = index - firstWeekdayOffset + 1;
            if (day < 1 || day > daysInMonth) {
              return const SizedBox.shrink();
            }

            final isChecked = day >= startStreakDay && day <= today;
            final isToday = day == today;
            final isMissedPastDay = day < startStreakDay && day < today;

            Color fillColor;
            Color borderColor;
            double borderWidth;
            Color textColor;

            if (isChecked) {
              fillColor = const Color(0xFF1D472E);
              borderColor = isToday
                  ? const Color(0xFFFFA726)
                  : const Color(0xFFD4A44A);
              borderWidth = isToday ? 2.4 : 2.0;
              textColor = isToday
                  ? const Color(0xFFFFE082)
                  : const Color(0xFFF7FAF6);
            } else if (isMissedPastDay) {
              fillColor = const Color(0xFF2B1A1D);
              borderColor = const Color(0xFFB85450);
              borderWidth = 1.9;
              textColor = const Color(0xFFECA8A4);
            } else {
              fillColor = const Color(0xFF202A24);
              borderColor = const Color(0xFF3E4F45);
              borderWidth = 1.25;
              textColor = const Color(0xFFB2C2B8);
            }

            return Center(
              child: SizedBox(
                width: circleSize,
                height: circleSize,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: PixelFrame(
                        color: fillColor,
                        innerBorderColor: borderColor,
                        outerBorderColor: PixelTheme.mapDarkBorder,
                        borderWidth: borderWidth,
                        padding: EdgeInsets.zero,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Text(
                              '$day',
                              style: PixelTheme.numericStyle.copyWith(
                                fontSize: 15,
                                fontWeight: isChecked || isMissedPastDay
                                    ? FontWeight.w800
                                    : FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            if (isChecked)
                              const Positioned(
                                bottom: 5,
                                child: PixelIcon(
                                  PixelIconKind.check,
                                  size: 8,
                                  color: PixelTheme.gold,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (isToday)
                      Positioned(
                        right: -1,
                        top: -1,
                        child: PixelFrame(
                          color: PixelTheme.mapSlateGreen,
                          innerBorderColor: PixelTheme.gold,
                          outerBorderColor: PixelTheme.mapDarkBorder,
                          borderWidth: 1.5,
                          padding: const EdgeInsets.all(1),
                          child: const Text(
                            '★',
                            style: TextStyle(
                              color: PixelTheme.gold,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
