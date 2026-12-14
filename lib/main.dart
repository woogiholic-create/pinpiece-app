import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:exif/exif.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'cities.dart';
import 'names.dart';
import 'strings.dart';

void main() => runApp(const TravelPhotoApp());

class PhotoItem {
  String path; // 파일 경로, '' 이면 샘플 또는 SAF 사진
  String uri; // SAF content URI, '' 이면 없음
  String? thumbPath; // SAF 사진 썸네일 캐시 경로
  final String name;
  final double? lat;
  final double? lng;
  final DateTime? takenAt;
  CityInfo? place; // 자동 분류 또는 수동 배치 결과
  final double? distanceKm;
  CityInfo? recommended; // GPS 없을 때 추천 위치
  String? tripLabel; // 예: 26.11 (여행 시작 연-월, 날짜 간격으로 자동 분리)
  String? segmentDate; // 예: 26.11 또는 26.11.5 (날짜+나라 구조의 날짜 부분, null=날짜 미상)
  String? recommendReason;
  final Color sampleColor;
  final IconData sampleIcon;

  PhotoItem({
    required this.path,
    this.uri = '',
    this.thumbPath,
    required this.name,
    this.lat,
    this.lng,
    this.takenAt,
    this.place,
    this.distanceKm,
    this.sampleColor = const Color(0xFFBFE3DD),
    this.sampleIcon = Icons.photo,
  });

  bool get hasGps => lat != null && lng != null;
  // [lang]은 폴더명 언어 코드('ko'/'en'/'ja')
  String countryOf(String lang, AppStrings fs) =>
      place == null ? fs.noLocation : countryNameIn(place!.country, lang);
  String cityOf(String lang, AppStrings fs) =>
      place == null ? fs.noGpsPhotos : cityNameIn(place!.city, lang);
}

double _haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(a));
}

({CityInfo city, double km}) nearestCity(double lat, double lng) {
  CityInfo best = kCities.first;
  double bestKm = double.infinity;
  for (final c in kCities) {
    final km = _haversineKm(lat, lng, c.lat, c.lng);
    if (km < bestKm) {
      bestKm = km;
      best = c;
    }
  }
  return (city: best, km: bestKm);
}

double? _ratioToDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  try {
    final n = (v as dynamic).numerator as num;
    final d = (v as dynamic).denominator as num;
    if (d == 0) return null;
    return n / d;
  } catch (_) {
    return double.tryParse(v.toString());
  }
}

double? _dmsToDecimal(IfdTag? tag, IfdTag? refTag) {
  if (tag == null) return null;
  try {
    final parts = tag.values.toList();
    if (parts.length < 3) return null;
    final d = _ratioToDouble(parts[0]);
    final m = _ratioToDouble(parts[1]);
    final s = _ratioToDouble(parts[2]);
    if (d == null || m == null || s == null) return null;
    var value = d + m / 60 + s / 3600;
    final ref = refTag?.printable.trim().toUpperCase() ?? '';
    if (ref.startsWith('S') || ref.startsWith('W')) value = -value;
    return value;
  } catch (_) {
    return null;
  }
}

DateTime? _parseExifDate(String? s) {
  if (s == null || s.length < 19) return null;
  final normalized = '${s.substring(0, 10).replaceAll(':', '-')}T${s.substring(11, 19)}';
  return DateTime.tryParse(normalized);
}

/// 파일 앞부분만 읽어 EXIF 파싱 (대용량 사진도 빠르게)
Future<List<int>> _readHead(String path, [int maxBytes = 512 * 1024]) async {
  final out = <int>[];
  await for (final chunk in File(path).openRead(0, maxBytes)) {
    out.addAll(chunk);
  }
  return out;
}

Future<PhotoItem> _readPhotoFile(String path, String name) async {
  List<int> bytes = const [];
  try {
    bytes = await _readHead(path);
  } catch (_) {}
  return _photoFromBytes(bytes, name, path: path);
}

Future<PhotoItem> _photoFromBytes(List<int> bytes, String name,
    {String path = '',
    String uri = '',
    String? thumbPath,
    DateTime? fallbackDate,
    double? nativeLat,
    double? nativeLng,
    String? nativeDate}) async {
  double? lat = nativeLat;
  double? lng = nativeLng;
  DateTime? takenAt = _parseExifDate(nativeDate);
  if (lat == null || takenAt == null) {
    try {
      final tags = await readExifFromBytes(bytes);
      lat ??= _dmsToDecimal(tags['GPS GPSLatitude'], tags['GPS GPSLatitudeRef']);
      lng ??=
          _dmsToDecimal(tags['GPS GPSLongitude'], tags['GPS GPSLongitudeRef']);
      takenAt ??= _parseExifDate(
        tags['EXIF DateTimeOriginal']?.printable ??
            tags['Image DateTime']?.printable,
      );
    } catch (_) {}
  }
  if (lat == 0 && lng == 0) {
    lat = null;
    lng = null;
  }
  CityInfo? place;
  double? km;
  if (lat != null && lng != null) {
    final near = nearestCity(lat, lng);
    place = near.city;
    km = near.km;
  }
  return PhotoItem(
    path: path,
    uri: uri,
    thumbPath: thumbPath,
    name: name,
    lat: lat,
    lng: lng,
    takenAt: takenAt ?? fallbackDate,
    place: place,
    distanceKm: km,
  );
}

/// GPS 없는 사진 위치 추천: 1) 파일명에 도시/나라명 2) 촬영시간이 가까운 GPS 사진
void computeRecommendations(List<PhotoItem> photos) {
  final withGps = photos.where((p) => p.hasGps && p.place != null).toList();
  for (final p in photos) {
    if (p.place != null) continue;
    // 파일명 단서
    for (final c in kCities) {
      if (p.name.contains(c.city)) {
        p.recommended = c;
        p.recommendReason = '파일명에 "${c.city}"';
        break;
      }
    }
    if (p.recommended != null) continue;
    // 촬영시간 단서 (72시간 이내 가장 가까운 GPS 사진)
    if (p.takenAt != null && withGps.isNotEmpty) {
      PhotoItem? best;
      Duration? bestDiff;
      for (final g in withGps) {
        if (g.takenAt == null) continue;
        final diff = g.takenAt!.difference(p.takenAt!).abs();
        if (bestDiff == null || diff < bestDiff) {
          bestDiff = diff;
          best = g;
        }
      }
      if (best != null && bestDiff != null && bestDiff.inHours <= 72) {
        p.recommended = best.place;
        p.recommendReason =
            '촬영시간이 가까운 사진 (${bestDiff.inHours}시간 차이)';
      }
    }
  }
}

