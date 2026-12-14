import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

/// 지도 위 한 지점. [label]은 라벨 목록(countryLabels/cityLabels)에서 쓴다.
class MapPin {
  final double lat;
  final double lng;
  final String label;

  /// 라벨 우선순위. 클수록 먼저(겹침에서 살아남고) 낮은 배율에서도 보인다.
  /// 3=방문한 곳, 2=주요 나라/도시, 1=보통, 0=작은 곳.
  final int priority;
  const MapPin(this.lat, this.lng, this.label, {this.priority = 0});
}

/// 오프라인 내장 세계지도.
///
/// `assets/world.json`([{n: 영문명, i: ISO_A2, r: [[[lng, lat], ...] 링들]}])을
/// rootBundle로 한 번만 읽어 캐시하고, 등거리 투영으로 그린다.
/// 방문한 나라([visitedIso], ISO alpha-2)는 민트/틸로 색칠하고,
/// [pins]는 코랄 점으로 찍는다. 핀치 확대/축소·이동 가능하며,
/// [focusIso]가 바뀌면 그 나라로 확대 이동한다.
class WorldMap extends StatefulWidget {
  final Set<String> visitedIso;
  final List<MapPin> pins;
  final List<MapPin> cityLabels;
  final List<MapPin> countryLabels;
  final String? focusIso;

  /// 도시 클릭 시 이 좌표로 애니메이션 이동 (focusIso보다 우선)
  final double? focusLat;
  final double? focusLng;
  final double height;

  const WorldMap({
    super.key,
    required this.visitedIso,
    this.pins = const [],
    this.cityLabels = const [],
    this.countryLabels = const [],
    this.focusIso,
    this.focusLat,
    this.focusLng,
    this.height = 280,
  });

  @override
  State<WorldMap> createState() => _WorldMapState();
}

// ---------------------------------------------------------------------------
// 데이터
// ---------------------------------------------------------------------------

class _Country {
  final String name;

  /// 정규화된 ISO alpha-2. 원본 데이터에서 노르웨이/프랑스는 '-99',
  /// 대만은 'CN-TW'로 들어 있어 여기서 바로잡는다.
  final String iso;

  /// 링 목록. 각 점은 Offset(lng, lat).
  final List<List<Offset>> rings;

  /// 포커스용 경계 (left=minLng, top=minLat, right=maxLng, bottom=maxLat).
  final Rect focusBounds;

  const _Country(this.name, this.iso, this.rings, this.focusBounds);
}

const Map<String, String> _isoByEnglishName = {'Norway': 'NO', 'France': 'FR'};

String _normalizeIso(String name, String raw) {
  if (raw.length == 2) return raw.toUpperCase();
  if (raw.contains('-') && raw != '-99') {
    return raw.split('-').last.toUpperCase();
  }
  return _isoByEnglishName[name] ?? raw;
}

/// 가장 큰 링을 기준으로, 가까운 링들을 이어 붙인 경계.
/// 프랑스령 기아나처럼 멀리 떨어진 영토가 포커스를 망치지 않게 한다.
Rect _focusBoundsOf(List<Rect> ringBounds) {
  var largest = ringBounds.first;
  for (final b in ringBounds) {
    if (b.width * b.height > largest.width * largest.height) largest = b;
  }
  var bounds = largest;
  final included = <Rect>{largest};
  var grew = true;
  while (grew) {
    grew = false;
    final reach = math.max(bounds.width, bounds.height) * 0.6 + 2;
    final zone = bounds.inflate(reach);
    for (final b in ringBounds) {
      if (!included.contains(b) && b.overlaps(zone)) {
        included.add(b);
        bounds = bounds.expandToInclude(b);
        grew = true;
      }
    }
  }
  return bounds;
}

Future<List<_Country>>? _worldCache;

