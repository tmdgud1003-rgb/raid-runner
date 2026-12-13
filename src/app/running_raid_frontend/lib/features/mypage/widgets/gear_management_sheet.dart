import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/pixel_theme.dart';
import '../../../core/widgets/pixel_ui.dart';

typedef GearSlotMap = Map<String, GearItem>;

class GearItem {
  final String category;
  final String name;
  final double accumulatedKm;
  final double maxLifeKm;
  final String registeredDate;
  final Uint8List? photoBytes;
  final String? photoPath;

  const GearItem({
    required this.category,
    required this.name,
    required this.registeredDate,
    this.accumulatedKm = 0,
    this.maxLifeKm = 600,
    this.photoBytes,
    this.photoPath,
  });

  bool get needsReplacement => category == '신발' && accumulatedKm >= maxLifeKm;

  GearItem copyWith({
    String? category,
    String? name,
    double? accumulatedKm,
    double? maxLifeKm,
    String? registeredDate,
    Uint8List? photoBytes,
    String? photoPath,
  }) {
    return GearItem(
      category: category ?? this.category,
      name: name ?? this.name,
      accumulatedKm: accumulatedKm ?? this.accumulatedKm,
      maxLifeKm: maxLifeKm ?? this.maxLifeKm,
      registeredDate: registeredDate ?? this.registeredDate,
      photoBytes: photoBytes ?? this.photoBytes,
      photoPath: photoPath ?? this.photoPath,
    );
  }

  Map<String, dynamic> toJson() => {
    'category': category,
    'name': name,
    'accumulatedKm': accumulatedKm,
    'maxLifeKm': maxLifeKm,
    'registeredDate': registeredDate,
    'photoPath': photoPath,
    'photoBase64': photoPath == null && photoBytes != null
        ? base64Encode(photoBytes!)
        : null,
  };

  factory GearItem.fromJson(
    Map<String, dynamic> json, {
    Uint8List? loadedPhotoBytes,
  }) {
    String stringValue(String key, {String fallback = ''}) {
      final value = json[key];
      if (value == null) return fallback;
      if (value is! String) {
        throw FormatException('저장된 장비 정보가 올바르지 않습니다: $key');
      }
      return value;
    }

    double numberValue(String key, {required double fallback}) {
      final value = json[key];
      if (value == null) return fallback;
      if (value is! num || !value.isFinite || value < 0) {
        throw FormatException('저장된 장비 수치가 올바르지 않습니다: $key');
      }
      return value.toDouble();
    }

    final encodedPhoto = json['photoBase64'];
    if (encodedPhoto != null && encodedPhoto is! String) {
      throw const FormatException('장비 사진 데이터 형식이 올바르지 않습니다.');
    }
    final photoPath = json['photoPath'];
    if (photoPath != null && photoPath is! String) {
      throw const FormatException('장비 사진 경로 형식이 올바르지 않습니다.');
    }

    return GearItem(
      category: stringValue('category'),
      name: stringValue('name'),
      accumulatedKm: numberValue('accumulatedKm', fallback: 0),
      maxLifeKm: numberValue('maxLifeKm', fallback: 600),
      registeredDate: stringValue('registeredDate'),
      photoBytes:
          loadedPhotoBytes ??
          (encodedPhoto == null || encodedPhoto.isEmpty
              ? null
              : base64Decode(encodedPhoto)),
      photoPath: photoPath as String?,
    );
  }
}

class GearStorageService {
  static const String storageKey = 'pace_running_app_equipped_gears_v1';
  static const List<String> categories = [
    '헤어밴드',
    '러닝 복장',
    '러닝 벨트',
    '신발',
    '스마트워치',
    '이어폰',
  ];

  static const Set<String> _legacySampleNames = {
    '나이키 드라이핏 헤어밴드',
    '에어로스위프트 싱글렛 세트',
    '나이키 페가수스 41',
  };

  static String _sanitizeFileName(String category) {
    final safe = category.replaceAll(RegExp(r'[^a-zA-Z0-9가-힣_-]'), '_');
    return 'gear_$safe.img';
  }