List<PhotoItem> _samplePhotos() {
  final samples = <(String, double, double, Color, IconData, DateTime?)>[
    ('퀸스타운 호수.jpg', -45.0312, 168.6626, const Color(0xFFA8D8EA), Icons.landscape, DateTime(2026, 11, 30)),
    ('와나카 나무.jpg', -44.7032, 169.1321, const Color(0xFFB8E6C8), Icons.park, DateTime(2026, 12, 1)),
    ('테카포 별.jpg', -44.0047, 170.4776, const Color(0xFFC3B2E8), Icons.nightlight_round, DateTime(2026, 11, 29)),
    ('오클랜드 항구.jpg', -36.8485, 174.7633, const Color(0xFF9FD8D0), Icons.sailing, DateTime(2026, 11, 27)),
    ('그린델발트.jpg', 46.6244, 8.0414, const Color(0xFFBFE3B4), Icons.terrain, DateTime(2026, 2, 25)),
    ('체르마트 마터호른.jpg', 46.0207, 7.7491, const Color(0xFFD6EAF8), Icons.filter_hdr, DateTime(2026, 3, 2)),
    ('제네바 호수.jpg', 46.2044, 6.1432, const Color(0xFFAED6F1), Icons.waves, DateTime(2026, 3, 5)),
    ('산토리니 이아.jpg', 36.4618, 25.3753, const Color(0xFFF9D5E5), Icons.wb_sunny, DateTime(2026, 1, 10)),
    ('아테네 아크로폴리스.jpg', 37.9715, 23.7267, const Color(0xFFFDEBD0), Icons.account_balance, DateTime(2026, 12, 20)),
    ('교토 골목.jpg', 35.0116, 135.7681, const Color(0xFFF5CBA7), Icons.temple_buddhist, DateTime(2026, 4, 3)),
    ('도쿄 타워.jpg', 35.6586, 139.7454, const Color(0xFFFADBD8), Icons.location_city, DateTime(2026, 4, 6)),
    ('서울 한강.jpg', 37.5285, 126.9327, const Color(0xFFD5F5E3), Icons.landscape, DateTime(2026, 5, 10)),
    ('스크린샷.png', 0, 0, const Color(0xFFEAEDED), Icons.screenshot_monitor, null),
  ];
  final items = samples.map((s) {
    if (s.$2 == 0 && s.$3 == 0) {
      return PhotoItem(path: '', name: s.$1, sampleColor: s.$4, sampleIcon: s.$5);
    }
    final near = nearestCity(s.$2, s.$3);
    return PhotoItem(
      path: '',
      name: s.$1,
      lat: s.$2,
      lng: s.$3,
      takenAt: s.$6,
      place: near.city,
      distanceKm: near.km,
      sampleColor: s.$4,
      sampleIcon: s.$5,
    );
  }).toList();
  computeRecommendations(items);
  return items;
}

class TravelPhotoApp extends StatelessWidget {
  const TravelPhotoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '여행사진 정리',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2FA8A0)),
        scaffoldBackgroundColor: const Color(0xFFFFFBF5),
      ),
      home: const HomePage(),
    );
  }
}

enum OrganizeMode { copy, move }

/// 분류 구조: 나라 > 날짜 / 날짜+나라
enum StructureMode { countryFirst, dateFirst }

/// 폴더명 언어: UI 언어 따름 / 한국어 / English / 日本語
enum FolderLang { followUi, ko, en, ja }

/// 분류 깊이: 나라까지만(기본) / 나라 > 도시
enum DepthMode { countryOnly, countryCity }