Future<List<_Country>> _loadWorld() {
  return _worldCache ??= () async {
    try {
      final text = await rootBundle.loadString('assets/world.json');
      final decoded = jsonDecode(text) as List<dynamic>;
      final countries = <_Country>[];
      for (final entry in decoded) {
        final map = entry as Map<String, dynamic>;
        final name = map['n'] as String? ?? '';
        final iso = _normalizeIso(name, map['i'] as String? ?? '');
        final rings = <List<Offset>>[];
        final ringBounds = <Rect>[];
        for (final ring in map['r'] as List<dynamic>) {
          final points = <Offset>[];
          var minLng = double.infinity, maxLng = double.negativeInfinity;
          var minLat = double.infinity, maxLat = double.negativeInfinity;
          for (final p in ring as List<dynamic>) {
            final pair = p as List<dynamic>;
            final lng = (pair[0] as num).toDouble();
            final lat = (pair[1] as num).toDouble();
            points.add(Offset(lng, lat));
            minLng = math.min(minLng, lng);
            maxLng = math.max(maxLng, lng);
            minLat = math.min(minLat, lat);
            maxLat = math.max(maxLat, lat);
          }
          if (points.length < 2) continue;
          rings.add(points);
          ringBounds.add(Rect.fromLTRB(minLng, minLat, maxLng, maxLat));
        }
        if (rings.isEmpty) continue;
        countries.add(_Country(name, iso, rings, _focusBoundsOf(ringBounds)));
      }
      return countries;
    } catch (_) {
      _worldCache = null; // 다음 마운트에서 다시 시도할 수 있게
      rethrow;
    }
  }();
}

// ---------------------------------------------------------------------------
// 투영 (등거리)
// ---------------------------------------------------------------------------

const double _latTop = 85;
const double _latBottom = -60; // 남극 대륙은 잘라낸다

class _Projection {
  /// 도(degree)당 픽셀.
  final double k;

  /// (lng=-180, lat=_latTop) 지점의 픽셀 위치.
  final Offset origin;

  const _Projection(this.k, this.origin);

  factory _Projection.fit(Size size) {
    final k = math.min(size.width / 360, size.height / (_latTop - _latBottom));
    final origin = Offset(
      (size.width - 360 * k) / 2,
      (size.height - (_latTop - _latBottom) * k) / 2,
    );
    return _Projection(k, origin);
  }

  Offset project(double lng, double lat) =>
      Offset(origin.dx + (lng + 180) * k, origin.dy + (_latTop - lat) * k);
}

// ---------------------------------------------------------------------------
// 위젯
// ---------------------------------------------------------------------------

const Color _seaColor = Color(0xFFE3F0EE);
const Color _landColor = Color(0xFFF7F0DF);
const Color _visitedColor = Color(0xFF2FA8A0);
const Color _borderColor = Color(0xFFC3CFC6);
const Color _pinColor = Color(0xFFE86A92);

