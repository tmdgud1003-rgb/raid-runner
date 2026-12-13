import 'package:flutter_test/flutter_test.dart';
import 'package:running_raid_frontend/features/running/services/pending_run_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('enqueues and restores pending solo runs', () async {
    await PendingRunSyncService.enqueue(
      const PendingSoloRun(
        distanceKm: 3.45,
        durationSec: 1120,
        avgPace: "5'25\"",
        avgSpm: 168,
        routeJson: [
          {'latitude': 35.1456, 'longitude': 129.0072},
        ],
        createdAtIso: '2026-12-14T00:00:00.000Z',
      ),
    );

    final loaded = await PendingRunSyncService.loadQueue();
    expect(loaded, hasLength(1));
    expect(loaded.first.distanceKm, 3.45);
    expect(loaded.first.durationSec, 1120);
    expect(loaded.first.routeJson, hasLength(1));

    await PendingRunSyncService.clearAll();
    expect(await PendingRunSyncService.loadQueue(), isEmpty);
  });
}