const _saf = MethodChannel('pinpiece/saf');

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _picker = ImagePicker();
  List<PhotoItem> _photos = [];
  String? _selectedCountry;
  bool _busy = false;
  bool _isSample = false;
  String? _sourceFolder;
  String? _sourceTreeUri; // SAF 지정 폴더 (영구 권한 저장됨)
  String? _savedTreeUri; // 이전에 허용한 폴더
  String? _savedTreeName;
  OrganizeMode _mode = OrganizeMode.copy;
  StructureMode _structure = StructureMode.countryFirst;
  FolderLang _folderLang = FolderLang.followUi;
  DepthMode _depth = DepthMode.countryOnly; // 기본: 나라까지만

  /// 실제 폴더명 언어 코드
  String get _folderLangCode => switch (_folderLang) {
        FolderLang.followUi => _s.lang,
        FolderLang.ko => 'ko',
        FolderLang.en => 'en',
        FolderLang.ja => 'ja',
      };

  /// 폴더명 언어 기준 문자열 (루트 폴더명·위치 없음 등)
  AppStrings get _fs => AppStrings(_folderLangCode);
  // 대표사진: 키 '나라' / '나라/여행' / '나라/여행/도시' → 사진 경로(샘플은 이름)
  final Map<String, String> _covers = {};
  // 심정 메모: 키 '나라/여행' / '나라/여행/도시' / 'photo:파일명' → 메모
  final Map<String, String> _memos = {};
  bool _showRoute = false;
  // 기간 필터: null=전체, 아니면 시작~종료 구간만 분류 대상
  DateTimeRange? _period;
  String _periodLabel = '전체 기간';

  List<PhotoItem> get _visiblePhotos {
    if (_period == null) return _photos;
    final start = DateTime(_period!.start.year, _period!.start.month, _period!.start.day);
    final end = DateTime(_period!.end.year, _period!.end.month, _period!.end.day, 23, 59, 59);
    return _photos
        .where((p) => p.takenAt != null && !p.takenAt!.isBefore(start) && !p.takenAt!.isAfter(end))
        .toList();
  }

  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now,
      initialDateRange: _period,
      helpText: '분류할 기간 선택',
    );
    if (picked != null) {
      setState(() {
        _period = picked;
        _periodLabel =
            '${picked.start.year}-${picked.start.month.toString().padLeft(2, '0')}-${picked.start.day.toString().padLeft(2, '0')} ~ '
            '${picked.end.year}-${picked.end.month.toString().padLeft(2, '0')}-${picked.end.day.toString().padLeft(2, '0')}';
      });
    }
  }
  AppStrings _s = const AppStrings('ko');

  @override
  void initState() {
    super.initState();
    _loadSavedFolder();
    _loadSettings();
  }

  Future<File> _settingsFile() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/settings.json');

  Future<void> _loadSettings() async {
    try {
      final f = await _settingsFile();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        final ui = m['uiLang'] as String?;
        if (ui != null && AppStrings.supported.contains(ui)) {
          _s = AppStrings(ui);
        }
        _folderLang = FolderLang.values.firstWhere(
            (e) => e.name == m['folderLang'],
            orElse: () => FolderLang.followUi);
        _depth = DepthMode.values.firstWhere((e) => e.name == m['depth'],
            orElse: () => DepthMode.countryOnly);
        _structure = StructureMode.values.firstWhere(
            (e) => e.name == m['structure'],
            orElse: () => StructureMode.countryFirst);
      });
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    try {
      final f = await _settingsFile();
      await f.writeAsString(jsonEncode({
        'uiLang': _s.lang,
        'folderLang': _folderLang.name,
        'depth': _depth.name,
        'structure': _structure.name,
      }));
    } catch (_) {}
  }

  Future<void> _loadSavedFolder() async {
    try {
      final saved = await _saf.invokeMapMethod<String, dynamic>('savedFolder');
      if (saved != null && mounted) {
        setState(() {
          _savedTreeUri = saved['treeUri'] as String?;
          _savedTreeName = saved['name'] as String?;
        });
      }
    } catch (_) {}
  }

  void _setPhotos(List<PhotoItem> items,
      {required bool sample, String? folder, String? treeUri}) {
    computeRecommendations(items);
    _assignTrips(items);
    setState(() {
      _photos = items;
      _isSample = sample;
      _sourceFolder = folder;
      _sourceTreeUri = treeUri;
      _selectedCountry = null;
    });
  }

  /// 여행 묶음: 날짜 간격 21일 초과면 다른 여행 (나라가 바뀌어도 이어지면 한 여행).
  /// 예: 스위스 2월 말~3월 초 연속 여행은 한 묶음 → 26.2_스위스 한 폴더로 머지.
  /// 같은 나라를 1월과 12월에 따로 다녀오면 별도 묶음 → 26.1_그리스 / 26.12_그리스.
  void _assignTrips(List<PhotoItem> items) {
    String ym(DateTime d) =>
        '${d.year % 100}.${d.month}';
    final placed = items.where((p) => p.place != null).toList();
    final dated = placed.where((p) => p.takenAt != null).toList()
      ..sort((a, b) => a.takenAt!.compareTo(b.takenAt!));
    // 여행 id 부여
    final tripOf = <PhotoItem, int>{};
    var tripId = -1;
    DateTime? prev;
    for (final p in dated) {
      if (prev == null || p.takenAt!.difference(prev).inDays > 21) tripId++;
      tripOf[p] = tripId;
      prev = p.takenAt;
    }
    // (여행, 나라) 구간 시작일
    final segStart = <String, DateTime>{};
    for (final p in dated) {
      final key = '${tripOf[p]}/${p.place!.country}';
      final cur = segStart[key];
      if (cur == null || p.takenAt!.isBefore(cur)) segStart[key] = p.takenAt!;
    }
    // 같은 라벨 구간이 둘 이상이면 시작일 표기로 구분
    final labelCount = <String, int>{};
    segStart.forEach((key, d) {
      final country = key.split('/').sublist(1).join('/');
      final label = '${ym(d)}_$country';
      labelCount[label] = (labelCount[label] ?? 0) + 1;
    });
    for (final p in dated) {
      final d = segStart['${tripOf[p]}/${p.place!.country}']!;
      p.tripLabel = ym(d);
      final label = '${ym(d)}_${p.place!.country}';
      p.segmentDate =
          (labelCount[label] ?? 0) > 1 ? '${ym(d)}.${d.day}' : ym(d);
    }
    // 날짜 없는 사진: 같은 도시 구간 우선, 없으면 같은 나라 첫 구간, 없으면 날짜 미상
    for (final p in placed.where((p) => p.takenAt == null)) {
      final sameCity = dated.where(
          (q) => q.place!.city == p.place!.city && q.place!.country == p.place!.country);
      final sameCountry =
          dated.where((q) => q.place!.country == p.place!.country);
      final ref = sameCity.isNotEmpty
          ? sameCity.first
          : (sameCountry.isNotEmpty ? sameCountry.first : null);
      if (ref != null) {
        p.tripLabel = ref.tripLabel;
        p.segmentDate = ref.segmentDate;
      } else {
        p.tripLabel = null;
        p.segmentDate = null;
      }
    }
  }

  String _coverKeyOf(PhotoItem p) =>
      p.uri.isNotEmpty ? p.uri : (p.path.isNotEmpty ? p.path : p.name);
  bool _isCover(PhotoItem p) => _covers.values.contains(_coverKeyOf(p));

  Future<void> _chooseCover(PhotoItem photo) async {
    if (photo.place == null) {
      _toast('위치가 분류된 사진만 대표사진으로 지정할 수 있어요.');
      return;
    }
    final country = photo.countryOf(_folderLangCode, _fs);
    final trip = photo.tripLabel ?? _fs.unknownDate;
    final city = photo.cityOf(_folderLangCode, _fs);
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('⭐ 대표사진으로 지정',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ),
          ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: Text('$country 나라 대표사진'),
              onTap: () => Navigator.pop(ctx, country)),
          ListTile(
              leading: const Icon(Icons.flight_takeoff),
              title: Text('$trip 대표사진'),
              onTap: () => Navigator.pop(ctx, '$country/$trip')),
          ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text('$city 도시 대표사진'),
              onTap: () => Navigator.pop(ctx, '$country/$trip/$city')),
          const Divider(),
          ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('이 사진에 심정 메모 남기기'),
              onTap: () => Navigator.pop(ctx, 'memo')),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (chosen == 'memo') {
      await _editMemo('photo:${photo.name}', photo.name);
      return;
    }
    if (chosen != null) {
      setState(() => _covers[chosen] = _coverKeyOf(photo));
      _toast('⭐ $chosen 대표사진으로 지정했어요');
    }
  }

  Future<void> _editMemo(String key, String title) async {
    final controller = TextEditingController(text: _memos[key] ?? '');
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('💌 $title'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: const InputDecoration(
              hintText: '그때의 심정을 적어보세요', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('저장')),
        ],
      ),
    );
    if (saved != null) {
      setState(() {
        if (saved.trim().isEmpty) {
          _memos.remove(key);
        } else {
          _memos[key] = saved.trim();
        }
      });
    }
  }

  /// 여행 안 도시들을 첫 촬영일 순으로 이은 이동 경로
  String _routeOf(Map<String, List<PhotoItem>> cities) {
    final entries = cities.entries.toList()
      ..sort((a, b) {
        DateTime firstOf(List<PhotoItem> l) => l
            .map((p) => p.takenAt)
            .whereType<DateTime>()
            .fold(DateTime(9999), (x, y) => x.isBefore(y) ? x : y);
        return firstOf(a.value).compareTo(firstOf(b.value));
      });
    // 나라까지만 분류면 도시 키가 비어 있어 사진에서 도시명을 뽑는다
    final names = <String>[];
    for (final e in entries) {
      if (e.key.isNotEmpty) {
        names.add(e.key);
      } else {
        final sorted = [...e.value]
          ..sort((a, b) => (a.takenAt ?? DateTime(9999))
              .compareTo(b.takenAt ?? DateTime(9999)));
        for (final photo in sorted) {
          final name = photo.cityOf(_folderLangCode, _fs);
          if (!names.contains(name)) names.add(name);
        }
      }
    }
    return names.join(' → ');
  }

  /// 사진 GPS를 읽으려면 ACCESS_MEDIA_LOCATION 권한이 필요해요.
  /// 없으면 이유를 짧게 안내하고 시스템 권한 창을 띄웁니다.
  Future<void> _ensureMediaLocation() async {
    try {
      final has = await _saf.invokeMethod<bool>('hasMediaLocation') ?? true;
      if (has || !mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_s.mediaLocationTitle),
          content: Text(_s.mediaLocationBody),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(_s.later)),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(_s.allow)),
          ],
        ),
      );
      if (go != true) {
        _toast(_s.mediaLocationDenied);
        return;
      }
      final granted =
          await _saf.invokeMethod<bool>('ensureMediaLocation') ?? false;
      if (!granted) _toast(_s.mediaLocationDenied);
    } catch (_) {}
  }

  Future<void> _pickPhotos() async {
    await _ensureMediaLocation();
    setState(() => _busy = true);
    try {
      final files = await _picker.pickMultiImage();
      if (files.isEmpty) return;
      final items = <PhotoItem>[];
      for (final f in files) {
        items.add(await _readPhotoFile(f.path, f.name));
      }
      _setPhotos(items, sample: false);
    } catch (e) {
      _toast('사진을 불러오지 못했어요: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 폴더 불러오기: 이전에 허용한 폴더가 있으면 권한 창 없이 바로 재사용.
  /// [forcePick]이면 새 폴더를 지정 (이때만 시스템 권한 창이 뜸, 이후 영구 유지).
  Future<void> _pickFolder({bool forcePick = false}) async {
    await _ensureMediaLocation();
    setState(() => _busy = true);
    try {
      String? treeUri = forcePick ? null : _savedTreeUri;
      String? folderName = forcePick ? null : _savedTreeName;
      if (treeUri == null) {
        final picked =
            await _saf.invokeMapMethod<String, dynamic>('pickFolder');
        if (picked == null) return;
        treeUri = picked['treeUri'] as String;
        folderName = picked['name'] as String?;
        _savedTreeUri = treeUri;
        _savedTreeName = folderName;
      }
      final list = await _saf.invokeListMethod<dynamic>(
          'listPhotos', {'treeUri': treeUri});
      if (list == null || list.isEmpty) {
        _toast('이 폴더에서 사진을 찾지 못했어요. 다른 폴더를 지정해 보세요.');
        return;
      }
      final items = <PhotoItem>[];
      for (final raw in list) {
        final m = Map<String, dynamic>.from(raw as Map);
        final uri = m['uri'] as String;
        final name = m['name'] as String;
        List<int> head = const [];
        String? thumb;
        double? nativeLat;
        double? nativeLng;
        String? nativeDate;
        try {
          final exif =
              await _saf.invokeMapMethod<String, dynamic>('readExif', {'uri': uri});
          nativeLat = (exif?['lat'] as num?)?.toDouble();
          nativeLng = (exif?['lng'] as num?)?.toDouble();
          nativeDate = exif?['date'] as String?;
        } catch (_) {}
        if (nativeLat == null || nativeDate == null) {
          try {
            head = await _saf.invokeMethod<Uint8List>(
                    'readHead', {'uri': uri, 'maxBytes': 512 * 1024}) ??
                const [];
          } catch (_) {}
        }
        try {
          thumb = await _saf.invokeMethod<String>('thumbnail', {'uri': uri});
        } catch (_) {}
        final modified = (m['modified'] as num?)?.toInt() ?? 0;
        items.add(await _photoFromBytes(head, name,
            uri: uri,
            thumbPath: thumb,
            nativeLat: nativeLat,
            nativeLng: nativeLng,
            nativeDate: nativeDate,
            fallbackDate: modified > 0
                ? DateTime.fromMillisecondsSinceEpoch(modified)
                : null));
      }
      _setPhotos(items,
          sample: false, folder: folderName ?? '지정 폴더', treeUri: treeUri);
      _toast('${items.length}장을 불러왔어요');
    } catch (e) {
      _toast('폴더를 읽지 못했어요. 사진 선택하기를 이용해 보세요. ($e)');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleSample() {
    if (_isSample && _photos.isNotEmpty) {
      setState(() {
        _photos = [];
        _isSample = false;
        _selectedCountry = null;
      });
    } else {
      _setPhotos(_samplePhotos(), sample: true);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// 날짜+나라 구조의 구간 이름 (폴더명 언어 적용). 예: 26.1_Greece
  String _segmentName(PhotoItem p) =>
      '${p.segmentDate ?? _fs.unknownDate}_${p.countryOf(_folderLangCode, _fs)}';

  /// 구조·깊이에 따른 그룹핑. 도시 단계 키가 ''이면 나라까지만 분류.
  /// countryFirst: 나라 → 날짜(26.1) → (도시) / dateFirst: 날짜_나라(26.1_그리스) → (도시)
  Map<String, Map<String, Map<String, List<PhotoItem>>>> get _grouped {
    final result = <String, Map<String, Map<String, List<PhotoItem>>>>{};
    String cityKey(PhotoItem p) => _depth == DepthMode.countryCity
        ? p.cityOf(_folderLangCode, _fs)
        : '';
    for (final p in _visiblePhotos) {
      if (_structure == StructureMode.countryFirst || p.place == null) {
        result
            .putIfAbsent(p.countryOf(_folderLangCode, _fs), () => {})
            .putIfAbsent(p.tripLabel ?? _fs.unknownDate, () => {})
            .putIfAbsent(cityKey(p), () => [])
            .add(p);
      } else {
        result
            .putIfAbsent(_segmentName(p), () => {})
            .putIfAbsent('', () => {})
            .putIfAbsent(cityKey(p), () => [])
            .add(p);
      }
    }
    // 날짜순 정렬 (26.1 < 26.2 < 26.12)
    int dateKey(String label) {
      final m = RegExp(r'^(\d+)\.(\d+)').firstMatch(label);
      if (m == null) return 999999;
      return int.parse(m.group(1)!) * 100 + int.parse(m.group(2)!);
    }

    final sorted = result.entries.toList()
      ..sort((a, b) {
        if (a.key == _fs.noLocation) return 1;
        if (b.key == _fs.noLocation) return -1;
        final ka = _structure == StructureMode.dateFirst ? dateKey(a.key) : 0;
        final kb = _structure == StructureMode.dateFirst ? dateKey(b.key) : 0;
        if (ka != kb) return ka.compareTo(kb);
        return a.key.compareTo(b.key);
      });
    return {for (final e in sorted) e.key: e.value};
  }

  bool _hasCoverStar(String section, [String? trip, String? city]) {
    return _covers.keys.any((k) =>
        k == section ||
        (trip != null && trip.isNotEmpty && k.endsWith('/$trip')) ||
        (city != null && k.endsWith('/$city')));
  }

  /// 선택한 구조·깊이·폴더명 언어에 따른 대상 폴더 경로 조각 (루트 폴더 포함)
  List<String> _destSegments(PhotoItem p) {
    final country = p.countryOf(_folderLangCode, _fs);
    final city = p.cityOf(_folderLangCode, _fs);
    final withCity = _depth == DepthMode.countryCity;
    if (_structure == StructureMode.countryFirst) {
      return [
        _fs.rootFolder,
        country,
        p.tripLabel ?? _fs.unknownDate,
        if (withCity) city,
      ];
    }
    return [_fs.rootFolder, _segmentName(p), if (withCity) city];
  }

  String get _structureDescription {
    final cityPart = _depth == DepthMode.countryCity
        ? '/${cityNameIn('아테네', _folderLangCode)}'
        : '';
    final greece = countryNameIn('그리스', _folderLangCode);
    return _structure == StructureMode.countryFirst
        ? '${_fs.rootFolder}/$greece/26.1$cityPart'
        : '${_fs.rootFolder}/26.1_$greece$cityPart';
  }

  Future<void> _organize() async {
    final targets = _visiblePhotos
        .where((p) => (p.path.isNotEmpty || p.uri.isNotEmpty) && p.place != null)
        .toList();
    if (targets.isEmpty) {
      _toast(_isSample
          ? '샘플은 실제 파일이 없어 정리할 수 없어요. 사진을 선택해 보세요.'
          : '정리할 사진이 없어요. 위치가 분류된 사진이 필요합니다.');
      return;
    }
    final modeLabel = _mode == OrganizeMode.copy ? _s.copy : _s.move;
    final where = _sourceTreeUri != null
        ? '지정 폴더(${_sourceFolder ?? ''}) 안'
        : '앱 폴더 안';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_s.organize} ($modeLabel)'),
        content: Text(
            '${targets.length}장을 $where 아래 구조로 $modeLabel할까요?\n\n$_structureDescription/'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(modeLabel)),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    var done = 0;
    var failed = 0;
    String? firstError;
    // 앱 폴더 fallback 준비
    final appBase = (await getExternalStorageDirectory())?.path ??
        (await getApplicationDocumentsDirectory()).path;
    var usedFallback = false;

    Future<bool> organizeOne(PhotoItem p, {required bool toAppFolder}) async {
      final segments = _destSegments(p);
      if (!toAppFolder && _sourceTreeUri != null) {
        final destDir = await _saf.invokeMethod<String>('ensureDir',
            {'treeUri': _sourceTreeUri, 'segments': segments});
        final src = p.uri.isNotEmpty ? p.uri : p.path;
        if (_mode == OrganizeMode.copy) {
          await _saf.invokeMethod<String>(
              'copyTo', {'src': src, 'destDirUri': destDir, 'name': p.name});
        } else {
          final moved = await _saf.invokeMethod<String>('moveTo', {
            'src': src,
            'treeUri': _sourceTreeUri,
            'destDirUri': destDir,
            'name': p.name
          });
          if (moved != null) p.uri = moved;
        }
        return true;
      }
      // 파일 시스템 (앱 폴더) 경로
      final destDir = Directory('$appBase/${segments.join('/')}');
      await destDir.create(recursive: true);
      var dest = '${destDir.path}/${p.name}';
      var n = 1;
      while (await File(dest).exists()) {
        final dot = p.name.lastIndexOf('.');
        final stem = dot > 0 ? p.name.substring(0, dot) : p.name;
        final ext = dot > 0 ? p.name.substring(dot) : '';
        dest = '${destDir.path}/$stem (${n++})$ext';
      }
      if (p.uri.isNotEmpty) {
        // SAF 원본 → 앱 폴더로 복사 (원본 삭제는 하지 않음)
        final bytes = await _saf.invokeMethod<Uint8List>(
            'readHead', {'uri': p.uri, 'maxBytes': 200 * 1024 * 1024});
        if (bytes == null) throw Exception('원본을 읽을 수 없어요');
        await File(dest).writeAsBytes(bytes);
      } else if (_mode == OrganizeMode.copy || toAppFolder) {
        await File(p.path).copy(dest);
      } else {
        try {
          await File(p.path).rename(dest);
        } catch (_) {
          await File(p.path).copy(dest);
          await File(p.path).delete();
        }
        p.path = dest;
      }
      return true;
    }

    for (final p in targets) {
      try {
        await organizeOne(p, toAppFolder: false);
        done++;
      } catch (e) {
        firstError ??= e.toString();
        // 지정 폴더 쓰기 실패 시 앱 폴더로 복사 fallback
        try {
          await organizeOne(p, toAppFolder: true);
          done++;
          usedFallback = true;
        } catch (e2) {
          failed++;
          firstError = e2.toString();
        }
      }
    }
    // 대표사진 _대표사진 파일 복사 (구조에 맞는 폴더에)
    for (final p in targets.where(_isCover)) {
      try {
        final segments = _destSegments(p);
        final dot = p.name.lastIndexOf('.');
        final ext = dot > 0 ? p.name.substring(dot) : '.jpg';
        if (_sourceTreeUri != null && !usedFallback) {
          final destDir = await _saf.invokeMethod<String>('ensureDir',
              {'treeUri': _sourceTreeUri, 'segments': segments});
          await _saf.invokeMethod<String>('copyTo', {
            'src': p.uri.isNotEmpty ? p.uri : p.path,
            'destDirUri': destDir,
            'name': '_대표사진$ext'
          });
        } else if (p.path.isNotEmpty) {
          final dir = Directory('$appBase/${segments.join('/')}');
          await dir.create(recursive: true);
          await File(p.path).copy('${dir.path}/_대표사진$ext');
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _busy = false);
    final destDesc = usedFallback
        ? '앱 폴더($appBase/${_fs.rootFolder})'
        : (_sourceTreeUri != null
            ? '지정 폴더 안 ${_fs.rootFolder}'
            : '앱 폴더($appBase/${_fs.rootFolder})');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(failed == 0 ? '정리 완료' : '정리 결과'),
        content: Text(
            '$done장 $modeLabel 완료${failed > 0 ? ', $failed장 실패' : ''}\n\n위치: $destDesc\n구조: $_structureDescription'
            '${usedFallback ? '\n\n지정 폴더에 쓸 수 없어 앱 폴더로 복사했어요.' : ''}'
            '${failed > 0 && firstError != null ? '\n\n실패 이유: $firstError' : ''}'),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('확인')),
        ],
      ),
    );
  }

  Future<void> _placeManually(PhotoItem photo) async {
    final chosen = await showModalBottomSheet<CityInfo>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _PlacePickerSheet(photo: photo, strings: _s),
    );
    if (chosen != null) {
      setState(() {
        photo.place = chosen;
        photo.recommended = null;
        _assignTrips(_photos);
      });
      _toast('${photo.name} → ${countryNameIn(chosen.country, _folderLangCode)} ${cityNameIn(chosen.city, _folderLangCode)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _grouped;
    final sections = grouped.keys.toList();
    final countries =
        _visiblePhotos.map((p) => p.countryOf(_folderLangCode, _fs)).toSet().toList()
          ..sort((a, b) {
            if (a == _fs.noLocation) return 1;
            if (b == _fs.noLocation) return -1;
        return a.compareTo(b);
      });
    bool sectionMatches(String section) =>
        _selectedCountry == null ||
        section == _selectedCountry ||
        section.endsWith('_$_selectedCountry');
    final visible = sections.where(sectionMatches).toList();
    final gpsCount = _visiblePhotos.where((p) => p.hasGps).length;
    final recommendCount = _visiblePhotos.where((p) => p.recommended != null).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_s.appTitle, style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFFFFFBF5),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.language),
            onSelected: (v) {
              setState(() => _s = AppStrings(v));
              _saveSettings();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'ko', child: Text('한국어')),
              PopupMenuItem(value: 'en', child: Text('English')),
              PopupMenuItem(value: 'ja', child: Text('日本語')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            color: const Color(0xFFE6F4F1),
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_s.headline,
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.bold, height: 1.3)),
                  const SizedBox(height: 8),
                  Text(_s.privacyNote, style: const TextStyle(color: Colors.black54)),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _pickFolder(),
                    icon: const Icon(Icons.folder_open),
                    label: Text(_busy
                        ? _s.sorting
                        : (_savedTreeUri != null
                            ? '폴더 불러오기 (${_savedTreeName ?? '지정 폴더'})'
                            : _s.pickFolder)),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  if (_savedTreeUri != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _busy ? null : () => _pickFolder(forcePick: true),
                        child: const Text('다른 폴더 지정하기'),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _pickPhotos,
                          icon: const Icon(Icons.photo_library),
                          label: Text(_s.pickPhotos),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape:
                                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: _busy ? null : _toggleSample,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(_isSample && _photos.isNotEmpty ? '샘플 닫기' : _s.sample),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_photos.isEmpty) ...[
            const SizedBox(height: 40),
            const Icon(Icons.map_outlined, size: 64, color: Color(0xFF2FA8A0)),
            const SizedBox(height: 12),
            Center(
              child: Text(_s.empty,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.black54, height: 1.5)),
            ),
          ] else ...[
            const SizedBox(height: 18),
            Text(
              '${_isSample ? '샘플 ' : ''}${_visiblePhotos.length}장${_period != null ? ' (전체 ${_photos.length}장 중)' : ''} · GPS $gpsCount장 · '
              '${countries.where((c) => c != _fs.noLocation).length}개 나라'
              '${recommendCount > 0 ? ' · 추천 $recommendCount장' : ''}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            if (_sourceFolder != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_sourceFolder!,
                    style: const TextStyle(color: Colors.black45, fontSize: 12)),
              ),
            const SizedBox(height: 6),
            Text('${_s.tapToPlace} · 길게 누르면 ⭐ 대표사진 지정', style: const TextStyle(color: Colors.black45, fontSize: 13)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(_s.all),
                  selected: _selectedCountry == null,
                  onSelected: (_) => setState(() => _selectedCountry = null),
                ),
                for (final c in countries)
                  ChoiceChip(
                    label: Text(
                        '$c ${_visiblePhotos.where((p) => p.countryOf(_folderLangCode, _fs) == c).length}'),
                    selected: _selectedCountry == c,
                    onSelected: (sel) => setState(() => _selectedCountry = sel ? c : null),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(
                label: const Text('전체 기간'),
                selected: _period == null,
                onSelected: (_) => setState(() {
                  _period = null;
                  _periodLabel = '전체 기간';
                }),
              ),
              ChoiceChip(
                label: const Text('지난 7일'),
                selected: _periodLabel == '지난 7일',
                onSelected: (_) => setState(() {
                  final now = DateTime.now();
                  _period = DateTimeRange(
                      start: now.subtract(const Duration(days: 7)), end: now);
                  _periodLabel = '지난 7일';
                }),
              ),
              ChoiceChip(
                label: const Text('지난 1달'),
                selected: _periodLabel == '지난 1달',
                onSelected: (_) => setState(() {
                  final now = DateTime.now();
                  _period = DateTimeRange(
                      start: DateTime(now.year, now.month - 1, now.day), end: now);
                  _periodLabel = '지난 1달';
                }),
              ),
              ActionChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: Text(_period != null &&
                        _periodLabel != '지난 7일' &&
                        _periodLabel != '지난 1달'
                    ? _periodLabel
                    : '날짜 구간 설정'),
                onPressed: _pickPeriod,
              ),
            ]),
            if (_period != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('📅 $_periodLabel 사진만 분류해요 (날짜 없는 사진 제외)',
                    style: const TextStyle(color: Colors.black54, fontSize: 13)),
              ),
            const SizedBox(height: 6),
            Row(children: [
              const Icon(Icons.route_outlined, size: 18, color: Color(0xFF2FA8A0)),
              const SizedBox(width: 6),
              const Text('이동 경로 보기'),
              Switch(
                value: _showRoute,
                onChanged: (v) => setState(() => _showRoute = v),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              const Text('분류 구조', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(width: 10),
              SegmentedButton<StructureMode>(
                segments: const [
                  ButtonSegment(
                      value: StructureMode.countryFirst, label: Text('나라 > 날짜')),
                  ButtonSegment(
                      value: StructureMode.dateFirst, label: Text('날짜+나라')),
                ],
                selected: {_structure},
                onSelectionChanged: (v) {
                  setState(() => _structure = v.first);
                  _saveSettings();
                },
              ),
            ]),
            const SizedBox(height: 6),
            Text('예: $_structureDescription',
                style: const TextStyle(color: Colors.black54, fontSize: 13)),
            const SizedBox(height: 10),
            Row(children: [
              Text(_s.depth, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(width: 10),
              SegmentedButton<DepthMode>(
                segments: [
                  ButtonSegment(
                      value: DepthMode.countryOnly, label: Text(_s.countryOnly)),
                  ButtonSegment(
                      value: DepthMode.countryCity, label: Text(_s.countryCity)),
                ],
                selected: {_depth},
                onSelectionChanged: (v) {
                  setState(() => _depth = v.first);
                  _saveSettings();
                },
              ),
            ]),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_s.folderLang,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  ChoiceChip(
                    label: Text(_s.followUi),
                    selected: _folderLang == FolderLang.followUi,
                    onSelected: (_) {
                      setState(() => _folderLang = FolderLang.followUi);
                      _saveSettings();
                    },
                  ),
                  for (final (mode, label) in const [
                    (FolderLang.ko, '한국어'),
                    (FolderLang.en, 'English'),
                    (FolderLang.ja, '日本語'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _folderLang == mode,
                      onSelected: (_) {
                        setState(() => _folderLang = mode);
                        _saveSettings();
                      },
                    ),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Text(_s.folderPreview,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 6),
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Color(0xFFE8E2D9)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.folder, color: Color(0xFFF2B84B), size: 20),
                      const SizedBox(width: 6),
                      Text(_fs.rootFolder, style: const TextStyle(fontWeight: FontWeight.bold)),
                    ]),
                    for (final c in sections) ...[
                      Padding(
                        padding: const EdgeInsets.only(left: 22, top: 6),
                        child: Row(children: [
                          const Icon(Icons.folder, color: Color(0xFFF2B84B), size: 18),
                          const SizedBox(width: 6),
                          Text(
                              _depth == DepthMode.countryOnly &&
                                      _structure == StructureMode.dateFirst
                                  ? '$c  (${grouped[c]!.values.expand((t) => t.values).expand((l) => l).length})'
                                  : c,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                        ]),
                      ),
                      for (final trip in grouped[c]!.entries) ...[
                        if (trip.key.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 48, top: 5),
                          child: Row(children: [
                            const Icon(Icons.flight_takeoff,
                                color: Color(0xFF2FA8A0), size: 16),
                            const SizedBox(width: 6),
                            Text(
                                '${trip.key}${_depth == DepthMode.countryOnly ? '  (${trip.value.values.expand((l) => l).length})' : ''}${_hasCoverStar(c, trip.key) ? ' ⭐' : ''}',
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                          ]),
                        ),
                        for (final entry
                            in trip.value.entries.where((e) => e.key.isNotEmpty))
                          Padding(
                            padding: EdgeInsets.only(left: trip.key.isEmpty ? 48 : 74, top: 3),
                            child: Row(children: [
                              const Icon(Icons.folder_open,
                                  color: Color(0xFFF6CE7A), size: 16),
                              const SizedBox(width: 6),
                              Text(
                                  '${entry.key}  (${entry.value.length})${_hasCoverStar(c, trip.key, entry.key) ? ' ⭐' : ''}'),
                            ]),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                SegmentedButton<OrganizeMode>(
                  segments: [
                    ButtonSegment(value: OrganizeMode.copy, label: Text(_s.copy)),
                    ButtonSegment(value: OrganizeMode.move, label: Text(_s.move)),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (v) => setState(() => _mode = v.first),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _organize,
                    icon: const Icon(Icons.drive_file_move_outline),
                    label: Text(_s.organize),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            for (final c in visible) ...[
              Row(children: [
                if (_covers[c] != null && _covers[c]!.startsWith('/'))
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(File(_covers[c]!),
                          width: 44, height: 44, fit: BoxFit.cover, cacheWidth: 120),
                    ),
                  ),
                Text(c,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
                if (_covers[c] != null) const Text(' ⭐'),
              ]),
              const SizedBox(height: 8),
              for (final trip in grouped[c]!.entries) ...[
                if (trip.key.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          const Icon(Icons.flight_takeoff,
                              size: 18, color: Color(0xFF2FA8A0)),
                          const SizedBox(width: 4),
                          Text(
                              '${trip.key}${_hasCoverStar(c, trip.key) ? ' ⭐' : ''}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 16)),
                          IconButton(
                            icon: const Icon(Icons.edit_note, size: 20),
                            tooltip: '여행 심정 메모',
                            onPressed: () =>
                                _editMemo('$c/${trip.key}', '$c ${trip.key}'),
                          ),
                        ]),
                        if (_showRoute)
                          Text(_routeOf(trip.value),
                              style: const TextStyle(
                                  color: Color(0xFF2FA8A0), fontSize: 13)),
                        if (_memos['$c/${trip.key}'] != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text('💌 ${_memos['$c/${trip.key}']}',
                                style: const TextStyle(
                                    color: Colors.black54, fontStyle: FontStyle.italic)),
                          ),
                      ]),
                ),
                for (final entry in trip.value.entries) ...[
                if (entry.key.isNotEmpty) ...[
                Row(children: [
                  const Icon(Icons.place, size: 18, color: Color(0xFFE86A92)),
                  const SizedBox(width: 4),
                  Text('${entry.key} · ${entry.value.length}',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  IconButton(
                    icon: const Icon(Icons.edit_note, size: 19),
                    tooltip: '도시 심정 메모',
                    onPressed: () => _editMemo(
                        '$c/${trip.key}/${entry.key}', entry.key),
                  ),
                ]),
                if (_memos['$c/${trip.key}/${entry.key}'] != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('💌 ${_memos['$c/${trip.key}/${entry.key}']}',
                        style: const TextStyle(
                            color: Colors.black54, fontStyle: FontStyle.italic)),
                  ),
                ],
                const SizedBox(height: 8),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: entry.value.length,
                  itemBuilder: (context, i) => _PhotoTile(
                    photo: entry.value[i],
                    strings: _s,
                    folderLangCode: _folderLangCode,
                    isCover: _isCover(entry.value[i]),
                    onTap: () => _placeManually(entry.value[i]),
                    onLongPress: () => _chooseCover(entry.value[i]),
                  ),
                ),
                const SizedBox(height: 18),
                ],
              ],
            ],
          ],
        ],
      ),
    );
  }
}

