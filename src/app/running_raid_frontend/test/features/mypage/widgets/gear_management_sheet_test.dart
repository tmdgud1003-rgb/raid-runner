import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:running_raid_frontend/features/mypage/widgets/gear_management_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('an empty store stays empty instead of creating sample gear', () async {
    final gears = await GearStorageService.loadGears();

    expect(gears, isEmpty);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString(GearStorageService.storageKey), isNull);
  });

  test(
    'removes previously persisted sample gear and keeps real gear',
    () async {
      SharedPreferences.setMockInitialValues({
        GearStorageService.storageKey: jsonEncode({
          '신발': {
            'category': '신발',
            'name': '나이키 페가수스 41',
            'accumulatedKm': 612.4,
            'maxLifeKm': 600,
            'registeredDate': '2025.01.01',
          },
          '이어폰': {
            'category': '이어폰',
            'name': '내 러닝 이어폰',
            'accumulatedKm': 0,
            'maxLifeKm': 1000,
            'registeredDate': '2025.01.02',
          },
        }),
      });

      final gears = await GearStorageService.loadGears();
      final preferences = await SharedPreferences.getInstance();
      final saved = jsonDecode(
        preferences.getString(GearStorageService.storageKey)!,
      ) as Map<String, dynamic>;

      expect(gears.keys, ['이어폰']);
      expect(gears['이어폰']!.name, '내 러닝 이어폰');
      expect(saved.containsKey('신발'), isFalse);
      expect(saved.containsKey('이어폰'), isTrue);
    },
  );

  test('deleting the last gear persists an empty collection', () async {
    final gear = GearItem(
      category: '신발',
      name: '내 러닝화',
      registeredDate: '2025.01.01',
    );
    final saved = await GearStorageService.saveGears({'신발': gear});

    final remaining = await GearStorageService.deleteGear(saved, '신발');
    final reloaded = await GearStorageService.loadGears();

    expect(remaining, isEmpty);
    expect(reloaded, isEmpty);
  });
}
