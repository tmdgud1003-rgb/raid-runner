import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../mypage/providers/mypage_provider.dart';
import '../../mypage/repositories/mypage_repository.dart';
import '../../../core/theme/pixel_theme.dart';
import '../../../core/widgets/pixel_ui.dart';
import '../services/pending_run_sync_service.dart';
import '../services/running_tracker_service.dart';

enum _RunPhase { idle, running, paused, finished }

class RunningScreen extends ConsumerStatefulWidget {
  const RunningScreen({super.key});

  @override
  ConsumerState<RunningScreen> createState() => _RunningScreenState();
}

class _RunningScreenState extends ConsumerState<RunningScreen> {
  static const double _checkpointIntervalKm = 1.0;

  // GPS 필터 상수
  static const double _minStepMeters = 1.5;
  static const double _maxJumpMeters = 80.0;
  static const double _maxReasonableSpeedKmh = 32.0;
  static const double _liveCameraZoom = 16.2;
  static const double _idleCameraZoom = 16.2;

  static const double _maxIdleAccuracyMeters = kIsWeb ? 250.0 : 50.0;
  static const double _maxRunningAccuracyMeters = kIsWeb ? 250.0 : 30.0;

  LocationSettings _buildActiveRunLocationSettings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
        intervalDuration: const Duration(seconds: 2),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'RUN RAID 개인 러닝 기록 중',
          notificationText: '백그라운드에서 실시간 GPS 경로와 거리를 측정하고 있습니다.',
          enableWakeLock: true,
        ),
      );
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.fitness,
        distanceFilter: 2,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 2,
    );
  }

  String? _gpsStatusMessage;
  bool _isStartingRun = false;
  DateTime? _lastGpsFixAt;
  DateTime? _lastAcceptedPointTime;
  DateTime? _lastCameraMoveTime;
  LatLng? _lastCameraTarget;
  bool _soloRunRecorded = false;

  GoogleMapController? _idleMapController;
  GoogleMapController? _liveMapController;
  GoogleMapController? _finishedMapController;
  final RunningTrackerService _trackerService = RunningTrackerService();

  _RunPhase _phase = _RunPhase.idle;
  Timer? _clockTimer;
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<Position>? _idlePositionSub;
  StreamSubscription<TrackingSnapshot>? _trackerSub;

  BitmapDescriptor? _runnerMapIcon;
  BitmapDescriptor? _startMapIcon;

  int _elapsedSeconds = 0;
  double _distanceMeters = 0.0;
  double _elevationGainMeters = 0.0;
  double? _lastAltitude;
  LatLng? _lastPosition;
  LatLng? _myCurrentLocation;
  double _currentBearing = 0.0;

  int _bpm = 0;
  int _cadence = 0;
  String _runTitle = '개인 러닝';

  final List<LatLng> _recordedRoute = [];
  // 기본 Fallback 좌표 (부산 덕천동 인근)
  static const LatLng _initialCenter = LatLng(35.2105, 129.0086);

  @override
  void initState() {
    super.initState();
    _initRunnerMapIcon();
    _gpsStatusMessage = '현재 위치를 확인하고 있어요...';
    _startIdleLocationPreview(requestPermission: true);
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _positionSub?.cancel();
    _idlePositionSub?.cancel();
    _trackerSub?.cancel();
    _trackerService.dispose();
    _idleMapController?.dispose();
    _liveMapController?.dispose();
    _finishedMapController?.dispose();
    super.dispose();
  }

  Future<bool> _ensureLocationPermissionAndService({
    required bool updateMessage,
    bool requestPermission = true,
  }) async {
    try {
      if (kIsWeb) {
        final uri = Uri.base;
        final isLocalhost = const {
          'localhost',
          '127.0.0.1',
          '::1',
        }.contains(uri.host);
        if (uri.scheme != 'https' && !isLocalhost) {
          if (mounted && updateMessage) {
            setState(() {
              _gpsStatusMessage =
                  'iPhone Safari에서 GPS를 사용하려면 HTTPS 주소로 접속해 주세요';
            });
          }
          return false;
        }
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled()
          .timeout(const Duration(seconds: 5));
      if (!serviceEnabled) {
        if (mounted && updateMessage) {
          setState(() {
            _gpsStatusMessage = '위치 서비스가 꺼져 있어요. GPS를 켜주세요';
          });
        }
        return false;
      }

      var permission = await Geolocator.checkPermission().timeout(
        const Duration(seconds: 5),
      );
      if (permission == LocationPermission.denied && requestPermission) {
        permission = await Geolocator.requestPermission().timeout(
          const Duration(seconds: 10),
        );
      }
      if (permission == LocationPermission.denied) {
        if (mounted && updateMessage) {
          setState(() {
            _gpsStatusMessage = requestPermission
                ? '위치 권한이 거부되었어요. Safari 사이트 설정에서 위치를 허용해 주세요'
                : '내 위치 버튼을 눌러 GPS 권한을 허용해 주세요';
          });
        }
        return false;
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted && updateMessage) {
          setState(() {
            _gpsStatusMessage = '설정에서 위치 권한을 허용해 주세요';
          });
        }
        return false;
      }
      return true;
    } catch (error) {
      debugPrint('Could not verify GPS permission or service: $error');
      if (mounted && updateMessage) {
        setState(() {
          _gpsStatusMessage = 'GPS 확인에 응답이 없어요. HTTPS 연결과 브라우저 위치 권한을 확인해 주세요.';
        });
      }
      return false;
    }
  }

  Future<void> _moveIdleCameraTo(LatLng target) async {
    final controller = _idleMapController;
    if (controller == null) return;
    try {
      await controller.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: target,
            zoom: _idleCameraZoom,
            tilt: 30.0,
            bearing: 0.0,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> _moveLiveCameraTo(
    LatLng target, {
    double? bearing,
    bool force = false,
  }) async {
    final controller = _liveMapController;
    if (controller == null) return;

    final now = DateTime.now();
    if (!force && _lastCameraMoveTime != null) {
      final elapsedMs = now.difference(_lastCameraMoveTime!).inMilliseconds;
      if (elapsedMs < 900) return;
    }

    if (!force && _lastCameraTarget != null) {
      final movedFromCam = Geolocator.distanceBetween(
        _lastCameraTarget!.latitude,
        _lastCameraTarget!.longitude,
        target.latitude,
        target.longitude,
      );
      if (movedFromCam < 3.0) return;
    }

    _lastCameraMoveTime = now;
    _lastCameraTarget = target;

    try {
      await controller.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: target,
            zoom: _liveCameraZoom,
            tilt: 30.0,
            bearing: bearing ?? _currentBearing,
          ),
        ),
      );
    } catch (_) {}
  }

  double _tryAppendGpsPoint(LatLng point, {double? bearing}) {
    if (bearing != null && bearing >= 0) {
      _currentBearing = bearing;
    } else if (_myCurrentLocation != null) {
      final moved = Geolocator.distanceBetween(
        _myCurrentLocation!.latitude,
        _myCurrentLocation!.longitude,
        point.latitude,
        point.longitude,
      );
      if (moved >= 1.0) {
        _currentBearing = _calculateBearing(_myCurrentLocation!, point);
      }
    }

    _myCurrentLocation = point;
    _lastPosition = point;

    if (_recordedRoute.isEmpty) {
      _recordedRoute.add(point);
      _lastAcceptedPointTime = DateTime.now();
      _moveLiveCameraTo(point, bearing: _currentBearing, force: true);
      return 0.0;
    }

    final last = _recordedRoute.last;
    final distMeters = Geolocator.distanceBetween(
      last.latitude,
      last.longitude,
      point.latitude,
      point.longitude,
    );

    if (distMeters < _minStepMeters || distMeters > _maxJumpMeters) {
      _moveLiveCameraTo(point, bearing: _currentBearing);
      return 0.0;
    }

    final now = DateTime.now();
    final dtSec = _lastAcceptedPointTime != null
        ? (now.difference(_lastAcceptedPointTime!).inMilliseconds / 1000.0)
              .clamp(0.5, 60.0)
        : 1.0;
    final speedKmh = (distMeters / 1000.0) / (dtSec / 3600.0);

    if (speedKmh > _maxReasonableSpeedKmh) {
      return 0.0;
    }

    _recordedRoute.add(point);
    _lastAcceptedPointTime = now;
    _moveLiveCameraTo(point, bearing: _currentBearing);
    return distMeters;
  }

  double _calculateBearing(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180.0;
    final lat2 = to.latitude * math.pi / 180.0;
    final dLng = (to.longitude - from.longitude) * math.pi / 180.0;

    final y = math.sin(dLng) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    final deg = (math.atan2(y, x) * 180.0 / math.pi + 360.0) % 360.0;
    return deg;
  }

  Future<void> _startIdleLocationPreview({
    bool requestPermission = false,
  }) async {
    if (mounted && requestPermission && _phase == _RunPhase.idle) {
      setState(() {
        _gpsStatusMessage = '현재 위치를 확인하고 있어요...';
      });
    }
    await _idlePositionSub?.cancel();

    try {
      final ok = await _ensureLocationPermissionAndService(
        updateMessage: true,
        requestPermission: requestPermission,
      );
      if (!ok || !mounted || _phase != _RunPhase.idle) return;

      try {
        final lastKnown = await Geolocator.getLastKnownPosition().timeout(
          const Duration(seconds: 3),
        );
        if (lastKnown != null && mounted && _phase == _RunPhase.idle) {
          final latLng = LatLng(lastKnown.latitude, lastKnown.longitude);
          setState(() {
            _myCurrentLocation = latLng;
            _lastPosition = latLng;
            _lastAltitude = lastKnown.altitude;
            _lastGpsFixAt = lastKnown.timestamp;
            _gpsStatusMessage = null;
          });
          await _moveIdleCameraTo(latLng);
        }
      } catch (error) {
        debugPrint('Could not read the last known GPS position: $error');
      }

      _idlePositionSub =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 2,
            ),
          ).listen(
            (Position pos) {
              if (!mounted || _phase != _RunPhase.idle) return;
              if (pos.accuracy > _maxIdleAccuracyMeters) return;
              final posLatLng = LatLng(pos.latitude, pos.longitude);
              setState(() {
                _myCurrentLocation = posLatLng;
                _lastPosition = posLatLng;
                _lastAltitude = pos.altitude;
                _lastGpsFixAt = pos.timestamp;
                _gpsStatusMessage = null;
                if (pos.heading >= 0) {
                  _currentBearing = pos.heading;
                }
              });
              _moveIdleCameraTo(posLatLng);
            },
            onError: (Object error) {
              debugPrint('Idle GPS stream failed: $error');
              if (!mounted ||
                  _phase != _RunPhase.idle ||
                  _myCurrentLocation != null) {
                return;
              }
              setState(() {
                _gpsStatusMessage = '현재 위치를 가져오지 못했어요. 위치 권한과 GPS 설정을 확인해 주세요.';
              });
            },
          );

      try {
        final currentPos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: kIsWeb ? 20 : 12),
          ),
        ).timeout(Duration(seconds: kIsWeb ? 20 : 12));
        if (!mounted || _phase != _RunPhase.idle) return;
        final posLatLng = LatLng(currentPos.latitude, currentPos.longitude);
        setState(() {
          _myCurrentLocation = posLatLng;
          _lastPosition = posLatLng;
          _lastAltitude = currentPos.altitude;
          _lastGpsFixAt = currentPos.timestamp;
          _gpsStatusMessage = null;
          if (currentPos.heading >= 0) {
            _currentBearing = currentPos.heading;
          }
        });
        await _moveIdleCameraTo(posLatLng);
      } catch (error) {
        debugPrint('Could not get the current GPS position: $error');
        if (mounted && _phase == _RunPhase.idle) {
          setState(() {
            _gpsStatusMessage = _myCurrentLocation == null
                ? '현재 위치 응답이 없어요. Safari 위치 권한과 GPS 설정을 확인한 뒤 다시 눌러 주세요.'
                : null;
          });
        }
      }
    } catch (error) {
      debugPrint('Could not start idle GPS tracking: $error');
      if (mounted && _phase == _RunPhase.idle) {
        setState(() {
          _gpsStatusMessage = 'GPS를 시작하지 못했어요. HTTPS 연결과 위치 권한을 확인해 주세요.';
        });
      }
    }
  }

  Future<void> _initRunnerMapIcon() async {
    final runnerImage = await rootBundle.load(
      'assets/images/runner_character.png',
    );
    final startBytes = await pixelIconPng(
      PixelIconKind.flag,
      color: PixelTheme.gold,
    );

    if (!mounted) return;
    setState(() {
      _runnerMapIcon = BitmapDescriptor.bytes(
        runnerImage.buffer.asUint8List(),
        width: 64,
        height: 70,
      );
      if (startBytes != null) {
        _startMapIcon = BitmapDescriptor.bytes(startBytes);
      }
    });
  }

  Set<Marker> _buildIdleMapMarkers() {
    final runnerPos = _myCurrentLocation ?? _lastPosition ?? _initialCenter;
    final runnerIcon = _runnerMapIcon;
    if (runnerIcon == null) return const <Marker>{};
    return {
      Marker(
        markerId: const MarkerId('idle_player_character'),
        position: runnerPos,
        anchor: const Offset(0.5, 1),
        rotation: _currentBearing,
        icon: runnerIcon,
        zIndexInt: 10,
      ),
    };
  }

  Set<Marker> _buildLiveMapMarkers() {
    final runnerPos =
        _myCurrentLocation ??
        (_recordedRoute.isNotEmpty ? _recordedRoute.last : _initialCenter);
    final runnerIcon = _runnerMapIcon;
    if (runnerIcon == null) return const <Marker>{};

    return {
      Marker(
        markerId: const MarkerId('live_runner_character'),
        position: runnerPos,
        anchor: const Offset(0.5, 1),
        rotation: _currentBearing,
        icon: runnerIcon,
        zIndexInt: 10,
      ),
    };
  }

  Set<Polyline> _buildLiveRunPolylines() {
    if (_recordedRoute.length < 2) return const <Polyline>{};
    return {
      Polyline(
        polylineId: const PolylineId('live_run_path_border'),
        points: List<LatLng>.from(_recordedRoute),
        color: const Color(0xFF1E262C),
        width: 10,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
      Polyline(
        polylineId: const PolylineId('live_run_path_core'),
        points: List<LatLng>.from(_recordedRoute),
        color: const Color(0xFFFF6D3B),
        width: 6,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    };
  }

  List<LatLng> get _finishedMapPoints {
    if (_recordedRoute.length >= 2) {
      return List<LatLng>.from(_recordedRoute);
    }
    final single = _myCurrentLocation ?? _lastPosition ?? _initialCenter;
    return [single];
  }

  Set<Polyline> _buildFinishedPolylines() {
    final pts = _finishedMapPoints;
    if (pts.length < 2) return const <Polyline>{};
    return {
      Polyline(
        polylineId: const PolylineId('finished_run_glow'),
        points: pts,
        color: const Color(0xFFFFB300).withValues(alpha: 0.34),
        width: 11,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
      Polyline(
        polylineId: const PolylineId('finished_run_path'),
        points: pts,
        color: const Color(0xFFFFD54F),
        width: 5,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    };
  }

  Set<Marker> _buildFinishedMarkers() {
    final pts = _finishedMapPoints;
    final start = pts.first;
    final end = pts.last;
    final runnerIcon = _runnerMapIcon;

    final markers = <Marker>{};
    final startIcon = _startMapIcon;
    if (pts.length >= 2 && startIcon != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('finished_start'),
          position: start,
          icon: startIcon,
        ),
      );
    }

    if (runnerIcon != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('finished_arrival_runner'),
          position: end,
          anchor: const Offset(0.5, 1),
          rotation: _currentBearing,
          icon: runnerIcon,
          zIndexInt: 10,
        ),
      );
    }

    return markers;
  }

  Future<void> _focusFinishedMapCamera() async {
    final controller = _finishedMapController;
    if (controller == null) return;
    final pts = _finishedMapPoints;
    if (pts.isEmpty) return;

    try {
      if (pts.length == 1) {
        await controller.animateCamera(
          CameraUpdate.newLatLngZoom(pts.first, 15.8),
        );
        return;
      }

      double minLat = pts.first.latitude;
      double maxLat = pts.first.latitude;
      double minLng = pts.first.longitude;
      double maxLng = pts.first.longitude;

      for (final p in pts) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }

      if ((maxLat - minLat).abs() < 0.0004 &&
          (maxLng - minLng).abs() < 0.0004) {
        await controller.animateCamera(
          CameraUpdate.newLatLngZoom(pts.last, 15.8),
        );
        return;
      }

      await controller.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(minLat, minLng),
            northeast: LatLng(maxLat, maxLng),
          ),
          36,
        ),
      );
    } catch (_) {}
  }

  Future<void> _startGpsTracking({Position? initialPosition}) async {
    if (!mounted || _phase != _RunPhase.running) return;
    await _positionSub?.cancel();
    await _trackerSub?.cancel();

    try {
      final ok = await _ensureLocationPermissionAndService(
        updateMessage: true,
        requestPermission: initialPosition == null,
      );
      if (!ok || !mounted || _phase != _RunPhase.running) return;

      if (mounted) {
        setState(() {
          _gpsStatusMessage = '내 현재 위치 GPS 추적 중';
        });
      }

      _positionSub =
          Geolocator.getPositionStream(
            locationSettings: _buildActiveRunLocationSettings(),
          ).listen((Position pos) {
            if (!mounted || _phase != _RunPhase.running) return;
            if (pos.accuracy > _maxRunningAccuracyMeters) return;

            final nextPt = LatLng(pos.latitude, pos.longitude);
            setState(() {
              final addedMeters = _tryAppendGpsPoint(
                nextPt,
                bearing: pos.heading >= 0 ? pos.heading : null,
              );
              if (addedMeters > 0) {
                _distanceMeters += addedMeters;
                if (_lastAltitude != null && pos.altitude > _lastAltitude!) {
                  _elevationGainMeters += (pos.altitude - _lastAltitude!).clamp(
                    0.0,
                    10.0,
                  );
                }
                _lastAltitude = pos.altitude;
              }
              _lastGpsFixAt = pos.timestamp;
            });
          });

      _trackerSub = _trackerService.snapshotStream.listen((snap) {
        if (!mounted || _phase != _RunPhase.running) return;
        if (snap.spm > 0) {
          setState(() {
            _cadence = snap.spm;
          });
        }
      });

      unawaited(
        _trackerService.startTracking(mockMode: false, enableGps: false),
      );

      final initialPos =
          initialPosition ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: kIsWeb ? 20 : 12),
            ),
          );
      if (mounted && _phase == _RunPhase.running) {
        final startLatLng = LatLng(initialPos.latitude, initialPos.longitude);
        setState(() {
          _lastPosition = startLatLng;
          _lastAltitude = initialPos.altitude;
          _recordedRoute
            ..clear()
            ..add(startLatLng);
          _myCurrentLocation = startLatLng;
          _lastGpsFixAt = initialPos.timestamp;
          _lastAcceptedPointTime = DateTime.now();
          if (initialPos.heading >= 0) {
            _currentBearing = initialPos.heading;
          }
        });
        _moveLiveCameraTo(
          startLatLng,
          bearing: initialPos.heading >= 0 ? initialPos.heading : null,
          force: true,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _gpsStatusMessage = '현재 위치를 가져오는 중이에요';
        });
      }
    }
  }

  Future<void> _startNewRun() async {
    if (_isStartingRun) return;
    setState(() {
      _isStartingRun = true;
      _gpsStatusMessage = '현재 위치를 확인하고 있어요...';
    });
    try {
      final locationReady = await _ensureLocationPermissionAndService(
        updateMessage: true,
        requestPermission: true,
      );
      if (!locationReady || !mounted) return;

      final cachedPosition = _myCurrentLocation;
      final lastFixAt = _lastGpsFixAt;
      Position? initialPosition;
      late final LatLng startPos;
      if (cachedPosition != null &&
          lastFixAt != null &&
          DateTime.now().difference(lastFixAt) <= const Duration(seconds: 30)) {
        startPos = cachedPosition;
      } else {
        try {
          final freshPosition = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: kIsWeb ? 20 : 12),
            ),
          ).timeout(Duration(seconds: kIsWeb ? 20 : 12));
          initialPosition = freshPosition;
          startPos = LatLng(freshPosition.latitude, freshPosition.longitude);
        } on Exception catch (error) {
          debugPrint('Could not get GPS before run start: $error');
          if (mounted) {
            setState(() {
              _gpsStatusMessage =
                  '현재 위치를 찾지 못해 러닝을 시작하지 못했어요. 위치 서비스를 확인하고 다시 시도해 주세요.';
            });
          }
          return;
        }
        if (!mounted) return;
      }

      _clockTimer?.cancel();
      _positionSub?.cancel();
      _idlePositionSub?.cancel();
      _trackerSub?.cancel();
      _liveMapController = null;
      _lastCameraMoveTime = null;
      _lastCameraTarget = null;
      _soloRunRecorded = false;

      setState(() {
        _phase = _RunPhase.running;
        _elapsedSeconds = 0;
        _distanceMeters = 0.0;
        _elevationGainMeters = 0.0;
        _lastPosition = startPos;
        _myCurrentLocation = startPos;
        _lastAltitude = initialPosition?.altitude ?? _lastAltitude;
        _lastGpsFixAt = initialPosition?.timestamp ?? _lastGpsFixAt;
        _lastAcceptedPointTime = DateTime.now();
        if (initialPosition != null && initialPosition.heading >= 0) {
          _currentBearing = initialPosition.heading;
        }
        _bpm = 0;
        _cadence = 0;
        _gpsStatusMessage = null;
        _runTitle = '개인 러닝';
        _recordedRoute
          ..clear()
          ..add(startPos);
      });

      _resumeTimersAndTracking(initialPosition: initialPosition);
    } finally {
      if (mounted && _isStartingRun) {
        setState(() => _isStartingRun = false);
      }
    }
  }

  void _resumeTimersAndTracking({Position? initialPosition}) {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _phase != _RunPhase.running) return;
      setState(() {
        _elapsedSeconds += 1;
      });
    });

    _startGpsTracking(initialPosition: initialPosition);
  }

  void _pauseRun() {
    _clockTimer?.cancel();
    _positionSub?.cancel();
    _trackerSub?.cancel();
    unawaited(_trackerService.stopTracking());
    setState(() {
      _phase = _RunPhase.paused;
    });
  }

  void _resumeRun() {
    setState(() => _phase = _RunPhase.running);
    _resumeTimersAndTracking();
  }

  void _finishRun() {
    _clockTimer?.cancel();
    _positionSub?.cancel();
    _trackerSub?.cancel();
    unawaited(_trackerService.stopTracking());

    final finishedDistanceKm = _distanceKm;
    final finishedDurationSec = _elapsedSeconds;
    final finishedPace = _formattedPace;
    final finishedRoute = List<LatLng>.from(_recordedRoute);
    final finishedSpm = _cadence;
    final shouldRecordRun =
        !_soloRunRecorded && (_distanceMeters > 0 || _elapsedSeconds > 0);

    if (shouldRecordRun) {
      _soloRunRecorded = true;
      unawaited(
        ref
            .read(mypageProvider.notifier)
            .recordSoloRun(
              distanceKm: finishedDistanceKm,
              durationSec: finishedDurationSec,
              avgPace: finishedPace,
            ),
      );
    }

    setState(() {
      _phase = _RunPhase.finished;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusFinishedMapCamera();
    });

    if (shouldRecordRun && finishedDistanceKm > 0 && finishedDurationSec > 0) {
      unawaited(
        _submitSoloRunRecord(
          distanceKm: finishedDistanceKm,
          durationSec: finishedDurationSec,
          avgPace: finishedPace,
          avgSpm: finishedSpm,
          route: finishedRoute,
        ),
      );
    }
  }

  Future<void> _submitSoloRunRecord({
    required double distanceKm,
    required int durationSec,
    required String avgPace,
    required int avgSpm,
    required List<LatLng> route,
  }) async {
    final routeJson = route
        .map(
          (point) => <String, double>{
            'latitude': point.latitude,
            'longitude': point.longitude,
          },
        )
        .toList();
    final repo = ref.read(mypageRepositoryProvider);
    try {
      await repo.submitSoloRun(
        distanceKm: distanceKm,
        durationSec: durationSec,
        avgPace: avgPace,
        avgSpm: avgSpm,
        routeJson: routeJson,
      );
      await PendingRunSyncService.syncPending(repo);
    } on DioException catch (error) {
      debugPrint('Could not sync run record to the server: $error');
      await PendingRunSyncService.enqueue(
        PendingSoloRun(
          distanceKm: distanceKm,
          durationSec: durationSec,
          avgPace: avgPace,
          avgSpm: avgSpm,
          routeJson: routeJson,
          createdAtIso: DateTime.now().toIso8601String(),
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('네트워크가 불안정해 기기에 임시 저장했습니다. 연결되면 자동 동기화됩니다.'),
        ),
      );
    }
  }

  void _resetToIdleMap() {
    _clockTimer?.cancel();
    _positionSub?.cancel();
    _trackerSub?.cancel();
    _idlePositionSub?.cancel();
    _liveMapController = null;
    _finishedMapController = null;
    _idleMapController = null;
    _lastCameraMoveTime = null;
    _lastCameraTarget = null;
    _soloRunRecorded = false;
    setState(() {
      _phase = _RunPhase.idle;
      _elapsedSeconds = 0;
      _distanceMeters = 0.0;
      _elevationGainMeters = 0.0;
      _gpsStatusMessage = null;
      _recordedRoute.clear();
    });
    _startIdleLocationPreview();
  }

  Widget _buildLiveMapBackground() {
    final centerTarget =
        _myCurrentLocation ??
        (_recordedRoute.isNotEmpty ? _recordedRoute.last : _initialCenter);
    return Stack(
      fit: StackFit.expand,
      children: [
        PixelMapViewport(
          child: GoogleMap(
            key: const ValueKey('live_running_map'),
            initialCameraPosition: CameraPosition(
              target: centerTarget,
              zoom: _liveCameraZoom,
              tilt: 30.0,
              bearing: _currentBearing,
            ),
            mapType: MapType.normal,
            style: PixelTheme.mapStyle,
            buildingsEnabled: true,
            myLocationEnabled: false,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            compassEnabled: false,
            mapToolbarEnabled: false,
            markers: _buildLiveMapMarkers(),
            polylines: _buildLiveRunPolylines(),
            onMapCreated: (controller) {
              _liveMapController = controller;
              _moveLiveCameraTo(
                centerTarget,
                bearing: _currentBearing,
                force: true,
              );
            },
          ),
        ),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.28),
                  Colors.black.withValues(alpha: 0.06),
                  Colors.black.withValues(alpha: 0.34),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  double get _distanceKm => _distanceMeters / 1000.0;

  double get _checkpointProgress {
    final rem = _distanceKm % _checkpointIntervalKm;
    return (rem / _checkpointIntervalKm).clamp(0.0, 1.0);
  }

  int get _checkpointsCleared => (_distanceKm / _checkpointIntervalKm).floor();

  int get _currentCheckpointNumber => _checkpointsCleared + 1;

  double get _nextCheckpointTargetKm =>
      _currentCheckpointNumber * _checkpointIntervalKm;

  double get _remainingToCheckpointKm =>
      (_nextCheckpointTargetKm - _distanceKm).clamp(0.0, _checkpointIntervalKm);

  String get _formattedDuration {
    final hours = _elapsedSeconds ~/ 3600;
    final mins = (_elapsedSeconds % 3600) ~/ 60;
    final secs = _elapsedSeconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  /// 고정값(5'18'') 대신 실제 이동 거리와 경과 시간 기반으로 동적 계산
  String get _formattedPace {
    if (_distanceMeters < 1.0 || _elapsedSeconds <= 0) {
      return "--'--''";
    }
    final secPerKm = (_elapsedSeconds / _distanceKm)
        .clamp(60.0, 3599.0)
        .round();
    final min = secPerKm ~/ 60;
    final sec = secPerKm % 60;
    return '$min\'${sec.toString().padLeft(2, '0')}\'\'';
  }

  int get _calories => (_distanceKm * 65).round();

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _RunPhase.idle:
        return _buildIdleMapView(context);
      case _RunPhase.running:
        return _buildRunningGameView(context);
      case _RunPhase.paused:
        return _buildPausedGameView(context);
      case _RunPhase.finished:
        return _buildFinishedSummaryView(context);
    }
  }

  Widget _buildIdleMapView(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final startCameraTarget =
        _myCurrentLocation ?? _lastPosition ?? _initialCenter;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF6EC94B),
        body: SizedBox(
          width: screenSize.width,
          height: screenSize.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PixelMapViewport(
                child: GoogleMap(
                  key: const ValueKey('idle_running_map'),
                  initialCameraPosition: CameraPosition(
                    target: startCameraTarget,
                    zoom: _idleCameraZoom,
                    tilt: 30.0,
                    bearing: 0.0,
                  ),
                  mapType: MapType.normal,
                  style: PixelTheme.mapStyle,
                  buildingsEnabled: true,
                  myLocationEnabled: false,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  compassEnabled: false,
                  mapToolbarEnabled: false,
                  markers: _buildIdleMapMarkers(),
                  onMapCreated: (controller) {
                    _idleMapController = controller;
                    if (_myCurrentLocation != null) {
                      _moveIdleCameraTo(_myCurrentLocation!);
                    }
                  },
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 110,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.35),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16, top: 14),
                    child: PixelButton(
                      onPressed: () => unawaited(
                        _startIdleLocationPreview(requestPermission: true),
                      ),
                      color: PixelTheme.darkSlate,
                      borderColor: PixelTheme.gold,
                      shadowColor: PixelTheme.deepForest,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.my_location,
                            size: 18,
                            color: PixelTheme.ivory,
                          ),
                          SizedBox(width: 6),
                          Text(
                            '내 위치',
                            style: TextStyle(
                              color: PixelTheme.ivory,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (_gpsStatusMessage != null)
                Positioned(
                  top: 70,
                  left: 16,
                  right: 16,
                  child: SafeArea(
                    bottom: false,
                    child: PixelPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      color: PixelTheme.deepForest,
                      borderColor: PixelTheme.gold,
                      highlightColor: PixelTheme.gold,
                      shadowColor: PixelTheme.darkSlate,
                      child: Text(
                        _gpsStatusMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFFE082),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 140,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.45),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 16, top: 14),
                    child: PixelButton(
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/home');
                        }
                      },
                      color: PixelTheme.darkSlate,
                      borderColor: PixelTheme.gold,
                      shadowColor: PixelTheme.deepForest,
                      padding: const EdgeInsets.all(8),
                      child: const PixelIcon(
                        PixelIconKind.close,
                        size: 22,
                        color: PixelTheme.ivory,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 36),
                    child: Center(
                      child: PixelButton(
                        onPressed: _isStartingRun ? null : _startNewRun,
                        color: PixelTheme.gold,
                        borderColor: PixelTheme.ivory,
                        shadowColor: const Color(0xFF6D3B08),
                        padding: const EdgeInsets.all(18),
                        child: _isStartingRun
                            ? const SizedBox(
                                width: 44,
                                height: 44,
                                child: CircularProgressIndicator(
                                  strokeWidth: 4,
                                  color: PixelTheme.deepForest,
                                ),
                              )
                            : const PixelIcon(
                                PixelIconKind.play,
                                size: 44,
                                color: PixelTheme.deepForest,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRunningGameView(BuildContext context) {
    final pct = (_checkpointProgress * 100).round();
    final targetLabel = _nextCheckpointTargetKm.toStringAsFixed(0);
    final remainLabel = _remainingToCheckpointKm.toStringAsFixed(2);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF476A46),
        body: Stack(
          fit: StackFit.expand,
          children: [
            _buildLiveMapBackground(),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: Column(
                  children: [
                    _OutlinedTitleText(_runTitle, fontSize: 18),
                    if (_gpsStatusMessage != null) ...[
                      const SizedBox(height: 4),
                      PixelPanel(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        color: PixelTheme.deepForest,
                        borderColor: PixelTheme.gold,
                        highlightColor: PixelTheme.gold,
                        shadowColor: PixelTheme.darkSlate,
                        child: Text(
                          _gpsStatusMessage!,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFFE082),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    _OutlinedStatText(
                      _distanceKm.toStringAsFixed(2),
                      fontSize: 62,
                    ),
                    const _OutlinedStatText('km', fontSize: 24),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _OutlinedStatText('페이스 $_formattedPace', fontSize: 22),
                        const SizedBox(width: 8),
                        PixelPanel(
                          padding: const EdgeInsets.all(4),
                          color: PixelTheme.deepForest,
                          borderColor: PixelTheme.gold,
                          child: const PixelIcon(
                            PixelIconKind.clock,
                            size: 16,
                            color: PixelTheme.gold,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const PixelIcon(
                                    PixelIconKind.flag,
                                    color: PixelTheme.fire,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: _OutlinedStatText(
                                      '$_currentCheckpointNumber차 체크포인트 (${targetLabel}km · ${remainLabel}km 남음)',
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const PixelIcon(
                                    PixelIconKind.trophy,
                                    color: PixelTheme.gold,
                                    size: 20,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              _CheckpointProgressBar(
                                progress: _checkpointProgress,
                                label: '$pct%',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 78,
                          height: 78,
                          child: PixelButton(
                            onPressed: _pauseRun,
                            color: PixelTheme.darkSlate,
                            borderColor: PixelTheme.ivory,
                            shadowColor: PixelTheme.deepForest,
                            padding: const EdgeInsets.all(4),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                PixelIcon(
                                  PixelIconKind.pause,
                                  color: PixelTheme.ivory,
                                  size: 30,
                                ),
                                _OutlinedStatText('일시정지', fontSize: 12),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPausedGameView(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF476A46),
        body: Stack(
          fit: StackFit.expand,
          children: [
            _buildLiveMapBackground(),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                child: Column(
                  children: [
                    _OutlinedTitleText(_runTitle, fontSize: 17),
                    const SizedBox(height: 6),
                    PixelPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 7,
                      ),
                      color: PixelTheme.amber,
                      borderColor: PixelTheme.ivory,
                      highlightColor: PixelTheme.ivory,
                      shadowColor: const Color(0xFF6D3B08),
                      child: const _OutlinedTitleText('운동 일시정지', fontSize: 22),
                    ),
                    const SizedBox(height: 10),
                    _FrostedTrailCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      child: Column(
                        children: [
                          const Text(
                            '이동 거리',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF7E4B5),
                              letterSpacing: 0.8,
                            ),
                          ),
                          _OutlinedStatText(
                            _distanceKm.toStringAsFixed(2),
                            fontSize: 44,
                          ),
                          const _OutlinedStatText('km', fontSize: 18),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _FrostedTrailCard(
                            child: Column(
                              children: [
                                const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '페이스',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFF7E4B5),
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    Icon(
                                      Icons.directions_run_rounded,
                                      size: 16,
                                      color: Color(0xFF64FFDA),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                _OutlinedStatText(_formattedPace, fontSize: 24),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _FrostedTrailCard(
                            child: Column(
                              children: [
                                const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '시간',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFF7E4B5),
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    Icon(
                                      Icons.timer_outlined,
                                      size: 16,
                                      color: Color(0xFFFFCA28),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                _OutlinedStatText(
                                  _formattedDuration,
                                  fontSize: 24,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _FrostedTrailCard(
                            child: Column(
                              children: [
                                const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '칼로리',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFF7E4B5),
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    Icon(
                                      Icons.local_fire_department_rounded,
                                      size: 16,
                                      color: Color(0xFFFF7043),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                _OutlinedStatText(
                                  '$_calories kcal',
                                  fontSize: 22,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _FrostedTrailCard(
                            child: Column(
                              children: [
                                const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '고도 상승',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFF7E4B5),
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    Icon(
                                      Icons.terrain_rounded,
                                      size: 16,
                                      color: Color(0xFF81D4FA),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                _OutlinedStatText(
                                  '+${_elevationGainMeters.round()} m',
                                  fontSize: 22,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: 215,
                      child: _FrostedTrailCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Column(
                          children: [
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '심박수',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF7E4B5),
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(
                                  Icons.favorite_rounded,
                                  size: 15,
                                  color: Color(0xFFFF5252),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            _OutlinedStatText(
                              _bpm > 0 ? '$_bpm BPM' : "-- BPM",
                              fontSize: 22,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: SizedBox(
                            height: 66,
                            child: PixelButton(
                              onPressed: _finishRun,
                              color: PixelTheme.darkSlate,
                              borderColor: PixelTheme.silver,
                              highlightColor: PixelTheme.silver,
                              shadowColor: PixelTheme.deepForest,
                              child: const _OutlinedStatText(
                                '종료',
                                fontSize: 22,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 6,
                          child: SizedBox(
                            height: 66,
                            child: PixelButton(
                              onPressed: _resumeRun,
                              color: PixelTheme.gold,
                              borderColor: PixelTheme.ivory,
                              highlightColor: PixelTheme.ivory,
                              shadowColor: const Color(0xFF6D3B08),
                              child: const _OutlinedStatText(
                                '재개',
                                fontSize: 24,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinishedSummaryView(BuildContext context) {
    final mapCenter = _finishedMapPoints.last;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF2B4733),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _OutlinedTitleText('운동 완료', fontSize: 19),
                _OutlinedTitleText(_runTitle, fontSize: 14),
                const SizedBox(height: 8),
                SizedBox(
                  height: 265,
                  child: PixelPanel(
                    padding: EdgeInsets.zero,
                    color: PixelTheme.deepForest,
                    borderColor: PixelTheme.gold,
                    highlightColor: PixelTheme.ivory,
                    shadowColor: PixelTheme.deepForest,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PixelMapViewport(
                          child: GoogleMap(
                            key: const ValueKey('finished_running_map'),
                            initialCameraPosition: CameraPosition(
                              target: mapCenter,
                              zoom: 15.8,
                            ),
                            mapType: MapType.normal,
                            style: PixelTheme.mapStyle,
                            myLocationEnabled: false,
                            myLocationButtonEnabled: false,
                            zoomControlsEnabled: false,
                            compassEnabled: false,
                            mapToolbarEnabled: false,
                            scrollGesturesEnabled: false,
                            zoomGesturesEnabled: false,
                            rotateGesturesEnabled: false,
                            tiltGesturesEnabled: false,
                            polylines: _buildFinishedPolylines(),
                            markers: _buildFinishedMarkers(),
                            onMapCreated: (controller) {
                              _finishedMapController = controller;
                              _focusFinishedMapCamera();
                            },
                          ),
                        ),
                        Positioned(
                          top: 10,
                          left: 12,
                          child: PixelPanel(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            color: PixelTheme.deepForest,
                            borderColor: PixelTheme.gold,
                            highlightColor: PixelTheme.ivory,
                            shadowColor: PixelTheme.deepForest,
                            child: Text(
                              '도착 거리 ${_distanceKm.toStringAsFixed(2)} km',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFFFE082),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _FrostedTrailCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      const Text(
                        '도착 거리',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFF7E4B5),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _OutlinedStatText(
                        _distanceKm.toStringAsFixed(2),
                        fontSize: 28,
                      ),
                      const SizedBox(width: 4),
                      const _OutlinedStatText('km', fontSize: 15),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _FrostedTrailCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Column(
                          children: [
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '페이스',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF7E4B5),
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(
                                  Icons.directions_run_rounded,
                                  size: 15,
                                  color: Color(0xFF64FFDA),
                                ),
                              ],
                            ),
                            const SizedBox(height: 1),
                            _OutlinedStatText(_formattedPace, fontSize: 20),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _FrostedTrailCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Column(
                          children: [
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '시간',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF7E4B5),
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(
                                  Icons.timer_outlined,
                                  size: 15,
                                  color: Color(0xFFFFCA28),
                                ),
                              ],
                            ),
                            const SizedBox(height: 1),
                            _OutlinedStatText(_formattedDuration, fontSize: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _FrostedTrailCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Column(
                          children: [
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '칼로리',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF7E4B5),
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(
                                  Icons.local_fire_department_rounded,
                                  size: 15,
                                  color: Color(0xFFFF7043),
                                ),
                              ],
                            ),
                            const SizedBox(height: 1),
                            _OutlinedStatText('$_calories kcal', fontSize: 20),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _FrostedTrailCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Column(
                          children: [
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '고도 상승',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF7E4B5),
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(
                                  Icons.terrain_rounded,
                                  size: 15,
                                  color: Color(0xFF81D4FA),
                                ),
                              ],
                            ),
                            const SizedBox(height: 1),
                            _OutlinedStatText(
                              '+${_elevationGainMeters.round()} m',
                              fontSize: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _FrostedTrailCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: Column(
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '통과 체크포인트 (1km 단위)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF7E4B5),
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.flag_rounded,
                            size: 15,
                            color: Color(0xFFFF5252),
                          ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      _OutlinedStatText(
                        '$_checkpointsCleared / $_currentCheckpointNumber',
                        fontSize: 20,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 56,
                  child: PixelButton(
                    onPressed: _resetToIdleMap,
                    color: PixelTheme.gold,
                    borderColor: PixelTheme.ivory,
                    shadowColor: const Color(0xFF6D3B08),
                    child: const _OutlinedStatText('완료', fontSize: 22),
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

class _FrostedTrailCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _FrostedTrailCard({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    return PixelCard(
      padding: padding,
      color: PixelTheme.panel,
      borderColor: PixelTheme.mint,
      child: child,
    );
  }
}

class _CheckpointProgressBar extends StatelessWidget {
  final double progress;
  final String label;

  const _CheckpointProgressBar({required this.progress, required this.label});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: PixelPanel(
        padding: const EdgeInsets.all(3),
        color: PixelTheme.deepForest,
        borderColor: PixelTheme.gold,
        highlightColor: PixelTheme.ivory,
        shadowColor: PixelTheme.deepForest,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Row(
              children: List.generate(12, (index) {
                final filled = (progress.clamp(0.0, 1.0) * 12).ceil() > index;
                return Expanded(
                  child: Container(
                    margin: EdgeInsets.only(right: index == 11 ? 0 : 2),
                    color: filled ? PixelTheme.gold : PixelTheme.darkSlate,
                  ),
                );
              }),
            ),
            _OutlinedStatText(label, fontSize: 14),
          ],
        ),
      ),
    );
  }
}

class _OutlinedTitleText extends StatelessWidget {
  final String text;
  final double fontSize;

  const _OutlinedTitleText(this.text, {required this.fontSize});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w900,
        color: const Color(0xFFFFE599),
        letterSpacing: 0.6,
        shadows: const [
          Shadow(color: Color(0xFF2B1C10), offset: Offset(0, 2), blurRadius: 2),
          Shadow(
            color: Color(0xFF2B1C10),
            offset: Offset(1.5, 0),
            blurRadius: 0,
          ),
          Shadow(
            color: Color(0xFF2B1C10),
            offset: Offset(-1.5, 0),
            blurRadius: 0,
          ),
        ],
      ),
    );
  }
}

class _OutlinedStatText extends StatelessWidget {
  final String text;
  final double fontSize;

  const _OutlinedStatText(this.text, {required this.fontSize});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w900,
        color: Colors.white,
        height: 1.08,
        shadows: const [
          Shadow(
            color: Color(0xFF24180E),
            offset: Offset(0, 2.5),
            blurRadius: 2,
          ),
          Shadow(
            color: Color(0xFF24180E),
            offset: Offset(1.8, 0),
            blurRadius: 0,
          ),
          Shadow(
            color: Color(0xFF24180E),
            offset: Offset(-1.8, 0),
            blurRadius: 0,
          ),
          Shadow(
            color: Color(0xFF24180E),
            offset: Offset(0, -1.5),
            blurRadius: 0,
          ),
        ],
      ),
    );
  }
}
