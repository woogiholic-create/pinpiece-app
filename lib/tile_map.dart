import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:maplibre_gl/maplibre_gl.dart';

import 'world_map.dart' show MapPin;

/// MVP와 같은 실제 타일 지도 (MapLibre + OpenFreeMap Bright 벡터 스타일 (MVP 색감)).
///
/// OpenFreeMap은 API 키 없이 상업 이용이 가능한 무료 타일이다.
/// (CARTO 래스터 타일은 API 키가 없으면 워터마크가 찍혀 교체함, 0.3.3)
/// 타일 요청은 보이는 지도 영역만 나가고, 사진 위치 좌표는 전송되지 않는다.
class TileMap extends StatefulWidget {
  final List<MapPin> pins;
  final double? focusLat;
  final double? focusLng;
  final double focusZoom;
  final double height;
  final String offlineText;
  final String lang; // ko/en/ja — 지도 라벨 언어
  final void Function(MapPin pin)? onPinTap;

  /// 모든 도시 핀 위에 띄우는 대표 사진 썸네일 말풍선 (목업 지도 앨범).
  /// width는 말풍선 전체 너비(논리 픽셀)로, 핀 중심에 맞춰 정렬한다.
  final List<
    ({double lat, double lng, double width, double height, Widget child})
  >
  bubbles;

  const TileMap({
    super.key,
    required this.pins,
    this.focusLat,
    this.focusLng,
    this.focusZoom = 5,
    this.height = 380,
    this.lang = 'ko',
    this.offlineText = '지도를 불러오지 못했어요. 인터넷 연결을 확인해주세요.',
    this.onPinTap,
    this.bubbles = const [],
  });

  @override
  State<TileMap> createState() => _TileMapState();
}

class _TileMapState extends State<TileMap> {
  MapLibreMapController? _controller;
  bool _styleLoaded = false;
  bool _loadTimedOut = false;
  Timer? _loadTimer;
  String? _styleJson;
  List<Offset?> _bubblePos = const [];

  ({double lat, double lng, double zoom}) get _initialCamera {
    if (widget.focusLat != null && widget.focusLng != null) {
      return (
        lat: widget.focusLat!,
        lng: widget.focusLng!,
        zoom: widget.focusZoom,
      );
    }
    return _fitCamera();
  }

