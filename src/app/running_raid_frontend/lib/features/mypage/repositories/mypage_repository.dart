import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/dio_client.dart';
import '../models/mypage_summary.dart';

final mypageRepositoryProvider = Provider<MyPageRepository>((ref) {
  return MyPageRepository(ref.watch(dioProvider));
});

class MyPageRepository {
  final Dio _dio;
  MyPageRepository(this._dio);

  Future<MyPageSummary> fetchSummary(String fallbackNickname) async {
    final res = await _dio.get(ApiConstants.mypageSummary);
    final payload = res.data;
    if (payload is! Map) {
      throw const FormatException('마이페이지 응답 형식이 올바르지 않습니다.');
    }
    return MyPageSummary.fromJson(
      Map<String, dynamic>.from(payload),
      fallbackNickname: fallbackNickname,
    );
  }

  Future<MyPageSummary> resetRecords(String fallbackNickname) async {
    await _dio.delete(ApiConstants.mypageRecords);
    return fetchSummary(fallbackNickname);
  }

  Future<void> submitSoloRun({
    required double distanceKm,
    required int durationSec,
    required String avgPace,
    required int avgSpm,
    required List<Map<String, double>> routeJson,
  }) async {
    if (distanceKm <= 0 || durationSec <= 0) {
      throw ArgumentError('Run distance and duration must be positive.');
    }

    final paceSeconds =
        RunRecordItem.paceSeconds(avgPace) ??
        (durationSec / distanceKm).round();
    if (paceSeconds <= 0) {
      throw ArgumentError('Run pace must be positive.');
    }

    final payload = <String, dynamic>{
      'runMode': 'FREE',
      'distanceKm': distanceKm,
      'durationSec': durationSec,
      'avgPace': paceSeconds,
      'routeJson': routeJson,
    };
    if (avgSpm > 0) payload['avgSpm'] = avgSpm;

    await _dio.post(ApiConstants.runs, data: payload);
  }

  Future<Map<String, dynamic>?> checkInAttendance() async {
    try {
      final res = await _dio.post(ApiConstants.attendance);
      if (res.data is Map) {
        return Map<String, dynamic>.from(res.data as Map);
      }
      return null;
    } on DioException catch (e) {
      if (e.response?.statusCode == 400) {
        return {'alreadyCheckedIn': true};
      }
      rethrow;
    }
  }

  Future<String?> uploadProfileImage(String profileImageUrl) async {
    final res = await _dio.patch(
      ApiConstants.profileImage,
      data: {'profileImageUrl': profileImageUrl},
    );
    if (res.data is Map) {
      return res.data['profileImageUrl'] as String?;
    }
    return profileImageUrl;
  }

  Future<void> deleteAccount() async {
    await _dio.delete(ApiConstants.mypageAccount);
  }
}