class _WorldMapState extends State<WorldMap>
    with SingleTickerProviderStateMixin {
  final TransformationController _transform = TransformationController();
  late final AnimationController _animController;
  Animation<Matrix4>? _anim;

  // 크기별 Path 캐시 (핀치 중 매 프레임 다시 만들지 않는다)
  Size? _pathSize;
  List<_Country>? _pathSource;
  List<Path> _paths = const [];
  _Projection? _projection;

  String? _appliedFocusKey;
  bool _focusScheduled = false;
  bool _hasFocusedOnce = false;

  @override
  void initState() {
    super.initState();
    _animController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 500),
        )..addListener(() {
          final anim = _anim;
          if (anim != null) _transform.value = anim.value;
        });
  }

  @override
  void dispose() {
    _animController.dispose();
    _transform.dispose();
    super.dispose();
  }

  List<Path> _pathsFor(List<_Country> countries, Size size) {
    if (_pathSize == size && identical(_pathSource, countries)) {
      return _paths;
    }
    final projection = _Projection.fit(size);
    _projection = projection;
    _paths = [
      for (final country in countries)
        () {
          final path = Path();
          for (final ring in country.rings) {
            for (var i = 0; i < ring.length; i++) {
              final p = projection.project(ring[i].dx, ring[i].dy);
              if (i == 0) {
                path.moveTo(p.dx, p.dy);
              } else {
                path.lineTo(p.dx, p.dy);
              }
            }
            path.close();
          }
          return path;
        }(),
    ];
    _pathSize = size;
    _pathSource = countries;
    return _paths;
  }

  Matrix4 _matrixForFocus(List<_Country> countries, String? iso, Size size) {
    if (iso == null) return Matrix4.identity();
    _Country? target;
    for (final c in countries) {
      if (c.iso == iso.toUpperCase()) {
        target = c;
        break;
      }
    }
    if (target == null) return _transform.value.clone();

    final projection = _Projection.fit(size);
    final b = target.focusBounds;
    final topLeft = projection.project(b.left, b.bottom); // bottom=maxLat
    final bottomRight = projection.project(b.right, b.top);
    var rect = Rect.fromPoints(topLeft, bottomRight);
    // 여백 + 최소 크기 보장 (작은 나라도 과하게 확대되지 않게)
    rect = rect.inflate(math.max(rect.width, rect.height) * 0.18 + 4);
    final scale = math
        .min(size.width / rect.width, size.height / rect.height)
        .clamp(1.0, 8.0);
    final center = rect.center;
    final tx = (size.width / 2 - scale * center.dx).clamp(
      size.width - scale * size.width,
      0.0,
    );
    final ty = (size.height / 2 - scale * center.dy).clamp(
      size.height - scale * size.height,
      0.0,
    );
    // column-major: point' = (scale * x + tx, scale * y + ty)
    return Matrix4(scale, 0, 0, 0, 0, scale, 0, 0, 0, 0, 1, 0, tx, ty, 0, 1);
  }

  Matrix4 _matrixForPoint(double lat, double lng, Size size) {
    final projection = _Projection.fit(size);
    final center = projection.project(lng, lat);
    const scale = 4.0;
    final tx = (size.width / 2 - scale * center.dx).clamp(
      size.width - scale * size.width,
      0.0,
    );
    final ty = (size.height / 2 - scale * center.dy).clamp(
      size.height - scale * size.height,
      0.0,
    );
    return Matrix4(scale, 0, 0, 0, 0, scale, 0, 0, 0, 0, 1, 0, tx, ty, 0, 1);
  }

  void _maybeApplyFocus(List<_Country> countries, Size size) {
    final key = widget.focusLat != null
        ? 'pt:${widget.focusLat},${widget.focusLng}'
        : 'iso:${widget.focusIso}';
    if (_focusScheduled || _appliedFocusKey == key) return;
    _focusScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusScheduled = false;
      if (!mounted || _appliedFocusKey == key) return;
      final target = widget.focusLat != null && widget.focusLng != null
          ? _matrixForPoint(widget.focusLat!, widget.focusLng!, size)
          : _matrixForFocus(countries, widget.focusIso, size);
      _appliedFocusKey = key;
      if (!_hasFocusedOnce) {
        _hasFocusedOnce = true;
        _transform.value = target; // 첫 표시는 즉시 이동
        return;
      }
      _anim = Matrix4Tween(begin: _transform.value.clone(), end: target)
          .animate(
            CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
          );
      _animController.forward(from: 0);
    });
  }

  Widget _placeholder({required bool loading}) {
    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
          color: _seaColor,
          child: Center(
            child: loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _visitedColor,
                    ),
                  )
                : Icon(
                    Icons.map_outlined,
                    color: _borderColor.withValues(alpha: 0.8),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_Country>>(
      future: _loadWorld(),
      builder: (context, snapshot) {
        final countries = snapshot.data;
        if (countries == null) {
          return _placeholder(loading: !snapshot.hasError);
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : 360.0;
            final size = Size(width, widget.height);
            final paths = _pathsFor(countries, size);
            final projection = _projection!;
            _maybeApplyFocus(countries, size);
            final visited = {
              for (final iso in widget.visitedIso) iso.toUpperCase(),
            };
            return SizedBox(
              height: widget.height,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ColoredBox(
                  color: _seaColor,
                  child: InteractiveViewer(
                    transformationController: _transform,
                    minScale: 1,
                    maxScale: 8,
                    onInteractionStart: (_) => _animController.stop(),
                    child: ValueListenableBuilder<Matrix4>(
                      valueListenable: _transform,
                      builder: (context, matrix, _) {
                        final scale = matrix.getMaxScaleOnAxis();
                        final tx = matrix.storage[12];
                        final ty = matrix.storage[13];
                        final visible = Rect.fromLTWH(
                          -tx / scale,
                          -ty / scale,
                          size.width / scale,
                          size.height / scale,
                        );
                        return CustomPaint(
                          size: size,
                          painter: _WorldPainter(
                            countries: countries,
                            paths: paths,
                            projection: projection,
                            visitedIso: visited,
                            pins: widget.pins,
                            cityLabels: widget.cityLabels,
                            countryLabels: widget.countryLabels,
                            scale: scale,
                            visible: visible,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 페인터
// ---------------------------------------------------------------------------

class _WorldPainter extends CustomPainter {
  final List<_Country> countries;
  final List<Path> paths;
  final _Projection projection;
  final Set<String> visitedIso;
  final List<MapPin> pins;
  final List<MapPin> cityLabels;
  final List<MapPin> countryLabels;

  /// 현재 확대 배율. 라벨/핀 크기를 화면 기준으로 일정하게 역보정한다.
  final double scale;

  /// 자식 좌표계에서 지금 보이는 영역 (라벨 선별용).
  final Rect visible;

  const _WorldPainter({
    required this.countries,
    required this.paths,
    required this.projection,
    required this.visitedIso,
    required this.pins,
    required this.cityLabels,
    required this.countryLabels,
    required this.scale,
    required this.visible,
  });

  static final Map<String, TextPainter> _labelCache = {};

  TextPainter _labelPainter(String text, {required bool country}) {
    final key = '${country ? 'c' : 't'}:$text';
    return _labelCache.putIfAbsent(key, () {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: country ? 9.5 : 8.5,
            fontWeight: country ? FontWeight.w600 : FontWeight.w500,
            letterSpacing: country ? 0.5 : 0,
            color: country ? const Color(0x66837F6E) : const Color(0x597A7668),
            shadows: const [Shadow(color: Color(0x99FFFFFF), blurRadius: 2.5)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      return painter;
    });
  }

  bool _labelVisibleAtScale(MapPin label, {required bool country}) {
    // 확대할수록 더 작은 나라/도시까지 옅게 드러난다 (아이폰 지도처럼).
    if (label.priority >= 3) return scale >= 1.15;
    if (country) {
      if (label.priority >= 2) return true;
      if (label.priority >= 1) return scale >= 1.7;
      return scale >= 3.0;
    }
    if (label.priority >= 2) return scale >= 1.9;
    if (label.priority >= 1) return scale >= 3.0;
    return scale >= 4.5;
  }

  void _drawLabels(
    Canvas canvas,
    List<MapPin> labels, {
    required bool country,
    required List<Rect> taken,
  }) {
    final sorted = [...labels]
      ..sort((a, b) => b.priority.compareTo(a.priority));
    for (final label in sorted) {
      if (!_labelVisibleAtScale(label, country: country)) continue;
      if (label.label.isEmpty) continue;
      final point = projection.project(label.lng, label.lat);
      if (!visible.inflate(40 / scale).contains(point)) continue;
      final tp = _labelPainter(label.label, country: country);
      final w = tp.width / scale;
      final h = tp.height / scale;
      // 도시 라벨은 핀과 겹치지 않게 살짝 위로
      final centerY = country ? point.dy : point.dy - 9 / scale;
      final rect = Rect.fromCenter(
        center: Offset(point.dx, centerY),
        width: w + 4 / scale,
        height: h + 2 / scale,
      );
      if (taken.any((r) => r.overlaps(rect))) continue;
      taken.add(rect);
      canvas.save();
      canvas.translate(point.dx, centerY);
      canvas.scale(1 / scale);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFEAF4F1), Color(0xFFDCEEEB)],
        ).createShader(Offset.zero & size),
    );

    final landPaint = Paint()..color = _landColor;
    final visitedPaint = Paint()..color = _visitedColor.withValues(alpha: 0.42);
    for (var i = 0; i < countries.length; i++) {
      canvas.drawPath(paths[i], landPaint);
    }
    for (var i = 0; i < countries.length; i++) {
      if (visitedIso.contains(countries[i].iso)) {
        canvas.drawPath(paths[i], visitedPaint);
      }
    }

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7 / scale
      ..color = _borderColor.withValues(alpha: 0.8);
    final visitedBorderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9 / scale
      ..color = _visitedColor.withValues(alpha: 0.75);
    for (var i = 0; i < countries.length; i++) {
      canvas.drawPath(
        paths[i],
        visitedIso.contains(countries[i].iso)
            ? visitedBorderPaint
            : borderPaint,
      );
    }

    final taken = <Rect>[];
    _drawLabels(canvas, countryLabels, country: true, taken: taken);
    _drawLabels(canvas, cityLabels, country: false, taken: taken);

    final pinOuter = Paint()..color = Colors.white;
    final pinInner = Paint()..color = _pinColor;
    for (final pin in pins) {
      final point = projection.project(pin.lng, pin.lat);
      canvas.drawCircle(point, 5.2 / scale, pinOuter);
      canvas.drawCircle(point, 3.8 / scale, pinInner);
    }
  }

  @override
  bool shouldRepaint(_WorldPainter old) {
    return !identical(countries, old.countries) ||
        !identical(paths, old.paths) ||
        !setEquals(visitedIso, old.visitedIso) ||
        !listEquals(pins, old.pins) ||
        !listEquals(cityLabels, old.cityLabels) ||
        !listEquals(countryLabels, old.countryLabels) ||
        scale != old.scale ||
        visible != old.visible;
  }
}