  ({double lat, double lng, double zoom}) _fitCamera() {
    if (widget.pins.isEmpty) return (lat: 30, lng: 20, zoom: 2.5);
    var minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
    for (final p in widget.pins) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
    final span = math.max(maxLng - minLng, (maxLat - minLat) * 1.6);
    final zoom = span <= 0
        ? 6.0
        : (math.log(360 / (span * 1.8)) / math.ln2).clamp(2.0, 8.0);
    return (
      lat: (minLat + maxLat) / 2,
      lng: (minLng + maxLng) / 2,
      zoom: zoom.toDouble(),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadStyle();
    _loadTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && !_styleLoaded) setState(() => _loadTimedOut = true);
    });
  }

  Future<void> _loadStyle() async {
    try {
      final raw = await rootBundle.loadString('assets/map_style.json');
      final field = switch (widget.lang) {
        'en' => 'name_en',
        'ja' => 'name:ja',
        _ => 'name:ko',
      };
      if (mounted) {
        setState(() => _styleJson = raw.replaceAll('__LANG_FIELD__', field));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _styleJson = 'https://tiles.openfreemap.org/styles/bright',
        );
      }
    }
  }

  @override
  void didUpdateWidget(TileMap old) {
    if (widget.lang != old.lang) _loadStyle();
    super.didUpdateWidget(old);
    if (widget.focusLat != null &&
        widget.focusLng != null &&
        (widget.focusLat != old.focusLat || widget.focusLng != old.focusLng)) {
      _animateTo(widget.focusLat!, widget.focusLng!, widget.focusZoom);
    }
    if (!_samePins(old.pins, widget.pins) && _styleLoaded) {
      _drawPins();
    }
    if (!_sameBubbles(old.bubbles, widget.bubbles)) {
      _updateBubble();
    }
  }

  bool _samePins(List<MapPin> a, List<MapPin> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].lat != b[i].lat ||
          a[i].lng != b[i].lng ||
          a[i].label != b[i].label) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    super.dispose();
  }

  void _animateTo(double lat, double lng, double zoom) {
    _controller?.animateCamera(
      CameraUpdate.newLatLngZoom(LatLng(lat, lng), zoom.clamp(2, 14)),
      duration: const Duration(milliseconds: 700),
    );
  }

  void _zoomBy(double delta) {
    final pos = _controller?.cameraPosition;
    if (pos == null) return;
    _animateTo(pos.target.latitude, pos.target.longitude, pos.zoom + delta);
  }

  bool _sameBubbles(
    List<({double lat, double lng, double width, double height, Widget child})>
    a,
    List<({double lat, double lng, double width, double height, Widget child})>
    b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].lat != b[i].lat ||
          a[i].lng != b[i].lng ||
          a[i].width != b[i].width) {
        return false;
      }
    }
    return true;
  }

  Future<void> _updateBubble() async {
    final c = _controller;
    if (c == null || widget.bubbles.isEmpty) {
      if (mounted && _bubblePos.isNotEmpty) {
        setState(() => _bubblePos = const []);
      }
      return;
    }
    try {
      final pts = await Future.wait([
        for (final b in widget.bubbles)
          c.toScreenLocation(LatLng(b.lat, b.lng)),
      ]);
      if (mounted) {
        // Android MapLibre는 물리 픽셀 좌표를 반환한다. Flutter 논리 픽셀로
        // 나누지 않으면 말풍선이 핀에서 멀리 어긋나 표시된다.
        final dpr = MediaQuery.of(context).devicePixelRatio;
        setState(
          () => _bubblePos = [
            for (final pt in pts)
              Offset(pt.x.toDouble() / dpr, pt.y.toDouble() / dpr),
          ],
        );
      }
    } catch (_) {}
  }

  void _onPinData(Map? data) {
    final i = data?['i'];
    if (i is int && i >= 0 && i < widget.pins.length) {
      widget.onPinTap?.call(widget.pins[i]);
    }
  }

  Future<void> _drawPins() async {
    final c = _controller;
    if (c == null || !_styleLoaded) return;
    await c.clearCircles();
    await c.clearSymbols();
    if (widget.pins.isEmpty) return;
    final data = [
      for (var i = 0; i < widget.pins.length; i++) {'i': i},
    ];
    await c.addCircles([
      for (final p in widget.pins)
        CircleOptions(
          geometry: LatLng(p.lat, p.lng),
          circleRadius: 11,
          circleColor: '#1E7FE0',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 3,
          circleOpacity: 1,
        ),
    ], data);
    await c.addSymbols([
      for (final p in widget.pins)
        SymbolOptions(
          geometry: LatLng(p.lat, p.lng),
          textField: p.label,
          textSize: 13,
          fontNames: const ['Noto Sans Bold'],
          textColor: '#263238',
          textHaloColor: '#FFFFFF',
          textHaloWidth: 2,
          textAnchor: 'top',
          textOffset: const Offset(0, 0.9),
        ),
    ], data);
  }

  @override
  Widget build(BuildContext context) {
    final cam = _initialCamera;
    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Positioned.fill(child: Container(color: const Color(0xFFDCE8D8))),
            MapLibreMap(
              key: ValueKey('map-${widget.lang}-${_styleJson == null}'),
              styleString:
                  _styleJson ?? 'https://tiles.openfreemap.org/styles/bright',
              initialCameraPosition: CameraPosition(
                target: LatLng(cam.lat, cam.lng),
                zoom: cam.zoom,
              ),
              minMaxZoomPreference: const MinMaxZoomPreference(2, 14),
              compassEnabled: false,
              scrollGesturesEnabled: true,
              zoomGesturesEnabled: true,
              // 스크롤뷰 안에 있어도 지도 드래그/핀치가 부모에게 뺏기지 않게
              gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                Factory<EagerGestureRecognizer>(() => EagerGestureRecognizer()),
              },
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              trackCameraPosition: true,
              onCameraIdle: _updateBubble,
              myLocationEnabled: false,
              onMapCreated: (controller) {
                _controller = controller;
                controller.onCircleTapped.add((c) => _onPinData(c.data));
                controller.onSymbolTapped.add((s) => _onPinData(s.data));
                controller.addListener(_updateBubble);
              },
              onStyleLoadedCallback: () {
                _styleLoaded = true;
                _loadTimer?.cancel();
                if (_loadTimedOut && mounted) {
                  setState(() => _loadTimedOut = false);
                }
                _drawPins();
                _updateBubble();
              },
            ),
            for (var i = 0; i < widget.bubbles.length; i++)
              if (i < _bubblePos.length && _bubblePos[i] != null)
                Positioned(
                  left: _bubblePos[i]!.dx - widget.bubbles[i].width / 2,
                  // 말풍선 꼬리 끝이 파란 점(반지름 11) 바로 위에 닿게
                  top: _bubblePos[i]!.dy - widget.bubbles[i].height - 13,
                  child: widget.bubbles[i].child,
                ),
            // +/- 버튼과 처음 위치로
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
                          icon: const Icon(Icons.add, color: Colors.black87),
                          onPressed: () => _zoomBy(1),
                        ),
                        const Divider(height: 1, indent: 10, endIndent: 10),
                        IconButton(
                          icon: const Icon(Icons.remove, color: Colors.black87),
                          onPressed: () => _zoomBy(-1),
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
                        Icons.navigation_outlined,
                        color: Color(0xFF3E352C),
                        size: 20,
                      ),
                      tooltip: '처음 위치로',
                      onPressed: () {
                        final f = _fitCamera();
                        _animateTo(f.lat, f.lng, f.zoom);
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (_loadTimedOut)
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
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ),
              ),
            Positioned(
              left: 8,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'OpenFreeMap · OpenMapTiles © OpenStreetMap contributors',
                  style: TextStyle(fontSize: 9.5, color: Colors.black54),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