  static Future<Uint8List?> _readPhoto(String? path) async {
    if (kIsWeb || path == null || path.isEmpty) return null;

    final file = File(path);
    if (!await file.exists()) {
      throw FileSystemException('저장된 장비 사진을 찾을 수 없습니다.', path);
    }
    return file.readAsBytes();
  }

  static Future<String?> _persistPhoto(
    String category,
    Uint8List? bytes,
  ) async {
    if (kIsWeb || bytes == null) return null;

    final appDir = await getApplicationDocumentsDirectory();
    final gearDir = Directory('${appDir.path}/gear_photos');
    if (!await gearDir.exists()) {
      await gearDir.create(recursive: true);
    }

    final file = File('${gearDir.path}/${_sanitizeFileName(category)}');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Future<void> _deletePhoto(String? path) async {
    if (kIsWeb || path == null || path.isEmpty) return;

    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  static Future<GearSlotMap> loadGears() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return {};

    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('저장된 장비 목록 형식이 올바르지 않습니다.');
    }

    final stored = Map<String, dynamic>.from(decoded);
    for (final category in stored.keys) {
      if (!categories.contains(category)) {
        throw FormatException('지원하지 않는 장비 카테고리입니다: $category');
      }
    }

    final gears = <String, GearItem>{};
    final removedPhotoPaths = <String>[];
    var removedLegacySamples = false;

    for (final category in categories) {
      final entry = stored[category];
      if (entry == null) continue;
      if (entry is! Map) {
        throw FormatException('저장된 장비 항목 형식이 올바르지 않습니다: $category');
      }

      final item = GearItem.fromJson(Map<String, dynamic>.from(entry));
      if (item.category != category) {
        throw FormatException('장비 카테고리가 일치하지 않습니다: $category');
      }

      if (_legacySampleNames.contains(item.name)) {
        removedLegacySamples = true;
        if (item.photoPath != null) removedPhotoPaths.add(item.photoPath!);
        continue;
      }

      final photoBytes = await _readPhoto(item.photoPath);
      gears[category] = item.copyWith(photoBytes: photoBytes);
    }

    if (removedLegacySamples) {
      final sanitized = {
        for (final entry in gears.entries) entry.key: entry.value.toJson(),
      };
      final saved = await prefs.setString(storageKey, jsonEncode(sanitized));
      if (!saved) {
        throw Exception('이전 샘플 장비 데이터를 삭제하지 못했습니다.');
      }
      for (final path in removedPhotoPaths) {
        await _deletePhoto(path);
      }
    }

    return gears;
  }

  static Future<GearSlotMap> saveGears(GearSlotMap gears) async {
    final savedGears = <String, GearItem>{};

    for (final entry in gears.entries) {
      final category = entry.key;
      final item = entry.value;
      if (!categories.contains(category) || item.category != category) {
        throw ArgumentError.value(category, 'category', '지원하지 않는 장비 카테고리입니다.');
      }
      if (item.name.trim().isEmpty) {
        throw ArgumentError.value(item.name, 'name', '장비 이름을 입력해 주세요.');
      }

      final photoBytes = item.photoBytes ?? await _readPhoto(item.photoPath);
      final photoPath = await _persistPhoto(category, photoBytes);
      savedGears[category] = item.copyWith(
        name: item.name.trim(),
        photoBytes: photoBytes,
        photoPath: photoPath,
      );
    }

    final json = {
      for (final entry in savedGears.entries) entry.key: entry.value.toJson(),
    };
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(storageKey, jsonEncode(json));
    if (!saved) {
      throw Exception('장비 정보를 저장하지 못했습니다.');
    }

    return savedGears;
  }

  static Future<GearSlotMap> upsertGear(GearItem item) async {
    final gears = await loadGears();
    gears[item.category] = item;
    return saveGears(gears);
  }

  static Future<GearSlotMap> deleteGear(
    GearSlotMap gears,
    String category,
  ) async {
    final removed = gears[category];
    if (removed == null) return Map<String, GearItem>.from(gears);

    final remaining = Map<String, GearItem>.from(gears)..remove(category);
    final saved = await saveGears(remaining);
    await _deletePhoto(removed.photoPath);
    return saved;
  }
}

final gearStorageProvider = FutureProvider<GearSlotMap>(
  (ref) => GearStorageService.loadGears(),
);