class _PlacePickerSheet extends StatefulWidget {
  final PhotoItem photo;
  final AppStrings strings;
  const _PlacePickerSheet({required this.photo, required this.strings});

  @override
  State<_PlacePickerSheet> createState() => _PlacePickerSheetState();
}

class _PlacePickerSheetState extends State<_PlacePickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final photo = widget.photo;
    final filtered = _query.isEmpty
        ? kCities
        : kCities
            .where((c) => c.city.contains(_query) || c.country.contains(_query))
            .toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      builder: (ctx, controller) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(photo.name,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(
              photo.place != null
                  ? '현재: ${photo.place!.country} ${photo.place!.city}'
                  : s.noLocation,
              style: const TextStyle(color: Colors.black54),
            ),
            if (photo.recommended != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, photo.recommended),
                icon: const Icon(Icons.auto_awesome),
                label: Text(
                    '${s.applyRecommendation}: ${photo.recommended!.country} ${photo.recommended!.city}'
                    '${photo.recommendReason != null ? ' (${photo.recommendReason})' : ''}'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
            ],
            const SizedBox(height: 14),
            Text(s.choosePlace, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(
              decoration: InputDecoration(
                hintText: s.searchCity,
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                controller: controller,
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final c = filtered[i];
                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.place_outlined, color: Color(0xFFE86A92)),
                    title: Text('${c.city} · ${c.country}'),
                    onTap: () => Navigator.pop(ctx, c),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  final PhotoItem photo;
  final AppStrings strings;
  final String folderLangCode;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool isCover;
  const _PhotoTile(
      {required this.photo,
      required this.strings,
      this.folderLangCode = 'ko',
      required this.onTap,
      this.onLongPress,
      this.isCover = false});

  @override
  Widget build(BuildContext context) {
    final label = photo.place != null
        ? cityNameIn(photo.place!.city, folderLangCode)
        : photo.recommended != null
            ? '${strings.recommended}: ${cityNameIn(photo.recommended!.city, folderLangCode)}'
            : strings.noLocation;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photo.path.isNotEmpty || photo.thumbPath != null)
              Image.file(File(photo.path.isNotEmpty ? photo.path : photo.thumbPath!),
                  fit: BoxFit.cover,
                  cacheWidth: 300,
                  errorBuilder: (_, __, ___) => Container(color: photo.sampleColor))
            else
              Container(
                color: photo.sampleColor,
                child: Icon(photo.sampleIcon, size: 40, color: Colors.white),
              ),
            if (isCover)
              const Positioned(
                top: 6,
                left: 6,
                child: CircleAvatar(
                  radius: 13,
                  backgroundColor: Color(0xFFF2B84B),
                  child: Icon(Icons.star, size: 15, color: Colors.white),
                ),
              ),
            if (photo.recommended != null && photo.place == null)
              const Positioned(
                top: 6,
                right: 6,
                child: CircleAvatar(
                  radius: 13,
                  backgroundColor: Color(0xFFE86A92),
                  child: Icon(Icons.auto_awesome, size: 15, color: Colors.white),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                color: Colors.black.withValues(alpha: 0.45),
                child: Text(label,
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
