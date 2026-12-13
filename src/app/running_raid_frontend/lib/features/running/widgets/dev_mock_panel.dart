import 'package:flutter/material.dart';

/// 러닝 및 레이드 화면 상단 공용 개발자 테스트(Mock) 패널
class DevMockPanel extends StatelessWidget {
  final bool isTestMode;
  final ValueChanged<bool> onToggleTestMode;
  final VoidCallback onNormalRunPressed;
  final VoidCallback onVehicleCheatPressed;

  const DevMockPanel({
    super.key,
    required this.isTestMode,
    required this.onToggleTestMode,
    required this.onNormalRunPressed,
    required this.onVehicleCheatPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isTestMode ? const Color(0xFF1E272C) : const Color(0xFFECEFF1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isTestMode ? const Color(0xFF00E676) : Colors.grey.shade400,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.developer_mode_rounded,
                    size: 18,
                    color:
                        isTestMode ? const Color(0xFF00E676) : Colors.black54,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '[테스트 모드]',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: isTestMode ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isTestMode ? 'Mock 활성 (실센서 차단)' : '실제 GPS/만보기',
                    style: TextStyle(
                      fontSize: 11,
                      color: isTestMode
                          ? const Color(0xFF00E676)
                          : Colors.black54,
                    ),
                  ),
                ],
              ),
              Switch(
                value: isTestMode,
                activeThumbColor: const Color(0xFF00E676),
                onChanged: onToggleTestMode,
              ),
            ],
          ),
          if (isTestMode) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onNormalRunPressed,
                    icon: const Icon(Icons.directions_run, size: 16),
                    label: const Text(
                      '정상 주행\n(+0.15km / 160 SPM)',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onVehicleCheatPressed,
                    icon: const Icon(Icons.directions_car_filled, size: 16),
                    label: const Text(
                      '차량 치팅\n(+0.50km / 0 SPM)',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC62828),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}