class GearManagementSheet extends StatefulWidget {
  final GearSlotMap? initialGears;

  const GearManagementSheet({super.key, this.initialGears});

  @override
  State<GearManagementSheet> createState() => _GearManagementSheetState();
}

class _GearManagementSheetState extends State<GearManagementSheet> {
  String _selectedSlot = '신발';
  GearSlotMap _gears = {};
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadGears();
  }

  Future<void> _loadGears() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final loaded = await GearStorageService.loadGears();
      if (loaded.isEmpty && widget.initialGears != null) {
        loaded.addAll(widget.initialGears!);
      }
      if (!mounted) return;
      setState(() {
        _gears = loaded;
        _isLoading = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _registerGear() async {
    final result = await Navigator.of(context).push<GearItem>(
      MaterialPageRoute(
        builder: (_) => GearRegistrationScreen(
          initialCategory: _selectedSlot,
          existingGears: _gears,
        ),
      ),
    );
    if (result == null) return;

    await _loadGears();
    if (!mounted) return;
    setState(() => _selectedSlot = result.category);
  }

  Future<void> _openRegisteredGearList() async {
    final result = await Navigator.of(context).push<GearSlotMap>(
      MaterialPageRoute(
        builder: (_) => _RegisteredGearListScreen(gears: _gears),
      ),
    );
    if (!mounted) return;
    if (result == null) {
      await _loadGears();
    } else {
      setState(() => _gears = result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedGear = _gears[_selectedSlot];

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.94,
      child: PixelPanel(
        color: PixelTheme.deepForest,
        borderColor: PixelTheme.gold,
        highlightColor: const Color(0xFFFFE7A8),
        shadowColor: PixelTheme.mapDarkBorder,
        padding: const EdgeInsets.all(14),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Row(
                children: [
                  PixelButton(
                    onPressed: () => Navigator.pop(context),
                    color: PixelTheme.darkSlate,
                    borderColor: PixelTheme.gold,
                    padding: const EdgeInsets.all(7),
                    child: const PixelIcon(
                      PixelIconKind.close,
                      size: 18,
                      color: PixelTheme.ivory,
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      '장비 장착 슬롯',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: PixelTheme.ivory,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  PixelButton(
                    onPressed: _openRegisteredGearList,
                    color: PixelTheme.darkSlate,
                    borderColor: PixelTheme.gold,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    child: const Text(
                      '기록',
                      style: TextStyle(
                        color: PixelTheme.gold,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_isLoading)
                const Expanded(
                  child: Center(
                    child: CircularProgressIndicator(color: PixelTheme.gold),
                  ),
                )
              else if (_loadError != null)
                Expanded(
                  child: Center(
                    child: PixelPanel(
                      color: PixelTheme.darkSlate,
                      borderColor: PixelTheme.fire,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const PixelIcon(
                            PixelIconKind.close,
                            color: PixelTheme.fire,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '장비를 불러오지 못했습니다.\n$_loadError',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: PixelTheme.ivory,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 12),
                          PixelButton(
                            onPressed: _loadGears,
                            child: const Text('다시 불러오기'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else ...[
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final sideWidth = 74.0;
                      final centerWidth =
                          (constraints.maxWidth - sideWidth * 2 - 8)
                              .clamp(0.0, constraints.maxWidth)
                              .toDouble();

                      return Stack(
                        children: [
                          Positioned.fill(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: sideWidth + 4,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Text(
                                    'RUNNER',
                                    style: TextStyle(
                                      color: PixelTheme.gold,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    width: centerWidth,
                                    height: constraints.maxHeight * 0.78,
                                    child: Image.asset(
                                      'assets/images/runner_character.png',
                                      fit: BoxFit.contain,
                                      filterQuality: FilterQuality.none,
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              const PixelIcon(
                                                PixelIconKind.runner,
                                                size: 72,
                                                color: PixelTheme.gold,
                                              ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          for (var index = 0; index < 3; index++) ...[
                            Positioned(
                              left: 0,
                              top:
                                  constraints.maxHeight * (0.04 + index * 0.31),
                              child: _GearSlot(
                                category: GearStorageService.categories[index],
                                gear:
                                    _gears[GearStorageService
                                        .categories[index]],
                                selected:
                                    _selectedSlot ==
                                    GearStorageService.categories[index],
                                onTap: () => setState(
                                  () => _selectedSlot =
                                      GearStorageService.categories[index],
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              top:
                                  constraints.maxHeight * (0.04 + index * 0.31),
                              child: _GearSlot(
                                category:
                                    GearStorageService.categories[index + 3],
                                gear:
                                    _gears[GearStorageService.categories[index +
                                        3]],
                                selected:
                                    _selectedSlot ==
                                    GearStorageService.categories[index + 3],
                                onTap: () => setState(
                                  () => _selectedSlot =
                                      GearStorageService.categories[index + 3],
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                _SelectedGearPanel(
                  category: _selectedSlot,
                  gear: selectedGear,
                  onRegister: _registerGear,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    PixelButton(
                      onPressed: _registerGear,
                      color: PixelTheme.darkSlate,
                      borderColor: PixelTheme.gold,
                      padding: const EdgeInsets.all(11),
                      child: const PixelIcon(
                        PixelIconKind.camera,
                        size: 20,
                        color: PixelTheme.gold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PixelButton(
                        onPressed: _openRegisteredGearList,
                        color: PixelTheme.amber,
                        borderColor: PixelTheme.ivory,
                        child: const Text(
                          '장비 등록 및 기록 시작',
                          style: TextStyle(
                            color: PixelTheme.deepForest,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GearSlot extends StatelessWidget {
  final String category;
  final GearItem? gear;
  final bool selected;
  final VoidCallback onTap;

  const _GearSlot({
    required this.category,
    required this.gear,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = selected
        ? const Color(0xFFFF6B5B)
        : PixelTheme.gold.withValues(alpha: 0.72);

    return SizedBox(
      width: 74,
      height: 82,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            SizedBox(
              width: 66,
              height: 62,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PixelPanel(
                    color: PixelTheme.darkSlate,
                    borderColor: borderColor,
                    highlightColor: borderColor,
                    shadowColor: PixelTheme.mapDarkBorder,
                    padding: EdgeInsets.zero,
                    child: gear?.photoBytes != null
                        ? ClipRect(
                            child: Image.memory(
                              gear!.photoBytes!,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.medium,
                            ),
                          )
                        : Center(
                            child: PixelIcon(
                              _iconForCategory(category),
                              size: 27,
                              color: selected
                                  ? const Color(0xFFFF8B79)
                                  : PixelTheme.gold,
                            ),
                          ),
                  ),
                  if (selected)
                    const IgnorePointer(
                      child: CustomPaint(
                        painter: _PixelTargetBracketsPainter(
                          color: Color(0xFFFF6B5B),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? const Color(0xFFFF9A8B) : PixelTheme.ivory,
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PixelTargetBracketsPainter extends CustomPainter {
  final Color color;

  const _PixelTargetBracketsPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const length = 11.0;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..isAntiAlias = false;

    canvas
      ..drawLine(Offset.zero, const Offset(length, 0), paint)
      ..drawLine(Offset.zero, const Offset(0, length), paint)
      ..drawLine(Offset(size.width, 0), Offset(size.width - length, 0), paint)
      ..drawLine(Offset(size.width, 0), Offset(size.width, length), paint)
      ..drawLine(Offset(0, size.height), Offset(length, size.height), paint)
      ..drawLine(Offset(0, size.height), Offset(0, size.height - length), paint)
      ..drawLine(
        Offset(size.width, size.height),
        Offset(size.width - length, size.height),
        paint,
      )
      ..drawLine(
        Offset(size.width, size.height),
        Offset(size.width, size.height - length),
        paint,
      );
  }

  @override
  bool shouldRepaint(covariant _PixelTargetBracketsPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SelectedGearPanel extends StatelessWidget {
  final String category;
  final GearItem? gear;
  final VoidCallback onRegister;

  const _SelectedGearPanel({
    required this.category,
    required this.gear,
    required this.onRegister,
  });

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      color: PixelTheme.darkSlate,
      borderColor: PixelTheme.gold,
      padding: const EdgeInsets.all(10),
      child: gear == null
          ? Row(
              children: [
                const PixelIcon(
                  PixelIconKind.camera,
                  size: 22,
                  color: PixelTheme.gold,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '미등록 슬롯 · 카메라 버튼을 눌러 장비를 등록하세요',
                    style: TextStyle(
                      color: PixelTheme.ivory,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                PixelButton(
                  onPressed: onRegister,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  child: const Text(
                    '등록',
                    style: TextStyle(
                      color: PixelTheme.deepForest,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$category · ${gear!.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: PixelTheme.ivory,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(child: _GearMileageGauge(gear: gear!)),
                    const SizedBox(width: 10),
                    PixelButton(
                      onPressed: onRegister,
                      color: PixelTheme.darkSlate,
                      borderColor: PixelTheme.gold,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: const Text(
                        '사진 변경',
                        style: TextStyle(
                          color: PixelTheme.gold,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _GearMileageGauge extends StatelessWidget {
  final GearItem gear;

  const _GearMileageGauge({required this.gear});

  @override
  Widget build(BuildContext context) {
    final ratio = gear.maxLifeKm <= 0
        ? 0.0
        : (gear.accumulatedKm / gear.maxLifeKm).clamp(0.0, 1.0);
    final color = gear.needsReplacement ? PixelTheme.fire : PixelTheme.mint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${gear.accumulatedKm.toStringAsFixed(1)} / ${gear.maxLifeKm.toStringAsFixed(0)} km',
          style: const TextStyle(
            color: PixelTheme.ivory,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: List.generate(
            10,
            (index) => Expanded(
              child: Container(
                height: 7,
                margin: EdgeInsets.only(right: index == 9 ? 0 : 2),
                color: ratio * 10 > index ? color : PixelTheme.deepForest,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class GearRegistrationScreen extends StatefulWidget {
  final String initialCategory;
  final GearSlotMap existingGears;

  const GearRegistrationScreen({
    super.key,
    required this.initialCategory,
    this.existingGears = const {},
  });

  @override
  State<GearRegistrationScreen> createState() => _GearRegistrationScreenState();
}

class _GearRegistrationScreenState extends State<GearRegistrationScreen> {
  late String _category;
  late final TextEditingController _nameController;
  late final TextEditingController _mileageController;
  Uint8List? _photoBytes;
  bool _isPickingPhoto = false;
  bool _isSaving = false;
  String? _errorMessage;

  GearItem? get _existingGear => widget.existingGears[_category];

  @override
  void initState() {
    super.initState();
    _category = GearStorageService.categories.contains(widget.initialCategory)
        ? widget.initialCategory
        : '신발';
    final existing = _existingGear;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _mileageController = TextEditingController(
      text: (existing?.accumulatedKm ?? 0).toStringAsFixed(1),
    );
    _photoBytes = existing?.photoBytes;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mileageController.dispose();
    super.dispose();
  }

  void _selectCategory(String category) {
    final existing = widget.existingGears[category];
    setState(() {
      _category = category;
      _nameController.text = existing?.name ?? '';
      _mileageController.text = (existing?.accumulatedKm ?? 0).toStringAsFixed(
        1,
      );
      _photoBytes = existing?.photoBytes;
      _errorMessage = null;
    });
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_isPickingPhoto) return;
    setState(() {
      _isPickingPhoto = true;
      _errorMessage = null;
    });

    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1200,
        imageQuality: 82,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() => _photoBytes = bytes);
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = '사진을 가져오지 못했습니다: ${error.message}');
    } on MissingPluginException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = '사진 기능을 사용할 수 없습니다: ${error.message}');
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = '사진을 읽지 못했습니다: $error');
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<void> _saveGear() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = '장비 이름을 입력해 주세요.');
      return;
    }
    if (_photoBytes == null) {
      setState(() => _errorMessage = '장비 사진을 촬영하거나 갤러리에서 선택해 주세요.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final existing = _existingGear;
    final isShoe = _category == '신발';
    final mileage = isShoe
        ? double.tryParse(_mileageController.text.trim())
        : existing?.accumulatedKm ?? 0;
    if (mileage == null || mileage < 0) {
      setState(() {
        _isSaving = false;
        _errorMessage = '주행 거리는 0 이상의 숫자로 입력해 주세요.';
      });
      return;
    }

    final now = DateTime.now();
    final registeredDate =
        '${now.year}.${now.month.toString().padLeft(2, '0')}.${now.day.toString().padLeft(2, '0')}';
    final item = GearItem(
      category: _category,
      name: name,
      accumulatedKm: mileage,
      maxLifeKm: existing?.maxLifeKm ?? (isShoe ? 600 : 1000),
      registeredDate: existing?.registeredDate ?? registeredDate,
      photoBytes: _photoBytes,
      photoPath: existing?.photoPath,
    );

    try {
      final saved = await GearStorageService.upsertGear(item);
      if (!mounted) return;
      Navigator.of(context).pop(saved[_category]);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = '장비를 저장하지 못했습니다: $error';
      });
    }
  }

  InputDecoration _inputDecoration(String label) => InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: PixelTheme.ivory),
    filled: true,
    fillColor: PixelTheme.darkSlate,
    enabledBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: PixelTheme.gold),
    ),
    focusedBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: PixelTheme.amber, width: 2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PixelTheme.deepForest,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  PixelButton(
                    onPressed: () => Navigator.pop(context),
                    color: PixelTheme.darkSlate,
                    borderColor: PixelTheme.gold,
                    padding: const EdgeInsets.all(7),
                    child: const PixelIcon(
                      PixelIconKind.close,
                      size: 18,
                      color: PixelTheme.ivory,
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      '장비 사진 등록',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: PixelTheme.ivory,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 42),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        '카테고리 선택',
                        style: TextStyle(
                          color: PixelTheme.gold,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: GearStorageService.categories.map((value) {
                          final selected = value == _category;
                          return PixelButton(
                            onPressed: _isSaving
                                ? null
                                : () => _selectCategory(value),
                            color: selected
                                ? PixelTheme.amber
                                : PixelTheme.darkSlate,
                            borderColor: selected
                                ? PixelTheme.ivory
                                : PixelTheme.gold,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 7,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PixelIcon(
                                  _iconForCategory(value),
                                  size: 14,
                                  color: selected
                                      ? PixelTheme.deepForest
                                      : PixelTheme.gold,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  value,
                                  style: TextStyle(
                                    color: selected
                                        ? PixelTheme.deepForest
                                        : PixelTheme.ivory,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _nameController,
                        enabled: !_isSaving,
                        style: const TextStyle(color: PixelTheme.ivory),
                        decoration: _inputDecoration('장비 이름'),
                      ),
                      if (_category == '신발') ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: _mileageController,
                          enabled: !_isSaving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: const TextStyle(color: PixelTheme.ivory),
                          decoration: _inputDecoration('누적 주행 거리 (km)'),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: PixelButton(
                              onPressed: _isPickingPhoto || _isSaving
                                  ? null
                                  : () => _pickPhoto(ImageSource.camera),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  PixelIcon(
                                    PixelIconKind.camera,
                                    size: 17,
                                    color: PixelTheme.deepForest,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    '카메라 촬영',
                                    style: TextStyle(
                                      color: PixelTheme.deepForest,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: PixelButton(
                              onPressed: _isPickingPhoto || _isSaving
                                  ? null
                                  : () => _pickPhoto(ImageSource.gallery),
                              color: PixelTheme.darkSlate,
                              borderColor: PixelTheme.gold,
                              child: const Text(
                                '갤러리 선택',
                                style: TextStyle(
                                  color: PixelTheme.gold,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      PixelPanel(
                        color: PixelTheme.darkSlate,
                        borderColor: PixelTheme.gold,
                        padding: const EdgeInsets.all(6),
                        child: SizedBox(
                          height: 220,
                          child: _isPickingPhoto
                              ? const Center(
                                  child: CircularProgressIndicator(
                                    color: PixelTheme.gold,
                                  ),
                                )
                              : _photoBytes == null
                              ? const Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      PixelIcon(
                                        PixelIconKind.camera,
                                        size: 48,
                                        color: PixelTheme.gold,
                                      ),
                                      SizedBox(height: 10),
                                      Text(
                                        '장비 사진을 촬영하거나 갤러리에서 선택하세요',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: PixelTheme.ivory,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : ClipRect(
                                  child: Image.memory(
                                    _photoBytes!,
                                    fit: BoxFit.contain,
                                    filterQuality: FilterQuality.medium,
                                  ),
                                ),
                        ),
                      ),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 8),
                        PixelPanel(
                          color: PixelTheme.darkSlate,
                          borderColor: PixelTheme.fire,
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: PixelTheme.ivory,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: PixelButton(
                  onPressed: _isSaving || _isPickingPhoto ? null : _saveGear,
                  child: Text(
                    _isSaving ? '저장 중...' : '장비 등록 완료',
                    style: const TextStyle(
                      color: PixelTheme.deepForest,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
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
}

class _RegisteredGearListScreen extends StatefulWidget {
  final GearSlotMap gears;

  const _RegisteredGearListScreen({required this.gears});

  @override
  State<_RegisteredGearListScreen> createState() =>
      _RegisteredGearListScreenState();
}

class _RegisteredGearListScreenState extends State<_RegisteredGearListScreen> {
  late GearSlotMap _gears = Map<String, GearItem>.from(widget.gears);
  String? _busyCategory;
  String? _errorMessage;

  Future<void> _registerGear() async {
    final result = await Navigator.of(context).push<GearItem>(
      MaterialPageRoute(
        builder: (_) => GearRegistrationScreen(
          initialCategory: '신발',
          existingGears: _gears,
        ),
      ),
    );
    if (result == null) return;

    try {
      final loaded = await GearStorageService.loadGears();
      if (!mounted) return;
      setState(() {
        _gears = loaded;
        _errorMessage = null;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = '장비 목록을 새로고침하지 못했습니다: $error');
    }
  }

  Future<bool> _confirmDelete(GearItem gear) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => Dialog(
            backgroundColor: Colors.transparent,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
            child: PixelPanel(
              color: PixelTheme.deepForest,
              borderColor: PixelTheme.gold,
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '장비 삭제 확인',
                    style: TextStyle(
                      color: PixelTheme.gold,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${gear.name} 장비와 사진을 삭제할까요?',
                    style: const TextStyle(
                      color: PixelTheme.ivory,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          color: PixelTheme.darkSlate,
                          borderColor: PixelTheme.gold,
                          child: const Text(
                            '취소',
                            style: TextStyle(color: PixelTheme.ivory),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PixelButton(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          color: PixelTheme.fire,
                          borderColor: PixelTheme.ivory,
                          child: const Text(
                            '삭제',
                            style: TextStyle(
                              color: PixelTheme.ivory,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ) ??
        false;
  }

  Future<void> _deleteGear(GearItem gear) async {
    if (_busyCategory != null) return;
    if (!await _confirmDelete(gear) || !mounted) return;

    setState(() {
      _busyCategory = gear.category;
      _errorMessage = null;
    });
    try {
      final remaining = await GearStorageService.deleteGear(
        _gears,
        gear.category,
      );
      if (!mounted) return;
      setState(() {
        _gears = remaining;
        _busyCategory = null;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _busyCategory = null;
        _errorMessage = '장비를 삭제하지 못했습니다: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PixelTheme.deepForest,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  PixelButton(
                    onPressed: () => Navigator.pop(context, _gears),
                    color: PixelTheme.darkSlate,
                    borderColor: PixelTheme.gold,
                    padding: const EdgeInsets.all(7),
                    child: const PixelIcon(
                      PixelIconKind.close,
                      size: 18,
                      color: PixelTheme.ivory,
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      '등록된 장비 및 주행 기록',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: PixelTheme.ivory,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  PixelButton(
                    onPressed: _busyCategory == null ? _registerGear : null,
                    color: PixelTheme.darkSlate,
                    borderColor: PixelTheme.gold,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PixelIcon(
                          PixelIconKind.camera,
                          size: 15,
                          color: PixelTheme.gold,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '등록',
                          style: TextStyle(
                            color: PixelTheme.gold,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_errorMessage != null) ...[
                PixelPanel(
                  color: PixelTheme.darkSlate,
                  borderColor: PixelTheme.fire,
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(
                      color: PixelTheme.ivory,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Expanded(
                child: ListView(
                  children: [
                    if (_gears.isEmpty)
                      _GearEmptyState(onRegister: _registerGear)
                    else
                      for (final gear in _gears.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _RegisteredGearCard(
                            gear: gear,
                            isDeleting: _busyCategory == gear.category,
                            onDelete: () => _deleteGear(gear),
                          ),
                        ),
                    const SizedBox(height: 6),
                    const _WeeklyDistanceGuide(),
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

class _GearEmptyState extends StatelessWidget {
  final VoidCallback onRegister;

  const _GearEmptyState({required this.onRegister});

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      color: PixelTheme.darkSlate,
      borderColor: PixelTheme.gold,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const PixelIcon(
            PixelIconKind.camera,
            size: 54,
            color: PixelTheme.gold,
          ),
          const SizedBox(height: 14),
          const Text(
            '아직 등록된 장비가 없습니다.\n착용하는 신발이나 장비를 촬영해 등록해보세요!',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: PixelTheme.ivory,
              fontSize: 13,
              height: 1.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          PixelButton(
            onPressed: onRegister,
            child: const Text(
              '카메라로 장비 등록하기',
              style: TextStyle(
                color: PixelTheme.deepForest,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RegisteredGearCard extends StatelessWidget {
  final GearItem gear;
  final bool isDeleting;
  final VoidCallback onDelete;

  const _RegisteredGearCard({
    required this.gear,
    required this.isDeleting,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final accent = gear.needsReplacement ? PixelTheme.fire : PixelTheme.gold;

    return PixelPanel(
      color: PixelTheme.darkSlate,
      borderColor: accent,
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PixelPanel(
                color: PixelTheme.deepForest,
                borderColor: PixelTheme.gold,
                padding: const EdgeInsets.all(2),
                child: SizedBox(
                  width: 76,
                  height: 76,
                  child: gear.photoBytes == null
                      ? Center(
                          child: PixelIcon(
                            _iconForCategory(gear.category),
                            size: 32,
                            color: PixelTheme.gold,
                          ),
                        )
                      : ClipRect(
                          child: Image.memory(
                            gear.photoBytes!,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PixelBadge(
                      label: gear.category,
                      color: accent,
                      icon: _iconForCategory(gear.category),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      gear.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: PixelTheme.ivory,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '등록일 ${gear.registeredDate}',
                      style: const TextStyle(
                        color: Color(0xFFB7C2BC),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              PixelButton(
                onPressed: isDeleting ? null : onDelete,
                color: PixelTheme.darkSlate,
                borderColor: PixelTheme.fire,
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                child: Text(
                  isDeleting ? '...' : '[X]',
                  style: const TextStyle(
                    color: PixelTheme.fire,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const PixelIcon(
                PixelIconKind.runner,
                size: 14,
                color: PixelTheme.aqua,
              ),
              const SizedBox(width: 6),
              Text(
                '${gear.accumulatedKm.toStringAsFixed(1)} km 주행',
                style: TextStyle(
                  color: gear.needsReplacement
                      ? PixelTheme.fire
                      : PixelTheme.aqua,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              if (gear.category == '신발')
                Text(
                  '수명 ${gear.maxLifeKm.toStringAsFixed(0)} km',
                  style: const TextStyle(
                    color: PixelTheme.ivory,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WeeklyDistanceGuide extends StatelessWidget {
  const _WeeklyDistanceGuide();

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      color: PixelTheme.darkSlate,
      borderColor: PixelTheme.aqua,
      padding: const EdgeInsets.all(12),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PixelIcon(PixelIconKind.heart, size: 18, color: PixelTheme.aqua),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  '주간 거리 급증 · 무릎 테이핑 가이드',
                  style: TextStyle(
                    color: PixelTheme.aqua,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 7),
          Text(
            '주행량을 갑자기 늘리지 말고, 테이프 사용 전 피부 상태를 확인하세요.',
            style: TextStyle(
              color: PixelTheme.ivory,
              fontSize: 10,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

PixelIconKind _iconForCategory(String category) => switch (category) {
  '헤어밴드' => PixelIconKind.headband,
  '러닝 복장' => PixelIconKind.outfit,
  '러닝 벨트' => PixelIconKind.belt,
  '신발' => PixelIconKind.shoe,
  '스마트워치' => PixelIconKind.watch,
  '이어폰' => PixelIconKind.earbuds,
  _ => PixelIconKind.shoe,
};
