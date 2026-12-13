import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';

class GeoLatLng {
  final double latitude;
  final double longitude;

  const GeoLatLng({
    required this.latitude,
    required this.longitude,
  });
}

class TrackingSnapshot {
  final double deltaKm;
  final double totalKm;
  final double speedKmh;
  final int stepCount;
  final int spm;
  final double? latitude;
  final double? longitude;
  final List<GeoLatLng> routePoints;
  final bool isCheatDetected;
  final String? cheatReason;
  final bool isForegroundActive;

  const TrackingSnapshot({
    this.deltaKm = 0.0,
    this.totalKm = 0.0,
    this.speedKmh = 0.0,
    this.stepCount = 0,
    this.spm = 0,
    this.latitude,
    this.longitude,
    this.routePoints = const [],
    this.isCheatDetected = false,
    this.cheatReason,
    this.isForegroundActive = false,
  });
}

class RunningTrackerService {
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<StepCount>? _stepSub;

  final _snapshotController = StreamController<TrackingSnapshot>.broadcast();
  Stream<TrackingSnapshot> get snapshotStream => _snapshotController.stream;

  bool _isRunning = false;

  Position? _lastPosition;
  DateTime? _lastTimestamp;
  DateTime? _lastStepTimestamp;
  int? _initialPedometerSteps;

  double? _currentLat;
  double? _currentLng;
  final List<GeoLatLng> _routePoints = [];

  double _totalKm = 0.0;
  int _totalSteps = 0;
  int _currentSpm = 0;
  double _currentSpeedKmh = 0.0;

  double _segmentDistanceKm = 0.0;
  int _segmentSteps = 0;

  bool get isRunning => _isRunning;
  double? get currentLatitude => _currentLat;
  double? get currentLongitude => _currentLng;
  List<GeoLatLng> get routePoints => List.unmodifiable(_routePoints);

  void _appendRoutePoint(double? lat, double? lng) {
    if (lat == null || lng == null) return;
    final pt = GeoLatLng(latitude: lat, longitude: lng);
    if (_routePoints.isEmpty) {
      _routePoints.add(pt);
      return;
    }
    final last = _routePoints.last;
    if ((last.latitude - pt.latitude).abs() > 0.00001 ||
        (last.longitude - pt.longitude).abs() > 0.00001) {
      _routePoints.add(pt);
    }
  }

  Future<bool> requestPermissions() async {
    if (kIsWeb) return true;

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return false;
    }

    var locPerm = await Geolocator.checkPermission();
    if (locPerm == LocationPermission.denied) {
      locPerm = await Geolocator.requestPermission();
    }
    if (locPerm == LocationPermission.denied ||
        locPerm == LocationPermission.deniedForever) {
      return false;
    }

    final activityStatus = await Permission.activityRecognition.request();
    if (activityStatus.isDenied || activityStatus.isPermanentlyDenied) {
      return false;
    }

