import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'world_map.dart' show MapPin;

/// MVP와 같은 실제 타일 지도 (CARTO Voyager 래스터 타일).
/// 타일 요청은 보이는 지도 영역만 나가고, 사진 위치 좌표는 전송되지 않는다.
class TileMap extends StatefulWidget {
  final List<MapPin> pins;
  final double? focusLat;
  final double? focusLng;
  final double focusZoom;
  final double height;
  final String offlineText;
  final void Function(MapPin pin)? onPinTap;

  const TileMap({
    super.key,
    required this.pins,
    this.focusLat,
    this.focusLng,
    this.focusZoom = 5,
    this.height = 380,
    this.offlineText = '지도를 불러오지 못했어요. 인터넷 연결을 확인해주세요.',
    this.onPinTap,
  });

  @override
  State<TileMap> createState() => _TileMapState();
}

class _TileMapState extends State<TileMap> with SingleTickerProviderStateMixin {
  double _lat = 30;
  double _lng = 20;
  double _zoom = 2.5;
  bool _tileError = false;
  late final AnimationController _anim;
  double _fromLat = 0, _fromLng = 0, _fromZoom = 0;
  double _toLat = 0, _toLng = 0, _toZoom = 0;
  double _scaleStartZoom = 0;

  @override
  void initState() {
    super.initState();
    _anim =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 700),
        )..addListener(() {
          final t = Curves.easeInOut.transform(_anim.value);
          setState(() {
            _lat = _fromLat + (_toLat - _fromLat) * t;
            _lng = _fromLng + (_toLng - _fromLng) * t;
            _zoom = _fromZoom + (_toZoom - _fromZoom) * t;
          });
        });
    _fitPins(animate: false);
  }

  @override
  void didUpdateWidget(TileMap old) {
    super.didUpdateWidget(old);
    if (widget.focusLat != null &&
        (widget.focusLat != old.focusLat || widget.focusLng != old.focusLng)) {
      _animateTo(widget.focusLat!, widget.focusLng!, widget.focusZoom);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _animateTo(double lat, double lng, double zoom) {
    _fromLat = _lat;
    _fromLng = _lng;
    _fromZoom = _zoom;
    _toLat = lat;
    _toLng = lng;
    _toZoom = zoom.clamp(2, 14);
    _anim.forward(from: 0);
  }

  void _fitPins({bool animate = true}) {
    if (widget.pins.isEmpty) return;
    var minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
    for (final p in widget.pins) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
    final lat = (minLat + maxLat) / 2;
    final lng = (minLng + maxLng) / 2;
    final span = math.max(maxLng - minLng, (maxLat - minLat) * 1.6);
    final zoom = span <= 0
        ? 6.0
        : (math.log(360 / (span * 1.8)) / math.ln2).clamp(2.0, 8.0);
    if (animate) {
      _animateTo(lat, lng, zoom.toDouble());
    } else {
      _lat = lat;
      _lng = lng;
      _zoom = zoom.toDouble();
    }
  }

  // Web Mercator: 세계 좌표(0..1) <-> 위경도
  static double _xOf(double lng) => (lng + 180) / 360;
  static double _yOf(double lat) {
    final s = math.sin(lat.clamp(-85, 85) * math.pi / 180);
    return 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi);
  }

  static double _lngOf(double x) => x * 360 - 180;
  static double _latOf(double y) {
    final n = math.pi * (1 - 2 * y);
    return 180 / math.pi * math.atan((math.exp(n) - math.exp(-n)) / 2);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, cons) {
          final w = cons.maxWidth;
          final h = widget.height;
          final worldPx = 256 * math.pow(2, _zoom).toDouble();
          final cx = _xOf(_lng) * worldPx;
          final cy = _yOf(_lat) * worldPx;
          Offset project(double lat, double lng) => Offset(
            _xOf(lng) * worldPx - cx + w / 2,
            _yOf(lat) * worldPx - cy + h / 2,
          );

          final tileZoom = _zoom.round().clamp(2, 18);
          final tileWorld = 256 * math.pow(2, tileZoom).toDouble();
          final scale = worldPx / tileWorld;
          final tileSize = 256 * scale;
          final tcx = _xOf(_lng) * tileWorld;
          final tcy = _yOf(_lat) * tileWorld;
          final minTx = ((tcx - w / 2 / scale) / 256).floor();
          final maxTx = ((tcx + w / 2 / scale) / 256).ceil();
          final minTy = ((tcy - h / 2 / scale) / 256).floor();
          final maxTy = ((tcy + h / 2 / scale) / 256).ceil();
          final nTiles = math.pow(2, tileZoom).toInt();

          final tiles = <Widget>[];
          for (var tx = minTx; tx <= maxTx; tx++) {
            for (var ty = minTy; ty <= maxTy; ty++) {
              if (ty < 0 || ty >= nTiles) continue;
              final wrapped = ((tx % nTiles) + nTiles) % nTiles;
              final left = (tx * 256 - tcx) * scale + w / 2;
              final top = (ty * 256 - tcy) * scale + h / 2;
              final sub = 'abcd'[(tx + ty).abs() % 4];
              tiles.add(
                Positioned(
                  left: left,
                  top: top,
                  width: tileSize + 1,
                  height: tileSize + 1,
                  child: Image.network(
                    'https://$sub.basemaps.cartocdn.com/rastertiles/voyager/'
                    '$tileZoom/$wrapped/$ty@2x.png',
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    errorBuilder: (_, __, ___) {
                      if (!_tileError) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) setState(() => _tileError = true);
                        });
                      }
                      return Container(color: const Color(0xFFDCE8D8));
                    },
                  ),
                ),
              );
            }
          }

          return ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Container(color: const Color(0xFFDCE8D8)),
                ),
                ...tiles,
                // 제스처: 드래그/핀치
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onScaleStart: (_) => _scaleStartZoom = _zoom,
                    onScaleUpdate: (d) {
                      setState(() {
                        final wp = 256 * math.pow(2, _zoom).toDouble();
                        var nx = _xOf(_lng) - d.focalPointDelta.dx / wp;
                        var ny = _yOf(_lat) - d.focalPointDelta.dy / wp;
                        _lng = _lngOf(nx).clamp(-180, 180);
                        _lat = _latOf(ny.clamp(0.02, 0.98));
                        if (d.scale != 1) {
                          _zoom =
                              (_scaleStartZoom + math.log(d.scale) / math.ln2)
                                  .clamp(2, 14);
                        }
                      });
                    },
                  ),
                ),
                // 핀: 파란 원 + 도시명 라벨
                for (final pin in widget.pins)
                  if (project(pin.lat, pin.lng).dx > -60 &&
                      project(pin.lat, pin.lng).dx < w + 60 &&
                      project(pin.lat, pin.lng).dy > -40 &&
                      project(pin.lat, pin.lng).dy < h + 40)
                    Positioned(
                      left: project(pin.lat, pin.lng).dx - 40,
                      top: project(pin.lat, pin.lng).dy - 16,
                      width: 80,
                      child: GestureDetector(
                        onTap: () => widget.onPinTap?.call(pin),
                        child: Column(
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E7FE0),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              pin.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF263238),
                                shadows: [
                                  Shadow(color: Colors.white, blurRadius: 4),
                                  Shadow(color: Colors.white, blurRadius: 8),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                // +/- 버튼과 나침반
                Positioned(
                  right: 12,
                  top: 14,
                  child: Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 6),
                          ],
                        ),
                        child: Column(
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.add,
                                color: Colors.black87,
                              ),
                              onPressed: () =>
                                  _animateTo(_lat, _lng, _zoom + 1),
                            ),
                            const Divider(height: 1, indent: 10, endIndent: 10),
                            IconButton(
                              icon: const Icon(
                                Icons.remove,
                                color: Colors.black87,
                              ),
                              onPressed: () =>
                                  _animateTo(_lat, _lng, _zoom - 1),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        elevation: 3,
                        child: IconButton(
                          icon: const Icon(
                            Icons.navigation,
                            color: Color(0xFFE53935),
                            size: 20,
                          ),
                          tooltip: '처음 위치로',
                          onPressed: () => _fitPins(),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_tileError)
                  Positioned(
                    left: 12,
                    right: 76,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        widget.offlineText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                const Positioned(
                  right: 8,
                  bottom: 6,
                  child: Text(
                    '© OpenStreetMap © CARTO',
                    style: TextStyle(fontSize: 10, color: Colors.black54),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