    await Permission.notification.request();
    return true;
  }

  Future<void> startTracking({
    bool mockMode = false,
    bool enableGps = true,
  }) async {
    _isRunning = true;
    _totalKm = 0.0;
    _totalSteps = 0;
    _currentSpm = 0;
    _currentSpeedKmh = 0.0;
    _segmentDistanceKm = 0.0;
    _segmentSteps = 0;
    _lastPosition = null;
    _lastTimestamp = DateTime.now();
    _lastStepTimestamp = DateTime.now();
    _initialPedometerSteps = null;
    _routePoints.clear();

    if (enableGps) {
      try {
        final currentPos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 5),
          ),
        );
        _currentLat = currentPos.latitude;
        _currentLng = currentPos.longitude;
        _lastPosition = currentPos;
        _appendRoutePoint(_currentLat, _currentLng);
      } catch (_) {}
    }

    _emitSnapshot(deltaKm: 0.0);
    await _startHardwareStreams(enableGps: enableGps);
  }

  Future<void> _startHardwareStreams({bool enableGps = true}) async {
    await _pauseHardwareStreams();

    if (enableGps) {
      late LocationSettings locationSettings;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        locationSettings = AndroidSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 2,
          intervalDuration: const Duration(seconds: 2),
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'RUN RAID 트래킹 실행 중',
            notificationText: '실시간 GPS 거리와 걸음 수를 측정하고 있습니다.',
            enableWakeLock: true,
          ),
        );
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        locationSettings = AppleSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          activityType: ActivityType.fitness,
          distanceFilter: 2,
          pauseLocationUpdatesAutomatically: false,
          showBackgroundLocationIndicator: true,
          allowBackgroundLocationUpdates: true,
        );
      } else {
        locationSettings = const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 2,
        );
      }

      _positionSub =
          Geolocator.getPositionStream(locationSettings: locationSettings).listen(
        (Position pos) {
          if (!_isRunning) return;
          final maxAccuracy = kIsWeb ? 250.0 : 35.0;
          if (pos.accuracy > maxAccuracy) return;
          _handleHardwarePosition(pos);
        },
        onError: (e) => debugPrint('GPS 스트림 오류: $e'),
      );
    }

    if (!kIsWeb) {
      _stepSub = Pedometer.stepCountStream.listen(
        (StepCount event) {
          if (!_isRunning) return;
          final now = DateTime.now();
          _initialPedometerSteps ??= event.steps;
          final updatedTotalSteps =
              (event.steps - _initialPedometerSteps!).clamp(0, 999999);
          final deltaSteps = (updatedTotalSteps - _totalSteps).clamp(0, 10000);
          _totalSteps = updatedTotalSteps;
          _segmentSteps += deltaSteps;
          if (!enableGps && deltaSteps > 0) {
            final elapsedSec = _lastStepTimestamp != null
                ? now.difference(_lastStepTimestamp!).inMilliseconds / 1000.0
                : 1.0;
            if (elapsedSec >= 1.0) {
              _currentSpm = ((deltaSteps / elapsedSec) * 60).round().clamp(0, 260);
              _lastStepTimestamp = now;
              _emitSnapshot(deltaKm: 0.0);
            }
          }
        },
        onError: (e) => debugPrint('만보기 센서 오류: $e'),
      );
    }
  }

  Future<void> _pauseHardwareStreams() async {
    await _positionSub?.cancel();
    await _stepSub?.cancel();
    _positionSub = null;
    _stepSub = null;
  }

  void _handleHardwarePosition(Position pos) {
    final now = DateTime.now();
    _currentLat = pos.latitude;
    _currentLng = pos.longitude;
    _appendRoutePoint(_currentLat, _currentLng);

    if (_lastPosition == null) {
      _lastPosition = pos;
      _lastTimestamp = now;
      _emitSnapshot(deltaKm: 0.0);
      return;
    }

    final meters = Geolocator.distanceBetween(
      _lastPosition!.latitude,
      _lastPosition!.longitude,
      pos.latitude,
      pos.longitude,
    );
    final deltaKm = meters / 1000.0;
    final elapsedSec =
        now.difference(_lastTimestamp ?? now).inMilliseconds / 1000.0;

    if (deltaKm <= 0.0005 || elapsedSec <= 0) {
      _emitSnapshot(deltaKm: 0.0);
      return;
    }

    final speedKmh = (deltaKm / (elapsedSec / 3600.0)).clamp(0.0, 150.0);

    if (deltaKm > 0.35 || speedKmh > 60.0) {
      debugPrint(
          '비정상 GPS 점프 필터링됨: delta=${deltaKm.toStringAsFixed(2)}km, speed=${speedKmh.toStringAsFixed(1)}km/h');
      _lastPosition = pos;
      _lastTimestamp = now;
      _emitSnapshot(deltaKm: 0.0);
      return;
    }

    _lastPosition = pos;
    _lastTimestamp = now;

    final calculatedSpm =
        elapsedSec > 0 ? ((_segmentSteps / elapsedSec) * 60).round() : 0;

    _evaluateAndEmit(
      deltaKm: deltaKm,
      speedKmh: speedKmh,
      deltaSteps: 0,
      spm: calculatedSpm,
    );
  }

  void _evaluateAndEmit({
    required double deltaKm,
    required double speedKmh,
    required int deltaSteps,
    required int spm,
  }) {
    _totalKm += deltaKm;
    _totalSteps += deltaSteps;
    _currentSpeedKmh = speedKmh;
    _currentSpm = spm;
    _segmentDistanceKm += deltaKm;

    bool cheatDetected = false;
    String? cheatReason;

    if (!kIsWeb && _segmentDistanceKm >= 0.10) {
      if (_segmentSteps == 0 || _currentSpm < 60) {
        cheatDetected = true;
        cheatReason =
            '이동수단 탑승 감지: ${(_segmentDistanceKm * 1000).toInt()}m 이동 구간 내 보행 $_segmentSteps보 / $_currentSpm SPM (기준: 60 SPM 이상)';
      }
      _segmentDistanceKm = 0.0;
      _segmentSteps = 0;
    } else if (_segmentDistanceKm >= 0.10) {
      _segmentDistanceKm = 0.0;
      _segmentSteps = 0;
    }

    _emitSnapshot(
      deltaKm: deltaKm,
      isCheatDetected: cheatDetected,
      cheatReason: cheatReason,
    );
  }

  void _emitSnapshot({
    required double deltaKm,
    bool isCheatDetected = false,
    String? cheatReason,
  }) {
    if (!_snapshotController.isClosed) {
      _snapshotController.add(
        TrackingSnapshot(
          deltaKm: deltaKm,
          totalKm: _totalKm,
          speedKmh: _currentSpeedKmh,
          stepCount: _totalSteps,
          spm: _currentSpm,
          latitude: _currentLat,
          longitude: _currentLng,
          routePoints: List<GeoLatLng>.from(_routePoints),
          isCheatDetected: isCheatDetected,
          cheatReason: cheatReason,
          isForegroundActive: _isRunning,
        ),
      );
    }
  }

  Future<void> stopTracking() async {
    _isRunning = false;
    await _pauseHardwareStreams();
  }

  void dispose() {
    _isRunning = false;
    _pauseHardwareStreams();
    _snapshotController.close();
  }
}