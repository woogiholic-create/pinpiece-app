import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:exif/exif.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'airports.dart';
import 'billing.dart';
import 'cities.dart';
import 'flags.dart';
import 'library.dart';
import 'names.dart';
import 'organize_tx.dart';

export 'airports.dart';
export 'billing.dart';
export 'library.dart';
export 'organize_tx.dart';
import 'strings.dart';
import 'tile_map.dart';
import 'undo.dart';
import 'world_map.dart';

void main() => runApp(const TravelPhotoApp());

/// 앱 내 버전 표기. pubspec.yaml version과 함께 올린다.
const kAppVersion = '0.5.42';

/// 개인정보처리방침 공개 URL (#38 S-1). 페이지가 준비되면 여기에 넣는다.
/// 비어 있으면 설정 화면에서 항목 자체를 숨긴다 (D-2).
const kPrivacyPolicyUrl =
    'https://woogiholic-create.github.io/pinpiece-app/privacy-policy.html';

/// 개발자 메뉴 표시 여부 (D-1, #45). 릴리스 빌드에서는 숨기고,
/// 디버그 빌드나 --dart-define=PINPIECE_DEV=true 로 빌드한
/// 내부 테스트에서만 보인다. 무료 카운터 초기화 같은 수단은
/// 릴리스 사용자에게 닿으면 안 된다.
bool devMenuVisible({required bool releaseMode, required bool devFlag}) =>
    !releaseMode || devFlag;

const kDevMenuEnabled = !kReleaseMode ||
    bool.fromEnvironment('PINPIECE_DEV');

/// 여행모드 탭 표시 여부 (E-1, #46). 스위치가 개발자 메뉴 안에 있어
/// 릴리스에서는 저장값이 켜져 있어도 탭을 보여주지 않는다. 전에
/// 켜 둔 기기가 업데이트 후 끌 수 없는 탭을 갖지 않게 한다.
bool travelModeVisible({
  required bool devMenuEnabled,
  required bool savedEnabled,
}) => devMenuEnabled && savedEnabled;

/// 로그를 문의용으로 복사할 때 개인정보를 가린다 (D-1).
/// 로그에는 실패한 파일 이름, 전체 경로, MediaStore URI, 예외
/// 메시지에 섞인 경로가 들어갈 수 있어 그대로 내보내지 않는다.
String sanitizeLogForSharing(String log) {
  var out = log;
  // MediaStore 등 content URI
  out = out.replaceAll(RegExp(r'content://\S+'), '[uri]');
  // 기기 전체 경로
  out = out.replaceAll(
    RegExp(r'/(storage|data|sdcard|mnt|private|var)/\S*'),
    '[경로]',
  );
  // 사진·동영상 파일 이름
  out = out.replaceAll(
    RegExp(
      r'[^\s:/]+\.(jpg|jpeg|png|heic|heif|webp|gif|mp4|mov|m4v)',
      caseSensitive: false,
    ),
    '[파일]',
  );
  // 좌표 쌍 (위도, 경도)
  out = out.replaceAll(
    RegExp(r'-?\d{1,3}\.\d{4,}\s*,\s*-?\d{1,3}\.\d{4,}'),
    '[좌표]',
  );
  return out;
}

/// 한 번에 불러오는 앨범 사진 상한 (K-1). 기간을 고르면 그 기간 안에서만
/// 세므로, 사진이 많은 사용자도 오래된 여행을 기간으로 불러올 수 있다.
const kAlbumLoadLimit = 3000;

/// 원본 삭제 동의 요청 1회당 최대 장수 (K-4). 수천 개 URI를 한 번에
/// 넘기면 바인더 전송 한도에 걸릴 수 있어 나눠서 동의를 받는다.
const kDeleteChunkSize = 500;

// 파스텔 우표 감성 스킨 (기본 핑크, 설정에서 변경)
class Skin {
  final String id, label;
  final Color accent, accentDeep, accentSoft, bg, card, surface, border;
  const Skin(
    this.id,
    this.label,
    this.accent,
    this.accentDeep,
    this.accentSoft,
    this.bg,
    this.card,
    this.surface,
    this.border,
  );
}

const kSkins = [
  Skin(
    'deepPurple',
    '보라',
    Color(0xFFA040E8),
    Color(0xFF8226D6),
    Color(0xFFF0E2FD),
    Color(0xFFFBF8FE),
    Color(0xFFFFFFFF),
    Color(0xFFF4EBFC),
    Color(0xFFE2CFF7),
  ),
  Skin(
    'charcoal',
    '차콜',
    Color(0xFF3A3A3C),
    Color(0xFF111113),
    Color(0xFFE5E5EA),
    Color(0xFFF7F7F5),
    Color(0xFFFFFFFF),
    Color(0xFFEEEEEE),
    Color(0xFFD8D8D8),
  ),
  Skin(
    'pink',
    '파스텔 핑크',
    Color(0xFFE8A0A0),
    Color(0xFFD97F7F),
    Color(0xFFF6D9D2),
    Color(0xFFFBF6EC),
    Color(0xFFFFFBF2),
    Color(0xFFF3E9D8),
    Color(0xFFE3D3BC),
  ),
  Skin(
    'green',
    '그린',
    Color(0xFFA9C6A4),
    Color(0xFF7FA37C),
    Color(0xFFDCE9D8),
    Color(0xFFFAF6EC),
    Color(0xFFFFFCF4),
    Color(0xFFF1EBDB),
    Color(0xFFE2D8C2),
  ),
  Skin(
    'blue',
    '블루',
    Color(0xFF9DBEDE),
    Color(0xFF6E97C4),
    Color(0xFFD9E8F5),
    Color(0xFFFAF6EE),
    Color(0xFFFFFBF2),
    Color(0xFFE8EDF2),
    Color(0xFFD3DCE8),
  ),
  Skin(
    'purple',
    '라벤더',
    Color(0xFFBFA8DC),
    Color(0xFF977FC0),
    Color(0xFFE9E0F5),
    Color(0xFFFBF6EF),
    Color(0xFFFFFBF3),
    Color(0xFFF0E9F2),
    Color(0xFFE0D4E6),
  ),
  Skin(
    'peach',
    '피치',
    Color(0xFFF0B27A),
    Color(0xFFE08F4D),
    Color(0xFFFBE3CC),
    Color(0xFFFCF7EC),
    Color(0xFFFFFBF2),
    Color(0xFFF6EBD8),
    Color(0xFFE8D6BC),
  ),
  Skin(
    'vividBlue',
    '선명한 파랑',
    Color(0xFF0A84FF),
    Color(0xFF0066D6),
    Color(0xFFD6EBFF),
    Color(0xFFF7F7F2),
    Color(0xFFFFFFFF),
    Color(0xFFEAF3FC),
    Color(0xFFD8E4F0),
  ),
  Skin(
    'mono',
    '무채색',
    Color(0xFF48484A),
    Color(0xFF2C2C2E),
    Color(0xFFE5E5EA),
    Color(0xFFF7F7F2),
    Color(0xFFFFFFFF),
    Color(0xFFEEEEEE),
    Color(0xFFDCDCDC),
  ),
  Skin(
    'photo',
    '사진색',
    Color(0xFFB8A99A),
    Color(0xFF8A7D6B),
    Color(0xFFEDE6DA),
    Color(0xFFFAF6EC),
    Color(0xFFFFFCF4),
    Color(0xFFF1EBDB),
    Color(0xFFE2D8C2),
  ),
];

/// 앱 재실행 시 앨범 선택은 복원하지 않는다. 이전 선택 개수가
/// 선택하지 않은 상태에서도 표시되는 오류 방지 (0.5.37).
List<String> initialAlbumSelectionForLaunch(Object? savedAlbumIds) =>
    const [];

/// 앨범 목록에 실제로 있는 앨범만 선택으로 센다. 정리 후 사라진
/// 앨범 ID가 남아 있으면 체크 표시는 없는데 버튼만 활성화된다 (0.5.41).
Set<String> visibleAlbumSelection(
  Set<String> initialSelected,
  List<Map<String, dynamic>> albums,
) {
  final ids = albums.map((a) => a['id']?.toString()).toSet();
  return initialSelected.where(ids.contains).toSet();
}

/// 정리가 온전히 끝났는지. 취소·실패가 있으면 완료로 표시하지 않는다.
bool isOrganizeFullyComplete({
  required bool cancelled,
  required int failed,
  required int deleteFailed,
  required int coverFailed,
}) =>
    !cancelled && failed == 0 && deleteFailed == 0 && coverFailed == 0;

final skinNotifier = ValueNotifier<int>(0); // 기본 보라 (아이콘 핀 색)
// 스타일: 0 종이 우표(기존), 1 깔끔한 스타일
final styleNotifier = ValueNotifier<int>(0);

/// MaterialApp locale 동기화용 화면 언어 (#30).
final uiLangNotifier = ValueNotifier<String>('ko');
bool get kCleanStyle => styleNotifier.value == 1;
Skin get kSkin => kSkins[skinNotifier.value.clamp(0, kSkins.length - 1)];

Color get kTeal => kSkin.accent;
Color get kBlueDeep => kSkin.accentDeep;
Color get kBlueSky => kSkin.accent;
LinearGradient get kBlueGradient => LinearGradient(
  begin: Alignment.centerLeft,
  end: Alignment.centerRight,
  colors: [kSkin.accent, kSkin.accentDeep],
);
Color get kTealDark => kSkin.accentDeep;
Color get kMint => kCleanStyle ? Color(0xFFF2F2F7) : kSkin.surface;
Color get kCard => kCleanStyle ? Colors.white : kSkin.card;
Color get kCream => kCleanStyle ? Color(0xFFF2F2F7) : kSkin.bg;
const kCoral = Color(0xFFE8A0A0);
const kAmber = Color(0xFFD3A94F);
Color get kInk => kCleanStyle ? Color(0xFF1C1C1E) : const Color(0xFF3E352C);
Color get kMuted =>
    kCleanStyle ? const Color(0xFF8E8E93) : const Color(0xFF8A7D6B);
Color get kBorder => kCleanStyle ? const Color(0xFFE5E5EA) : kSkin.border;

/// 우표 퍼포레이션(톱니) 실루엣 경로.
///
/// 네 변 모두 반원 홈이 안쪽으로 파인 진짜 우표 테두리다. 배경색 원을
/// 덧칠하는 방식이 아니라 경로 자체가 물결 모양이라 어떤 배경 위에서도
/// 테두리가 그대로 보인다.
Path stampOutlinePath(Size size) {
  const r = 6.5; // 홈 반지름
  const targetStep = 19.0; // 홈 간격 목표
  const margin = 15.0; // 모서리 평탄 구간
  final w = size.width, h = size.height;
  int count(double len) =>
      math.max(1, ((len - margin * 2) / targetStep).floor());
  final nx = count(w), ny = count(h);
  final stepX = (w - margin * 2) / nx;
  final stepY = (h - margin * 2) / ny;
  final p = Path()..moveTo(margin, 0);
  // 위쪽: 왼쪽 → 오른쪽, 홈은 아래로 파임
  for (var i = 0; i < nx; i++) {
    final cx = margin + stepX * (i + 0.5);
    p.lineTo(cx - r, 0);
    p.arcToPoint(Offset(cx + r, 0),
        radius: const Radius.circular(r), clockwise: false);
  }
  p.lineTo(w, 0);
  // 오른쪽: 위 → 아래, 홈은 왼쪽으로 파임
  for (var i = 0; i < ny; i++) {
    final cy = margin + stepY * (i + 0.5);
    p.lineTo(w, cy - r);
    p.arcToPoint(Offset(w, cy + r),
        radius: const Radius.circular(r), clockwise: false);
  }
  p.lineTo(w, h);
  // 아래쪽: 오른쪽 → 왼쪽, 홈은 위로 파임
  for (var i = nx - 1; i >= 0; i--) {
    final cx = margin + stepX * (i + 0.5);
    p.lineTo(cx + r, h);
    p.arcToPoint(Offset(cx - r, h),
        radius: const Radius.circular(r), clockwise: false);
  }
  p.lineTo(0, h);
  // 왼쪽: 아래 → 위, 홈은 오른쪽으로 파임
  for (var i = ny - 1; i >= 0; i--) {
    final cy = margin + stepY * (i + 0.5);
    p.lineTo(0, cy + r);
    p.arcToPoint(Offset(0, cy - r),
        radius: const Radius.circular(r), clockwise: false);
  }
  p.close();
  return p;
}

/// 우표 톱니 테두리 카드 (종이 우표 스타일)
class StampCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const StampCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });
  @override
  Widget build(BuildContext context) {
    if (kCleanStyle) {
      // 깔끔한 스타일: 흰 카드, 큰 라운드, 얇은 테두리, 톱니/점선 없음
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000),
              blurRadius: 12,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Padding(padding: padding, child: child),
      );
    }
    // 스크롤 리스트에서 카드마다 다시 그리지 않도록 경계로 분리
    return RepaintBoundary(
      child: CustomPaint(
        painter: _StampPainter(kCard, kSkin.surface, kBorder),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _StampPainter extends CustomPainter {
  final Color fill, fillDeep, edge;
  _StampPainter(this.fill, this.fillDeep, this.edge);

  // 크기별 경로 캐시: 스크롤 중 같은 크기 카드는 경로를 재사용한다.
  static final Map<String, Path> _pathCache = {};

  Path _pathFor(Size size) {
    final key = '${size.width.round()}x${size.height.round()}';
    final cached = _pathCache[key];
    if (cached != null) return cached;
    if (_pathCache.length > 64) _pathCache.clear();
    return _pathCache[key] = stampOutlinePath(size);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _pathFor(size);
    canvas.drawShadow(path, const Color(0x2A3E352C), 7, false);
    // 우표 종이: 크림 → 연한 베이지 세로 그라데이션
    final paper = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [fill, Color.lerp(fill, fillDeep, 0.65)!],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, paper);
    // 테두리 선으로 톱니 실루엣을 또렷하게
    canvas.drawPath(
      path,
      Paint()
        ..color = edge.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
    // 안쪽 얇은 테두리 (참조 이미지의 우표 안쪽 선)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(10),
        const Radius.circular(12),
      ),
      Paint()
        ..color = edge.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(_StampPainter old) =>
      old.fill != fill || old.fillDeep != fillDeep || old.edge != edge;
}

/// 소인(우체국 도장) 장식: 원형 이중 링 + 위쪽 곡선 "TRAVEL MEMORIES"
/// + 사진 아이콘 + 아래쪽 곡선 날짜. 배경은 비워 사진 위에 겹쳐 찍힌
/// 도장처럼 보이게 한다.
class Postmark extends StatelessWidget {
  final String text; // 예: 2024.12.17
  final double size;
  const Postmark({super.key, required this.text, this.size = 104});
  @override
  Widget build(BuildContext context) {
    if (kCleanStyle) return const SizedBox.shrink();
    final ink = const Color(0xFF5A4D3F).withValues(alpha: 0.78);
    return Transform.rotate(
      angle: -0.07,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ink, width: 2.0),
              ),
            ),
            Container(
              width: size * 0.62,
              height: size * 0.62,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ink, width: 1.4),
              ),
            ),
            CustomPaint(
              size: Size(size, size),
              painter: _PostmarkTextPainter(ink, text),
            ),
            Icon(Icons.image_outlined, size: size * 0.26, color: ink),
          ],
        ),
      ),
    );
  }
}

/// 소인 곡선 글자: 위쪽 호에 "TRAVEL MEMORIES", 아래쪽 호에 날짜,
/// 좌우에 점 하나씩.
class _PostmarkTextPainter extends CustomPainter {
  final Color ink;
  final String date;
  _PostmarkTextPainter(this.ink, this.date);

  void _arcText(
    Canvas canvas,
    Offset center,
    double radius,
    String label,
    double centerAngle,
    double spread,
    bool flip,
  ) {
    final style = TextStyle(
      fontSize: 9.5,
      fontWeight: FontWeight.w800,
      color: ink,
      letterSpacing: 1.1,
    );
    for (var i = 0; i < label.length; i++) {
      final t = label.length == 1 ? 0.5 : i / (label.length - 1);
      // 위쪽 글자는 왼쪽→오른쪽으로 각도가 커지고, 아래쪽 날짜는
      // 왼쪽→오른쪽으로 각도가 작아져야 글자가 뒤집히지 않는다.
      final angle = flip
          ? centerAngle + spread / 2 - spread * t
          : centerAngle - spread / 2 + spread * t;
      final tp = TextPainter(
        text: TextSpan(text: label[i], style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      canvas.rotate(flip ? angle - math.pi / 2 : angle + math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 11;
    _arcText(canvas, center, radius, 'TRAVEL MEMORIES', -math.pi / 2, 2.3,
        false);
    if (date.isNotEmpty) {
      _arcText(canvas, center, radius, date, math.pi / 2, 1.7, true);
    }
    final dot = Paint()..color = ink;
    canvas.drawCircle(Offset(center.dx - radius, center.dy), 2.2, dot);
    canvas.drawCircle(Offset(center.dx + radius, center.dy), 2.2, dot);
  }

  @override
  bool shouldRepaint(_PostmarkTextPainter old) =>
      old.ink != ink || old.date != date;
}

/// 소인 물결선 3줄 (참조 이미지 좌측 하단)
class PostmarkWaves extends StatelessWidget {
  final double width;
  const PostmarkWaves({super.key, this.width = 76});
  @override
  Widget build(BuildContext context) {
    if (kCleanStyle) return const SizedBox.shrink();
    return CustomPaint(
      size: Size(width, 34),
      painter: _PostmarkWavesPainter(
        const Color(0xFF5A4D3F).withValues(alpha: 0.72),
      ),
    );
  }
}

class _PostmarkWavesPainter extends CustomPainter {
  final Color ink;
  _PostmarkWavesPainter(this.ink);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (var row = 0; row < 3; row++) {
      final y0 = 6.0 + row * 11;
      final path = Path()..moveTo(0, y0);
      const amp = 3.2;
      final seg = size.width / 3;
      for (var i = 0; i < 3; i++) {
        final x = seg * i;
        path.cubicTo(
          x + seg * 0.3,
          y0 - amp,
          x + seg * 0.7,
          y0 + amp,
          x + seg,
          y0,
        );
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_PostmarkWavesPainter old) => old.ink != ink;
}

/// 여행 기간 설정 시 폴더 방식 선택 시트.
/// 앱 카드 스타일(크림/파스텔, 둥근 모서리, 스킨 색상)을 그대로 쓴다.
class PeriodFolderModeSheet extends StatelessWidget {
  final AppStrings strings;
  final PeriodFolderMode current;
  final String folderName;
  final ValueChanged<PeriodFolderMode> onPick;
  const PeriodFolderModeSheet({
    super.key,
    required this.strings,
    required this.current,
    required this.folderName,
    required this.onPick,
  });

  Widget _option({
    required PeriodFolderMode mode,
    required IconData icon,
    required String title,
    required String body,
  }) {
    final selected = current == mode;
    return Material(
      color: selected ? kMint : kCard,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => onPick(mode),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? kTeal : kBorder,
              width: selected ? 1.8 : 1.2,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: kCard,
                  shape: BoxShape.circle,
                  border: Border.all(color: kBorder),
                ),
                child: Icon(icon, color: kTealDark, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Pretendard',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: kInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      body,
                      style: TextStyle(
                        fontFamily: 'Pretendard',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        height: 1.45,
                        color: kMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) Icon(Icons.check_circle, color: kTeal, size: 22),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.periodFolderAskTitle,
              style: TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: kInk,
              ),
            ),
            const SizedBox(height: 16),
            _option(
              mode: PeriodFolderMode.dateOnly,
              icon: Icons.calendar_month_outlined,
              title: strings.periodFolderDateTitle,
              body: strings.periodFolderDateBody(folderName),
            ),
            const SizedBox(height: 12),
            _option(
              mode: PeriodFolderMode.gps,
              icon: Icons.place_outlined,
              title: strings.periodFolderGpsTitle,
              body: strings.periodFolderGpsBody,
            ),
          ],
        ),
      ),
    );
  }
}

/// "사진 분류 중이에요" 진행 카드. 아이콘만 떠 보이지 않게
/// 로고를 카드 안 민트 프레임에 넣고, 앱 테마(스킨·타이포·버튼)와 통일.
class ClassifyProgressCard extends StatelessWidget {
  final AppStrings strings;
  final ValueNotifier<(int, int)> progress;
  final VoidCallback onCancel;
  const ClassifyProgressCard({
    super.key,
    required this.strings,
    required this.progress,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 340),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: kBorder, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: kMint,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: kBorder),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset('assets/logo.png', fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            strings.classifyingTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: kInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            strings.classifyingBody,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              height: 1.45,
              color: kMuted,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            strings.gpsAccuracyNotice,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              height: 1.45,
              color: kMuted,
            ),
          ),
          const SizedBox(height: 20),
          ValueListenableBuilder<(int, int)>(
            valueListenable: progress,
            builder: (_, v, _) {
              final ratio = v.$2 == 0 ? null : (v.$1 / v.$2).clamp(0.0, 1.0);
              return Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${v.$1} / ${v.$2}',
                        style: TextStyle(
                          fontFamily: 'Pretendard',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: kMuted,
                        ),
                      ),
                      Text(
                        ratio == null ? '' : '${(ratio * 100).round()}%',
                        style: TextStyle(
                          fontFamily: 'Pretendard',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: kTealDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: ratio,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(999),
                    backgroundColor: kMint,
                    valueColor: AlwaysStoppedAnimation<Color>(kTeal),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onCancel,
              style: OutlinedButton.styleFrom(
                foregroundColor: kTealDark,
                padding: const EdgeInsets.symmetric(vertical: 13),
                side: BorderSide(color: kBorder, width: 1.4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              child: Text(strings.cancel),
            ),
          ),
        ],
      ),
    );
  }
}

const kHomeCountry = '한국';

/// 국내 판정 기준 국가 (설정에서 변경, 기본은 기기 지역).
/// PhotoItem.isDomestic과 도시 추정이 이 값을 쓴다.
/// 빈 문자열이면 "목록에 없음" — 모든 나라를 해외로 본다 (#31).
String homeCountry = kHomeCountry;

/// 해외 영토 → 본국 (Park 결정 2026-12-18).
///
/// 괌·사이판(북마리아나제도)·푸에르토리코는 미국과 같은 나라로
/// 판정하고, 폴더·화면 이름 표기만 영토 이름 그대로 쓴다. 같은
/// 원칙으로 데이터셋의 다른 영토(아루바·버뮤다·홍콩·마카오)도
/// 본국과 동일 취급한다. 국내/해외 판정, 거주 국가 비교, 공항
/// 판정, 국경 경합 판정 같은 나라 단위 로직은 이 매핑을 거친다.
const kTerritorySovereign = <String, String>{
  '괌': '미국',
  '북마리아나제도': '미국',
  '푸에르토리코': '미국',
  '아루바': '네덜란드',
  '버뮤다': '영국',
  '홍콩': '중국',
  '마카오': '중국',
};

/// 영토면 본국 이름, 아니면 그대로. 표시 이름은 바꾸지 않는다.
String sovereignCountry(String country) =>
    kTerritorySovereign[country] ?? country;

/// 두 나라 표기가 본국 기준으로 같은 나라인지 (괌 == 미국).
bool sameSovereignCountry(String a, String b) =>
    a.isNotEmpty && sovereignCountry(a) == sovereignCountry(b);

/// 기기 지역 코드 → 한국어 나라명 (거주 국가 기본값용).
/// 데이터셋 나라 전체를 ISO 코드 표(kCountryIso) 역방향으로 찾는다.
/// 데이터에 없는 나라(예: SA)면 null — 임의로 '한국'을 고르지 않고
/// 첫 실행 확인 흐름에서 직접 고르게 한다 (#31).
String? homeCountryForLocaleCode(String? code) {
  final upper = (code ?? '').toUpperCase();
  if (upper.isEmpty) return null;
  for (final e in kCountryIso.entries) {
    if (e.value == upper) return e.key;
  }
  return null;
}

/// 설정에 거주 국가가 없을 때 기기 지역으로 정하는 기본값 (없으면 null).
String? defaultHomeCountry() => homeCountryForLocaleCode(
  WidgetsBinding.instance.platformDispatcher.locale.countryCode,
);

/// 화면 언어 결정 (#30).
///
/// - 저장된 언어가 있으면 그 언어.
/// - 기존 사용자(설정 파일 있음, 저장값 없음)는 한국어 유지.
/// - 신규 사용자는 기기 언어가 ko/en/ja면 그 언어, 아니면 영어.
String resolveUiLang({
  required String? saved,
  required bool hasSettingsFile,
  required String? deviceLanguageCode,
}) {
  if (saved != null && AppStrings.supported.contains(saved)) return saved;
  if (hasSettingsFile) return 'ko';
  final device = (deviceLanguageCode ?? '').toLowerCase();
  return AppStrings.supported.contains(device) ? device : 'en';
}

/// 거주 국가 결정 (N-2, #31).
///
/// - 저장된 값이 있으면 그 값 (빈 문자열 = 목록에 없음 선택).
/// - 기존 설정 파일이 있는데 저장값이 없으면(업데이트 사용자) '한국'
///   유지. 폰 언어를 English(US)로 쓰는 한국 사용자가 업데이트만으로
///   미국으로 바뀌어 한국 사진이 해외로 분류되는 일을 막는다.
/// - 신규 사용자(설정 파일 없음)는 기기 지역 기본값을 쓰되, 첫 실행
///   확인 흐름에서 기본값을 보여주고 바꿀 수 있게 한다. 기기 지역이
///   데이터에 없으면 빈 값으로 두고 직접 고르게 한다.
String resolveHomeCountry({
  required String? saved,
  required bool hasSettingsFile,
  required String? localeDefault,
}) {
  if (saved != null) return saved;
  if (hasSettingsFile) return kHomeCountry;
  return localeDefault ?? '';
}

/// 저장된 거주 국가를 한 번 다시 확인해야 하는지 (R-8).
///
/// 0.5.19는 기기 언어로 정한 거주 국가를 설정에 저장했다. 영어(미국)
/// 기기로 0.5.19를 실행한 테스트 기기는 사용자가 고른 적 없는
/// '미국'이 남아 있을 수 있다. 확인 완료 표시([confirmed])가 없고
/// 저장값이 '한국'이 아니면 첫 실행에 한 번만 재확인한다. 저장값이
/// 없거나 '한국'이면 기존 사용자 보호 규칙(N-2)대로 그대로 둔다.
bool needsHomeCountryReconfirm({
  required String? saved,
  required bool confirmed,
}) {
  if (confirmed) return false;
  return saved != null && saved.isNotEmpty && saved != kHomeCountry;
}

/// SAF 지정 폴더 트리 URI에서 상대 경로를 뽑는다 (R-5).
///
/// 예: content://com.android.externalstorage.documents/tree/
/// primary%3ADCIM%2F여행 → 'dcim/여행' (소문자, 앨범 상대 경로와
/// 같은 기준으로 비교). 저장 공간 루트(primary:)면 빈 문자열,
/// 해석할 수 없으면 null.
String? safTreeRelativePath(String? treeUri) {
  if (treeUri == null || treeUri.isEmpty) return null;
  final segments = Uri.tryParse(treeUri)?.pathSegments ?? const [];
  final treeAt = segments.indexOf('tree');
  if (treeAt < 0 || treeAt + 1 >= segments.length) return null;
  final docId = segments[treeAt + 1]; // 예: primary:DCIM/여행
  final colon = docId.indexOf(':');
  if (colon < 0) return null;
  return docId
      .substring(colon + 1)
      .replaceAll('\\', '/')
      .replaceAll(RegExp(r'^/+|/+$'), '')
      .toLowerCase();
}

/// 정리 결과 루트 폴더 이름 (폴더 언어별, 소문자).
const _organizedRootNames = {'여행사진', 'travelphotos', '旅行写真'};

/// 정리된 앨범인지 판정 (N-4, R-5).
///
/// 앨범 이름이 아니라 상대 경로를 기준으로 한다: 기본 위치
/// Pictures/PinPiece 아래이거나, SAF 지정 폴더([destTreeUri]) 아래
/// 정리 루트 폴더(여행사진 등) 안에 있으면 정리된 앨범이다. 지정
/// 폴더 안에 있어도 루트 폴더 밖(사용자 원래 폴더)이면 아니다.
/// 경로를 모르는 구형 기기에서는 이름 포함 여부로 폴백한다.
bool isOrganizedAlbum({
  required String name,
  String relativePath = '',
  String? destTreeUri,
}) {
  var rel = relativePath.replaceAll('\\', '/').toLowerCase();
  rel = rel.replaceAll(RegExp(r'^/+|/+$'), '');
  if (rel == 'pictures/pinpiece' || rel.startsWith('pictures/pinpiece/')) {
    return true;
  }
  if (rel.isNotEmpty) {
    final destRel = safTreeRelativePath(destTreeUri);
    if (destRel != null) {
      // 지정 폴더 아래 경로 조각 (루트 지정이면 전체 경로).
      final below = destRel.isEmpty
          ? rel
          : rel == destRel
          ? ''
          : rel.startsWith('$destRel/')
          ? rel.substring(destRel.length + 1)
          : null;
      if (below != null) {
        // 지정 폴더 자체가 정리 루트면 그 아래 전부가 정리 결과다.
        if (_organizedRootNames.contains(destRel.split('/').last)) {
          return true;
        }
        if (below.isNotEmpty &&
            _organizedRootNames.contains(below.split('/').first)) {
          return true;
        }
      }
    }
    return false;
  }
  return name.toLowerCase().contains('pinpiece');
}

/// 선택 가능한 거주 국가 목록 (도시 데이터셋의 나라들, 한국어순).
List<String> get homeCountryOptions =>
    kCities.map((c) => c.country).toSet().toList()..sort();

/// 화면 언어 표기 기준 정렬한 거주 국가 목록 (#31).
/// 기기 지역 나라가 있으면 맨 위에 둔다.
List<String> homeCountryOptionsFor(String lang, {String? deviceCountry}) {
  final options = homeCountryOptions
    ..sort((a, b) => countryNameIn(a, lang).compareTo(countryNameIn(b, lang)));
  if (deviceCountry != null && options.remove(deviceCountry)) {
    options.insert(0, deviceCountry);
  }
  return options;
}
// 무료 한도 kFreeLimit(2,000장)과 평생 이용권 상품 ID는 billing.dart 참고.

/// GPS 없는 사진 위치 추정 신뢰도. 낮음은 타일에 '추정 낮음'으로 표시한다.
enum InferenceConfidence { high, medium, low }

/// 해외 여행 시작/종료에 붙는 국내 사진 구분 (공항 사진 등).
enum TripEdgeKind { departure, arrival }

/// GPS 없는 사진 위치 추정 이유 종류 (#32: 표시 문구는 언어별로 만든다).
enum RecommendReasonKind {
  sameAlbumTrip,
  timeNeighborsSameCity,
  timeMoving,
  timeNearest,
  filenameCity,
}

/// 구조화된 추정 이유. 도시명은 표시 시점에 화면 언어로 바꾼다.
class RecommendReason {
  final RecommendReasonKind kind;
  final bool fromAlbum;
  final CityInfo? city;
  final CityInfo? fromCity;
  final CityInfo? toCity;
  final CityInfo? chosenCity;
  final Duration? gap;
  const RecommendReason(
    this.kind, {
    this.fromAlbum = false,
    this.city,
    this.fromCity,
    this.toCity,
    this.chosenCity,
    this.gap,
  });

  RecommendReason asFromAlbum() => RecommendReason(
    kind,
    fromAlbum: true,
    city: city,
    fromCity: fromCity,
    toCity: toCity,
    chosenCity: chosenCity,
    gap: gap,
  );
}

String recommendReasonLabel(RecommendReason reason, AppStrings strings) {
  String city(CityInfo? c) => c == null ? '' : cityNameIn(c.city, strings.lang);
  final inner = switch (reason.kind) {
    RecommendReasonKind.sameAlbumTrip => strings.recommendSameAlbumTrip,
    RecommendReasonKind.timeNeighborsSameCity => strings.recommendTimeNeighbors(
      city(reason.city),
      reason.gap!,
    ),
    RecommendReasonKind.timeMoving => strings.recommendTimeMoving(
      city(reason.fromCity),
      city(reason.toCity),
      city(reason.chosenCity),
      reason.gap!,
    ),
    RecommendReasonKind.timeNearest => strings.recommendTimeNearest(
      city(reason.city),
      reason.gap!,
    ),
    RecommendReasonKind.filenameCity => strings.recommendFilenameCity(
      city(reason.city),
    ),
  };
  return reason.fromAlbum && reason.kind != RecommendReasonKind.sameAlbumTrip
      ? strings.recommendSameAlbum(inner)
      : inner;
}

/// 정리에서 빠지는 이유 종류 (#32).
enum ExcludedReasonCode {
  outsidePeriod,
  sampleNoFile,
  noTakenDate,
  domestic,
  domesticFarCity,
  noLocationInferred,
  noLocation,
}

class ExcludedReason {
  final ExcludedReasonCode code;
  final CityInfo? inferredCity;
  final bool lowConfidence;
  const ExcludedReason(
    this.code, {
    this.inferredCity,
    this.lowConfidence = false,
  });
}

String excludedReasonLabel(ExcludedReason reason, AppStrings strings) =>
    switch (reason.code) {
      ExcludedReasonCode.outsidePeriod => strings.excludedOutsidePeriod,
      ExcludedReasonCode.sampleNoFile => strings.excludedSample,
      ExcludedReasonCode.noTakenDate => strings.excludedNoTakenDate,
      ExcludedReasonCode.domestic => strings.excludedDomestic,
      ExcludedReasonCode.domesticFarCity => strings.excludedDomesticFarCity,
      ExcludedReasonCode.noLocationInferred =>
        strings.excludedNoLocationInferred(
          reason.inferredCity == null
              ? ''
              : cityNameIn(reason.inferredCity!.city, strings.lang),
          reason.lowConfidence,
        ),
      ExcludedReasonCode.noLocation => strings.excludedNoLocation,
    };

class PhotoItem {
  String path;
  String uri;
  String? thumbPath;

  /// 해상도 단계별 썸네일 파일 캐시 (키: 긴 변 px). 큰 카드/전체화면은
  /// 고해상도를 따로 받아 저해상도를 늘려 쓰지 않는다.
  final Map<int, String> sizedThumbs = {};
  final String name;
  final double? lat;
  final double? lng;
  final DateTime? takenAt;
  final Duration? utcOffset; // EXIF OffsetTimeOriginal (#27 UTC 비교)
  CityInfo? place;
  final double? distanceKm;
  CityInfo? recommended;
  String? tripLabel;
  String? segmentDate;
  RecommendReason? recommendReason;
  InferenceConfidence? inferenceConfidence; // 추정 신뢰도 (수동 재배치 시 해제)
  bool manualPick; // 직접 고른 사진은 국내여도 정리
  bool inferredPlace = false; // GPS 없이 날짜로 추정 분류됨
  bool borderNeedsReview = false; // 국경 근처/먼 도시: 확인 필요 표시 (#18)
  CityInfo? borderOtherPlace; // 경합하는 다른 나라 도시 (표시용, 먼 도시면 null)
  bool borderFarFromCity = false; // 가장 가까운 도시가 멀어 분류가 흔들릴 수 있음
  TripEdgeKind? tripEdge; // 출국/귀국일 국내(공항) 사진으로 여행에 포함
  bool farDomesticTrip = false; // 거주지에서 먼 국내 여행 사진 (#33)
  CityInfo? tripEdgePlace; // 합류할 여행 기준 도시 (폴더 결정용)
  final String? albumId; // 직접 고른 앨범 id (앨범 단위 추정 분류용)
  bool recommendedFromAlbum = false; // 같은 앨범 GPS 사진 기준 추정
  final bool isVideo;
  final int? durationMs; // 영상 재생 시간
  int sizeBytes = 0; // 원본 크기 (용량 사전 확인·고유 키용, 모르면 0)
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
    this.utcOffset,
    this.place,
    this.distanceKm,
    this.manualPick = false,
    this.albumId,
    this.isVideo = false,
    this.durationMs,
    this.sampleColor = const Color(0xFFBFE3DD),
    this.sampleIcon = Icons.photo,
  });

  bool get hasGps => lat != null && lng != null;

  /// 국내 판정은 본국 기준: 거주국이 미국이면 괌·사이판·
  /// 푸에르토리코 사진도 국내다 (이름 표기는 영토 그대로).
  bool get isDomestic =>
      place != null && sameSovereignCountry(place!.country, homeCountry);

  /// 폴더 결정용 나라/도시. 출국·귀국일 국내 사진은 합류할 여행의
  /// 기준 도시를 쓴다 (타일 표시의 실제 촬영지는 place 그대로).
  String countryOf(String lang, AppStrings fs) => tripEdgePlace != null
      ? countryNameIn(tripEdgePlace!.country, lang)
      : place == null
      ? fs.noLocation
      : countryNameIn(place!.country, lang);
  String cityOf(String lang, AppStrings fs) => tripEdgePlace != null
      ? cityNameIn(tripEdgePlace!.city, lang)
      : place == null
      ? fs.noGpsPhotos
      : cityNameIn(place!.city, lang);
}

/// 대표 썸네일 선택: 사용자가 대표 사진으로 지정한 사진이 목록 안에 있으면
/// 그 사진을, 없으면 표시 가능한 첫 사진(영상보다 사진 우선)을 고른다.
/// 지도 핀·나라 스탬프가 같은 대표 사진을 쓰도록 공통으로 쓴다.
PhotoItem? representativePhotoOf(
  List<PhotoItem> photos,
  Map<String, String> covers,
  String Function(PhotoItem) coverKeyOf,
) {
  bool displayable(PhotoItem p) =>
      p.thumbPath != null || p.path.isNotEmpty || p.uri.isNotEmpty;
  final coverKeys = covers.values.toSet();
  for (final p in photos) {
    if (displayable(p) && coverKeys.contains(coverKeyOf(p))) return p;
  }
  for (final p in photos) {
    if (displayable(p) && !p.isVideo) return p;
  }
  for (final p in photos) {
    if (displayable(p)) return p;
  }
  return null;
}

bool isVideoName(String name) {
  final lower = name.toLowerCase();
  return const [
    '.mp4',
    '.mov',
    '.m4v',
    '.3gp',
    '.mkv',
    '.webm',
    '.avi',
  ].any(lower.endsWith);
}

/// 영상 길이 표기 (예: 0:42, 12:05, 1:02:33)
String durationLabel(int? ms) {
  if (ms == null || ms <= 0) return '';
  final totalSec = (ms / 1000).round();
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final sec = totalSec % 60;
  final ss = sec.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// 테스트용 공개 래퍼
DateTime? dateFromFilename(String name) => _dateFromFilename(name);

/// 테스트용 공개 래퍼
DateTime? parseExifDate(String? s) => _parseExifDate(s);

/// 기간 포함 판정: 시작일 00:00부터 종료일 다음 날 00:00 직전까지.
/// 종료일 23:59:59.500 같은 사진이 빠지지 않게 날짜 단위로 본다.
bool isInPeriod(DateTime? takenAt, DateTime start, DateTime end) {
  if (takenAt == null) return false;
  final from = DateTime(start.year, start.month, start.day);
  final until = DateTime(end.year, end.month, end.day + 1);
  return !takenAt.isBefore(from) && takenAt.isBefore(until);
}

/// 앨범 네이티브 쿼리에 넘길 기간 범위(ms, [fromMs, toMsExclusive)) (K-1).
/// 기간이 없으면 (null, null) = 전체에서 최근 상한까지.
/// MediaStore DATE_TAKEN과 EXIF 촬영시각의 시간대 해석 차이로 경계 사진이
/// 빠지지 않게 양쪽으로 2일 여유를 둔다. 정확한 기간 판정은 불러온 뒤
/// [isInPeriod]가 다시 한다.
(int?, int?) albumQueryRangeMs(DateTimeRange? period) {
  if (period == null) return (null, null);
  final from = DateTime(period.start.year, period.start.month, period.start.day)
      .subtract(const Duration(days: 2));
  final until = DateTime(period.end.year, period.end.month, period.end.day + 1)
      .add(const Duration(days: 2));
  return (from.millisecondsSinceEpoch, until.millisecondsSinceEpoch);
}

/// 앨범 불러오기 잘림 안내 종류 (K-1). 조용히 빠지는 사진이 없게,
/// 잘렸으면 반드시 사용자에게 알린다.
enum AlbumLoadNotice { none, truncatedAll, truncatedPeriod }

AlbumLoadNotice albumLoadNotice({
  required int total,
  required int loaded,
  required bool periodSet,
}) {
  if (total <= loaded) return AlbumLoadNotice.none;
  return periodSet
      ? AlbumLoadNotice.truncatedPeriod
      : AlbumLoadNotice.truncatedAll;
}

/// 목록을 [size]개씩 나눈다 (K-4 삭제 동의 청크).
List<List<T>> chunkList<T>(List<T> items, int size) {
  if (size <= 0) return [items];
  return [
    for (var i = 0; i < items.length; i += size)
      items.sublist(i, i + size > items.length ? items.length : i + size),
  ];
}

/// 목록 표시 여부: 국내 사진은 기본 제외 (직접 고른 사진·옵션 켠 경우 포함).
/// 가장 가까운 도시가 100km 넘게 먼 국내 사진도 자동 포함하지 않는다
/// (#35) — 목록 도시가 없는 대도시 거주자의 집 사진이 여행 폴더로
/// 정리되고 무료 장수가 차감되는 것을 막기 위해서다. 대신 빠지는
/// 사진 목록에 확인 필요로 묶어 보여 주고 "여행 사진으로 포함"
/// 버튼으로 사용자가 넣을 수 있다 (manualPick).
/// 출국·귀국일 국내 사진(tripEdge)은 여행 사진으로 포함한다.
/// 날짜 방식에서는 GPS를 확인하지 않으므로 국내·무GPS 사진도 모두 포함.
bool isVisiblePhoto(
  PhotoItem p, {
  required bool includeDomestic,
  required bool dateOnly,
}) {
  if (dateOnly) return true;
  return includeDomestic ||
      p.manualPick ||
      p.tripEdge != null ||
      p.farDomesticTrip ||
      !p.isDomestic;
}

/// 여행 기간을 설정했을 때 그 기간 사진을 폴더로 만드는 방식.
/// dateOnly: GPS 확인 없이 촬영날짜(기간) 폴더 하나로.
/// gps: 기존 방식 — GPS 나라/도시 분류 + 무GPS 추정.
enum PeriodFolderMode { gps, dateOnly }

/// 날짜 폴더 표기용 두 자리 숫자 (월·일 0 채움, #34).
/// 이름순 정렬이 날짜순과 같아지게 모든 날짜 폴더명에 쓴다.
String _pad2(int v) => v.toString().padLeft(2, '0');

/// 날짜 방식 폴더 이름: 기간 범위를 yy.mm.dd 표기(월·일 0 채움)로.
/// 예: 26.01.03-01.10 / 같은 날이면 26.01.03 / 해가 바뀌면
/// 25.12.28-26.01.03. 기존 폴더는 그대로 두고 새 정리부터 적용.
String dateRangeFolderName(DateTime start, DateTime end) {
  String ymd(DateTime d) =>
      '${_pad2(d.year % 100)}.${_pad2(d.month)}.${_pad2(d.day)}';
  final sameDay =
      start.year == end.year &&
      start.month == end.month &&
      start.day == end.day;
  if (sameDay) return ymd(start);
  if (start.year == end.year) {
    return '${ymd(start)}-${_pad2(end.month)}.${_pad2(end.day)}';
  }
  return '${ymd(start)}-${ymd(end)}';
}

/// 정리 대상인지. 날짜 방식에서는 위치(place)가 없어도 촬영날짜만 있으면 대상.
bool isOrganizeTarget(PhotoItem p, {required bool dateOnly}) {
  if (p.path.isEmpty && p.uri.isEmpty) return false;
  if (dateOnly) return p.takenAt != null;
  return p.place != null;
}

/// 정리에서 빠지는 이유 (없으면 null). 순수 함수라 단위 테스트 가능.
/// 날짜 방식(dateOnly)에서는 국내·무GPS 사진도 빠지지 않는다
/// (GPS를 확인하지 않기로 한 방식이라 국내 판정 자체를 하지 않음).
/// 먼 도시 국내 사진(borderFarFromCity)은 자동 포함하지 않고
/// domesticFarCity 사유로 빠지는 목록에 확인 필요로 보인다 (#35).
/// 사용자가 포함 버튼을 누르면 manualPick이 켜져 정리 대상이 된다.
ExcludedReason? excludedReasonFor(
  PhotoItem p, {
  required bool inPeriod,
  required bool includeDomestic,
  bool dateOnly = false,
}) {
  if (!inPeriod) return const ExcludedReason(ExcludedReasonCode.outsidePeriod);
  if (dateOnly) {
    if (p.path.isEmpty && p.uri.isEmpty) {
      return const ExcludedReason(ExcludedReasonCode.sampleNoFile);
    }
    if (p.takenAt == null) {
      return const ExcludedReason(ExcludedReasonCode.noTakenDate);
    }
    return null;
  }
  if (!includeDomestic &&
      !p.manualPick &&
      p.tripEdge == null &&
      !p.farDomesticTrip &&
      p.isDomestic) {
    return ExcludedReason(
      p.borderFarFromCity
          ? ExcludedReasonCode.domesticFarCity
          : ExcludedReasonCode.domestic,
    );
  }
  if (p.place == null) {
    return p.recommended != null
        ? ExcludedReason(
            ExcludedReasonCode.noLocationInferred,
            inferredCity: p.recommended,
            lowConfidence: p.inferenceConfidence == InferenceConfidence.low,
          )
        : const ExcludedReason(ExcludedReasonCode.noLocation);
  }
  if (p.path.isEmpty && p.uri.isEmpty) {
    return const ExcludedReason(ExcludedReasonCode.sampleNoFile);
  }
  return null;
}

double _haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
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

/// 국경 근처 판정 기준: 가장 가까운 도시와 "가장 가까운 다른 나라
/// 도시"의 거리 차이가 이 값 이내면 "확인이 필요한 사진"으로
/// 표시한다 (#18 중간 단계, R-2). 두 번째로 가까운 도시만 비교하면
/// 같은 나라 도시가 둘인 국경 지대(바레세·프라이부르크 등)를
/// 놓친다. 분류 결과 자체는 바꾸지 않는다.
const kBorderAmbiguityKm = 30.0;

/// 가장 가까운 도시가 이 거리보다 멀면 분류가 흔들릴 수 있어
/// "확인이 필요한 사진"으로 함께 표시한다 (R-2, 예: 이과수 폭포는
/// 824km 떨어진 상파울루로 분류됨).
const kFarCityKm = 100.0;

/// [secondCity]/[secondKm]은 가장 가까운 다른 나라 도시다.
({
  CityInfo city,
  double km,
  CityInfo secondCity,
  double secondKm,
  bool needsReview,
  bool farFromCity,
})
nearestCityCheck(double lat, double lng) {
  CityInfo best = kCities.first;
  double bestKm = double.infinity;
  for (final c in kCities) {
    final km = _haversineKm(lat, lng, c.lat, c.lng);
    if (km < bestKm) {
      bestKm = km;
      best = c;
    }
  }
  CityInfo other = best;
  double otherKm = double.infinity;
  for (final c in kCities) {
    if (sameSovereignCountry(c.country, best.country)) continue;
    final km = _haversineKm(lat, lng, c.lat, c.lng);
    if (km < otherKm) {
      otherKm = km;
      other = c;
    }
  }
  final farFromCity = bestKm > kFarCityKm;
  final needsReview = farFromCity || otherKm - bestKm <= kBorderAmbiguityKm;
  return (
    city: best,
    km: bestKm,
    secondCity: other,
    secondKm: otherKm,
    needsReview: needsReview,
    farFromCity: farFromCity,
  );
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
  final normalized =
      '${s.substring(0, 10).replaceAll(':', '-')}T${s.substring(11, 19)}';
  final dt = DateTime.tryParse(normalized);
  if (dt == null) return null;
  // DateTime은 2026-02-30을 3월 2일로 넘겨버리므로 원본과 대조한다.
  final parts = normalized.split(RegExp(r'[-T:]'));
  if (parts.length < 6) return null;
  final nums = parts.take(6).map(int.tryParse).toList();
  if (nums.any((n) => n == null)) return null;
  if (dt.year != nums[0] ||
      dt.month != nums[1] ||
      dt.day != nums[2] ||
      dt.hour != nums[3] ||
      dt.minute != nums[4] ||
      dt.second != nums[5]) {
    return null;
  }
  if (dt.year < 1990) return null; // 카메라 시계 미설정(1970 등)은 날짜 없음 취급
  return dt;
}

/// 파일 이름 속 날짜 (예: IMG_20261127_..., 2026-11-27, PXL_20261127,
/// 카톡 수신 사진의 에포크 ms 파일명 1793017967079.jpg)
DateTime? _dateFromFilename(String name) {
  // 숫자 덩어리를 먼저 본다. 에포크 파일명(카톡 수신 사진)은 접두사가
  // 붙어 있어도(예: KakaoTalk_1793017967079.jpg) 인식하고, 숫자열 안에
  // 20xx가 우연히 들어 있어 엉뚱한 날짜를 만들지 않게 한다.
  for (final run in RegExp(r'\d+').allMatches(name)) {
    final digits = run.group(0)!;
    if (digits.length == 13 || digits.length == 10) {
      final v = int.parse(digits);
      final ms = digits.length == 13 ? v : v * 1000;
      final dt = DateTime.fromMillisecondsSinceEpoch(ms);
      if (dt.year >= 2000 && dt.year <= 2100) return dt;
      continue;
    }
    // YYYYMMDD로 시작하는 덩어리 (IMG_20261127, 20261127101530 등)
    if (digits.length >= 8 && digits.startsWith('20')) {
      final y = int.parse(digits.substring(0, 4));
      final mo = int.parse(digits.substring(4, 6));
      final d = int.parse(digits.substring(6, 8));
      final dt = DateTime(y, mo, d);
      if (mo >= 1 && mo <= 12 && dt.month == mo && dt.day == d) return dt;
    }
  }
  // 구분자 있는 날짜 (2026-11-27, 2026.11.27 등)
  final m = RegExp(r'(20\d{2})[-_.](\d{2})[-_.](\d{2})').firstMatch(name);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  final dt = DateTime(y, mo, d);
  if (dt.month != mo || dt.day != d) return null;
  return dt;
}

Future<List<int>> _readHead(String path, [int maxBytes = 512 * 1024]) async {
  final out = <int>[];
  await for (final chunk in File(path).openRead(0, maxBytes)) {
    out.addAll(chunk);
  }
  return out;
}

Future<PhotoItem> _readPhotoFile(
  String path,
  String name, {
  bool manualPick = false,
  double? nativeLat,
  double? nativeLng,
  String? nativeDate,
  String? nativeOffset,
}) async {
  List<int> bytes = const [];
  try {
    bytes = await _readHead(path);
  } catch (_) {}
  return _photoFromBytes(
    bytes,
    name,
    path: path,
    manualPick: manualPick,
    nativeLat: nativeLat,
    nativeLng: nativeLng,
    nativeDate: nativeDate,
    nativeOffset: nativeOffset,
  );
}

/// EXIF OffsetTimeOriginal("+09:00", "-08:00") 파싱 (#27).
/// 형식이 틀리거나 현실 범위(-12:00~+14:00) 밖이면 null.
Duration? parseUtcOffset(String? raw) {
  if (raw == null) return null;
  final m = RegExp(r'^([+-])(\d{2}):(\d{2})$').firstMatch(raw.trim());
  if (m == null) return null;
  final hours = int.parse(m.group(2)!);
  final minutes = int.parse(m.group(3)!);
  if (minutes >= 60) return null;
  var total = Duration(hours: hours, minutes: minutes);
  if (m.group(1) == '-') total = -total;
  if (total < const Duration(hours: -12) || total > const Duration(hours: 14)) {
    return null;
  }
  return total;
}

Future<PhotoItem> _photoFromBytes(
  List<int> bytes,
  String name, {
  String path = '',
  String uri = '',
  String? thumbPath,
  DateTime? fallbackDate,
  double? nativeLat,
  double? nativeLng,
  String? nativeDate,
  String? nativeOffset,
  bool manualPick = false,
  String? albumId,
  bool isVideo = false,
  int? durationMs,
}) async {
  double? lat = nativeLat;
  double? lng = nativeLng;
  DateTime? takenAt = _parseExifDate(nativeDate);
  Duration? utcOffset = parseUtcOffset(nativeOffset);
  if (!isVideo && (lat == null || takenAt == null || utcOffset == null)) {
    try {
      final tags = await readExifFromBytes(bytes);
      lat ??= _dmsToDecimal(
        tags['GPS GPSLatitude'],
        tags['GPS GPSLatitudeRef'],
      );
      lng ??= _dmsToDecimal(
        tags['GPS GPSLongitude'],
        tags['GPS GPSLongitudeRef'],
      );
      takenAt ??= _parseExifDate(
        tags['EXIF DateTimeOriginal']?.printable ??
            tags['Image DateTime']?.printable,
      );
      utcOffset ??= parseUtcOffset(tags['EXIF OffsetTimeOriginal']?.printable);
    } catch (_) {}
  }
  // 깨진 GPS 값(범위 밖·NaN·한쪽만 있음)은 위치 없음으로 취급한다.
  if (lat == null ||
      lng == null ||
      !lat.isFinite ||
      !lng.isFinite ||
      lat.abs() > 90 ||
      lng.abs() > 180 ||
      (lat == 0 && lng == 0)) {
    lat = null;
    lng = null;
  }
  // 촬영 시각은 EXIF를 우선한다. 파일명 날짜는 EXIF가 없을 때만 쓴다
  // (메신저로 받아 EXIF가 지워진 사진용 폴백). 파일명 날짜가 실제
  // 촬영일을 덮으면 여행 묶음이 틀어진다.
  takenAt ??= _dateFromFilename(name);
  CityInfo? place;
  double? km;
  var borderNeedsReview = false;
  CityInfo? borderOtherPlace;
  var borderFarFromCity = false;
  if (lat != null && lng != null) {
    final near = nearestCityCheck(lat, lng);
    place = near.city;
    km = near.km;
    borderNeedsReview = near.needsReview;
    borderFarFromCity = near.farFromCity;
    // 다른 나라 도시와 경합할 때만 그 도시를 안내한다. 먼 도시
    // 표시만 있는 경우 경합 안내는 하지 않는다.
    if (near.secondKm - near.km <= kBorderAmbiguityKm) {
      borderOtherPlace = near.secondCity;
    }
  }
  final item = PhotoItem(
    path: path,
    uri: uri,
    thumbPath: thumbPath,
    name: name,
    lat: lat,
    lng: lng,
    takenAt: takenAt ?? fallbackDate,
    utcOffset: utcOffset,
    place: place,
    distanceKm: km,
    manualPick: manualPick,
    albumId: albumId,
    isVideo: isVideo,
    durationMs: durationMs,
  );
  item.borderNeedsReview = borderNeedsReview;
  item.borderOtherPlace = borderOtherPlace;
  item.borderFarFromCity = borderFarFromCity;
  return item;
}

/// 테스트용 공개 래퍼: 합성 바이트/메타데이터로 PhotoItem 만들기
Future<PhotoItem> photoItemFromBytes(
  List<int> bytes,
  String name, {
  String path = '/tmp/synthetic',
  String uri = '',
  DateTime? fallbackDate,
  double? nativeLat,
  double? nativeLng,
  String? nativeDate,
  String? nativeOffset,
  bool manualPick = false,
  String? albumId,
  bool isVideo = false,
  int? durationMs,
}) => _photoFromBytes(
  bytes,
  name,
  path: path,
  uri: uri,
  fallbackDate: fallbackDate,
  nativeLat: nativeLat,
  nativeLng: nativeLng,
  nativeDate: nativeDate,
  nativeOffset: nativeOffset,
  manualPick: manualPick,
  albumId: albumId,
  isVideo: isVideo,
  durationMs: durationMs,
);

/// 촬영시간 기준 위치 추정 결과
typedef _TimeInference = ({
  CityInfo place,
  InferenceConfidence confidence,
  RecommendReason reason,
});

/// 촬영시간 앞뒤 GPS 사진으로 위치 추정.
/// - 앞뒤가 같은 도시면 그 도시로 확정 (여행 중 GPS가 띄엄띄엄해도,
///   앞뒤 간격 21일 이내면 사이 사진은 같은 도시로 본다)
/// - 앞뒤 도시가 다르면 시간상 가까운 쪽 (이동 중). 거의 같은 거리면
///   어느 쪽인지 알 수 없어 추정하지 않는다.
/// - 한쪽만 있으면 가장 가까운 GPS 사진 기준 72시간 이내만 추정.
/// - 간격이 클수록 신뢰도를 낮추고, 너무 크면 추정하지 않는다.
_TimeInference? _inferByTime(DateTime takenAt, List<PhotoItem> gpsSorted) {
  PhotoItem? prev;
  PhotoItem? next;
  for (final g in gpsSorted) {
    if (!g.takenAt!.isAfter(takenAt)) prev = g;
    if (!g.takenAt!.isBefore(takenAt)) {
      next = g;
      break;
    }
  }
  if (prev == null && next == null) return null;
  final prevGap = prev == null ? null : takenAt.difference(prev.takenAt!);
  final nextGap = next?.takenAt!.difference(takenAt);
  final nearestGap = [
    prevGap,
    nextGap,
  ].whereType<Duration>().reduce((a, b) => a <= b ? a : b);

  if (prev != null && next != null && !identical(prev, next)) {
    final sameCity =
        prev.place!.city == next.place!.city &&
        prev.place!.country == next.place!.country;
    if (sameCity) {
      final span = next.takenAt!.difference(prev.takenAt!);
      // 같은 도시로 한참 뒤에 다시 간 경우, 그 사이 사진까지 같은 도시로
      // 단정할 수 없다. 가까운 GPS 사진이 7일 넘게 떨어지면 제외.
      if (nearestGap > const Duration(days: 7)) return null;
      final confidence = nearestGap <= const Duration(hours: 48)
          ? InferenceConfidence.high
          : (nearestGap <= const Duration(hours: 72) &&
                    span <= const Duration(days: 14)
                ? InferenceConfidence.medium
                : InferenceConfidence.low);
      return (
        place: prev.place!,
        confidence: confidence,
        reason: RecommendReason(
          RecommendReasonKind.timeNeighborsSameCity,
          city: prev.place,
          gap: nearestGap,
        ),
      );
    }
    // 도시 이동 중: 가까운 쪽 도시. 72시간 넘게 떨어졌거나 거의
    // 같은 거리(차이 1시간 이내)면 추정하지 않는다.
    if (nearestGap > const Duration(hours: 72)) return null;
    if ((prevGap! - nextGap!).abs() <= const Duration(hours: 1) &&
        nearestGap > const Duration(hours: 6)) {
      return null;
    }
    final chosen = prevGap <= nextGap ? prev : next;
    final confidence = nearestGap <= const Duration(hours: 12)
        ? InferenceConfidence.high
        : (nearestGap <= const Duration(hours: 48)
              ? InferenceConfidence.medium
              : InferenceConfidence.low);
    return (
      place: chosen.place!,
      confidence: confidence,
      reason: RecommendReason(
        RecommendReasonKind.timeMoving,
        fromCity: prev.place,
        toCity: next.place,
        chosenCity: chosen.place,
        gap: nearestGap,
      ),
    );
  }

  // 한쪽에만 GPS 사진이 있는 경우 (여행 시작 직전/종료 직후 등)
  if (nearestGap > const Duration(hours: 72)) return null;
  final chosen = (prev ?? next)!;
  final confidence = nearestGap <= const Duration(hours: 12)
      ? InferenceConfidence.high
      : (nearestGap <= const Duration(hours: 48)
            ? InferenceConfidence.medium
            : InferenceConfidence.low);
  return (
    place: chosen.place!,
    confidence: confidence,
    reason: RecommendReason(
      RecommendReasonKind.timeNearest,
      city: chosen.place,
      gap: nearestGap,
    ),
  );
}

/// GPS 없는 사진 추정 분류 (우선순위):
/// 0) 직접 고른 앨범 안이면 같은 앨범 GPS 사진 기준. 촬영시간이 앨범
///    GPS 사진과 가까우면 앞뒤 시간 추정으로 도시까지 정하고, 촬영시간이
///    수신일로 밀렸거나 없으면 앨범의 대표 나라/가장 가까운 사진으로 붙인다.
///    (한 나라가 대부분이고 기간이 한 여행 범위일 때만 — 카메라 앨범처럼
///    여러 나라·긴 기간이 섞이면 일괄 추정하지 않는다)
/// 1) 촬영시간 앞뒤 GPS 사진 추정 (_inferByTime)
/// 2) 파일명 도시명
int _byTakenAtThenName(PhotoItem a, PhotoItem b) {
  final byTime = a.takenAt!.compareTo(b.takenAt!);
  if (byTime != 0) return byTime;
  final byName = a.name.compareTo(b.name);
  return byName != 0 ? byName : a.path.compareTo(b.path);
}

void computeRecommendations(List<PhotoItem> photos) {
  // 재계산 시 옛 추정이 남지 않게 먼저 지운다.
  for (final p in photos) {
    if (p.place == null) {
      p.recommended = null;
      p.recommendReason = null;
      p.inferenceConfidence = null;
      p.recommendedFromAlbum = false;
    }
  }
  // 0) 앨범 단위 추정: 앨범을 직접 골랐다는 건 같은 여행이라는 뜻이다.
  final byAlbum = <String, List<PhotoItem>>{};
  for (final p in photos) {
    if (p.albumId != null) byAlbum.putIfAbsent(p.albumId!, () => []).add(p);
  }
  byAlbum.forEach((_, albumPhotos) {
    final gpsInAlbum =
        albumPhotos
            .where((p) => p.hasGps && p.place != null && p.takenAt != null)
            .toList()
          ..sort(_byTakenAtThenName);
    if (gpsInAlbum.isEmpty) return;
    final countryCount = <String, int>{};
    for (final g in gpsInAlbum) {
      // 영토와 본국은 같은 나라로 센다 (괌+미국 앨범도 한 여행).
      final key = sovereignCountry(g.place!.country);
      countryCount[key] = (countryCount[key] ?? 0) + 1;
    }
    final sortedCountries = countryCount.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    final dominant = sortedCountries.first;
    final span = gpsInAlbum.last.takenAt!.difference(gpsInAlbum.first.takenAt!);
    if (dominant.value / gpsInAlbum.length < 0.8 ||
        span > const Duration(days: 90)) {
      return;
    }
    final dominantGps = gpsInAlbum
        .where((g) => sovereignCountry(g.place!.country) == dominant.key)
        .toList();
    for (final p in albumPhotos) {
      if (p.place != null) continue;
      // 촬영시간이 믿을 만하면 앨범 안 GPS 사진 앞뒤로 도시까지 정한다.
      final byTime = p.takenAt == null
          ? null
          : _inferByTime(p.takenAt!, dominantGps);
      if (byTime != null) {
        p.recommended = byTime.place;
        p.inferenceConfidence = byTime.confidence;
        p.recommendReason = byTime.reason.asFromAlbum();
      } else {
        // 촬영시간이 수신일로 밀렸거나 없는 경우: 앨범 대표 나라의
        // 시간상 가장 가까운(없으면 첫) GPS 사진으로 붙인다.
        var nearest = dominantGps.first;
        if (p.takenAt != null) {
          var nearestDiff = nearest.takenAt!.difference(p.takenAt!).abs();
          for (final g in dominantGps) {
            final d = g.takenAt!.difference(p.takenAt!).abs();
            if (d < nearestDiff) {
              nearestDiff = d;
              nearest = g;
            }
          }
        }
        p.recommended = nearest.place;
        p.inferenceConfidence = InferenceConfidence.medium;
        p.recommendReason = const RecommendReason(
          RecommendReasonKind.sameAlbumTrip,
          fromAlbum: true,
        );
      }
      p.recommendedFromAlbum = true;
    }
  });

  final withGps =
      photos
          .where((p) => p.hasGps && p.place != null && p.takenAt != null)
          .toList()
        ..sort(_byTakenAtThenName);
  for (final p in photos) {
    if (p.place != null || p.recommendedFromAlbum) continue;
    // 1) 촬영시간 앞뒤 GPS 사진 추정
    if (p.takenAt != null && withGps.isNotEmpty) {
      final byTime = _inferByTime(p.takenAt!, withGps);
      if (byTime != null) {
        p.recommended = byTime.place;
        p.inferenceConfidence = byTime.confidence;
        p.recommendReason = byTime.reason;
        continue;
      }
    }
    // 2) 파일명 도시명
    for (final c in kCities) {
      if (p.name.contains(c.city)) {
        p.recommended = c;
        p.inferenceConfidence = InferenceConfidence.medium;
        p.recommendReason = RecommendReason(
          RecommendReasonKind.filenameCity,
          city: c,
        );
        break;
      }
    }
  }
}

/// 여행 묶음: 날짜 간격 21일 초과면 다른 여행. 이어진 여행은 한 폴더로 합침.
void assignTrips(List<PhotoItem> items) {
  String ym(DateTime d) => '${_pad2(d.year % 100)}.${_pad2(d.month)}';
  final placed = items.where((p) => p.place != null).toList();
  // 추정 분류된 항목은 촬영시간이 수신일로 밀렸을 수 있어 여행 구간을
  // 스스로 만들지 않고, 아래에서 같은 앨범/도시 GPS 사진의 구간을 따른다.
  final dated =
      placed.where((p) => p.takenAt != null && !p.inferredPlace).toList()
        ..sort(_byTakenAtThenName);
  final tripOf = <PhotoItem, int>{};
  var tripId = -1;
  DateTime? prev;
  for (final p in dated) {
    if (prev == null ||
        p.takenAt!.difference(prev) > const Duration(days: 21)) {
      tripId++;
    }
    tripOf[p] = tripId;
    prev = p.takenAt;
  }
  final segStart = <String, DateTime>{};
  for (final p in dated) {
    final key = '${tripOf[p]}/${p.place!.country}';
    final cur = segStart[key];
    if (cur == null || p.takenAt!.isBefore(cur)) segStart[key] = p.takenAt!;
  }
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
    p.segmentDate = (labelCount[label] ?? 0) > 1
        ? '${ym(d)}.${_pad2(d.day)}'
        : ym(d);
  }
  for (final p in placed.where((p) => p.takenAt == null || p.inferredPlace)) {
    final sameAlbum = dated.where(
      (q) =>
          p.albumId != null &&
          q.albumId == p.albumId &&
          q.place!.country == p.place!.country,
    );
    final sameCity = dated.where(
      (q) =>
          q.place!.city == p.place!.city &&
          q.place!.country == p.place!.country,
    );
    final sameCountry = dated.where(
      (q) => q.place!.country == p.place!.country,
    );
    // 촬영시간이 있으면 시간상 가장 가까운 구간을 따른다 (같은 나라 재방문 구분)
    PhotoItem? nearestOf(Iterable<PhotoItem> pool) {
      PhotoItem? best;
      Duration? bestDiff;
      for (final q in pool) {
        if (p.takenAt == null) return q;
        final d = q.takenAt!.difference(p.takenAt!).abs();
        if (bestDiff == null || d < bestDiff) {
          bestDiff = d;
          best = q;
        }
      }
      return best;
    }

    final ref =
        nearestOf(sameAlbum) ?? nearestOf(sameCity) ?? nearestOf(sameCountry);
    p.tripLabel = ref?.tripLabel;
    p.segmentDate = ref?.segmentDate;
  }
  markFarDomesticTrips(items);
  markTripEdgeDomesticPhotos(
    items,
    radiusKm: tripEdgeRadiusKm,
    window: Duration(hours: tripEdgeWindowHours),
  );
}

/// 출국·귀국일 공항 사진을 여행에 포함시키는 기본 시간 범위 (Park 확정).
///
/// 첫 해외 사진 촬영 시각 기준 앞 24시간, 마지막 해외 사진 기준 뒤
/// 24시간 안의 공항 사진만 그 여행 폴더에 포함한다. 공항 이동·대기
/// (2~4시간)에 장거리 비행(유럽·미주 10~14시간)과 도착 후 첫 사진
/// 까지의 간격을 더하면 18시간으로는 밤 출발·다음 날 오후 첫 사진
/// 같은 경우를 놓칠 수 있어 24시간으로 잡았다.
const kTripEdgeWindow = Duration(hours: 24);

/// 공항 사진 판정 반경 기본값 (Park 확정): 인천공항 두 터미널을
/// 함께 덮는 4km. 반경 밖 국내 사진(집 사진 등)은 기본 제외 유지.
const kTripEdgeRadiusKm = 4.0;

/// 설정에서 바꾸는 공항 반경/시간 범위 (기본값은 위 상수).
double tripEdgeRadiusKm = kTripEdgeRadiusKm;
int tripEdgeWindowHours = 24;

/// 먼 국내 여행도 정리할지 (설정, 기본 켜짐 — Park 결정 #33).
bool farDomesticTripEnabled = true;

/// 거주지에서 이 거리(km)를 넘게 떨어진 국내 사진 묶음은 여행으로
/// 본다 (#33). 뉴욕→호놀룰루·도쿄→오키나와·서울→제주/부산은 넘고,
/// 도쿄→요코하마·서울→강릉 같은 일상 이동은 넘지 않는 기준.
const kFarDomesticKm = 300.0;

/// 거주지를 추정할 수 없을 때(여행 앨범만 고른 경우) 그 자체로
/// 먼 국내 여행으로 보는 지역 도시. 비행기로 가는 섬·먼 지역만
/// 넣어 일상 사진이 딸려 들어가지 않게 한다.
const kFarDomesticRegionCities = <String>{
  '호놀룰루', // 하와이
  '앵커리지', // 알래스카
  '오키나와',
  '이시가키',
  '미야코지마',
  '요나구니',
  '삿포로', // 홋카이도
  '제주',
  '서귀포',
};

/// 거주지 기준 도시 추정: 국내 GPS 사진이 가장 많은 촬영일 수로
/// 찍힌 도시. 촬영일이 8일 이상이거나 기간이 90일 이상 벌어져
/// 있어야 거주지로 인정한다 (여행 앨범만 고르면 거주지 없음).
CityInfo? inferHomeCity(List<PhotoItem> items) => inferHomeBase(items)?.city;

/// 거주지 추정 결과: 기준 도시와 실제 집 좌표.
///
/// 집 좌표는 기준 도시로 분류된 사진들의 GPS 중앙값(위도·경도 각각
/// 중앙값)이다 (#35). 도시 중심 좌표에서 거리를 재면 목록에 없는
/// 도시 거주자(예: 캔자스시티→미니애폴리스 라벨)는 집에서 50km
/// 나들이도 "집 도시 중심에서 300km 초과"가 되어 여행으로 셌다.
/// 실제 촬영 위치 중앙값에서 재면 그 오판이 사라진다.
({CityInfo city, double lat, double lng})? inferHomeBase(
  List<PhotoItem> items,
) {
  final days = <String, Set<String>>{};
  final first = <String, DateTime>{};
  final last = <String, DateTime>{};
  final cityOf = <String, CityInfo>{};
  for (final p in items) {
    if (p.place == null || !p.isDomestic || p.takenAt == null) continue;
    if (p.inferredPlace) continue;
    final key = '${p.place!.country}/${p.place!.city}';
    cityOf[key] = p.place!;
    final d = p.takenAt!;
    days.putIfAbsent(key, () => {}).add('${d.year}-${d.month}-${d.day}');
    if (first[key] == null || d.isBefore(first[key]!)) first[key] = d;
    if (last[key] == null || d.isAfter(last[key]!)) last[key] = d;
  }
  String? bestKey;
  var bestDays = 0;
  days.forEach((key, set) {
    if (set.length > bestDays) {
      bestDays = set.length;
      bestKey = key;
    }
  });
  if (bestKey == null) return null;
  final span = last[bestKey]!.difference(first[bestKey]!);
  if (bestDays < 8 && span < const Duration(days: 90)) return null;
  final city = cityOf[bestKey]!;
  final lats = <double>[];
  final lngs = <double>[];
  for (final p in items) {
    if (p.place == null || !p.isDomestic || p.inferredPlace || !p.hasGps) {
      continue;
    }
    if ('${p.place!.country}/${p.place!.city}' != bestKey) continue;
    lats.add(p.lat!);
    lngs.add(p.lng!);
  }
  if (lats.isEmpty) return (city: city, lat: city.lat, lng: city.lng);
  double median(List<double> v) {
    final sorted = [...v]..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[mid]
        : (sorted[mid - 1] + sorted[mid]) / 2;
  }

  return (city: city, lat: median(lats), lng: median(lngs));
}

/// 먼 국내 여행 사진에 farDomesticTrip 표시를 붙인다 (#33).
///
/// - 거주지 실제 좌표([inferHomeBase]의 GPS 중앙값)에서
///   [kFarDomesticKm] 넘게 떨어진 국내 GPS 사진은 여행으로
///   분류한다. 일상 국내 사진은 기존대로 제외된다.
/// - 거주지를 추정할 수 없으면 [kFarDomesticRegionCities]의 섬·먼
///   지역 사진만, 촬영일이 21일 이내·기간 45일 이내인 묶음일 때
///   여행으로 본다 (그 지역에 사는 사람의 일상 사진 방지).
/// - 한 도시에서 30일 이상·90일 이상 기간으로 찍힌 사진은 두 번째
///   거주지로 보고 여행으로 보지 않는다.
/// - 표시된 사진은 국내 제외를 빠져 여행 폴더로 정리되고, 무료
///   장수도 해외 여행과 똑같이 차감된다. 출국·귀국 공항 사진
///   규칙([markTripEdgeDomesticPhotos])도 이 여행 구간에 붙는다.
void markFarDomesticTrips(List<PhotoItem> items) {
  for (final p in items) {
    p.farDomesticTrip = false;
  }
  if (!farDomesticTripEnabled || homeCountry.isEmpty) return;
  final domestic = items
      .where(
        (p) =>
            p.place != null &&
            p.isDomestic &&
            p.takenAt != null &&
            !p.inferredPlace &&
            p.hasGps,
      )
      .toList();
  if (domestic.isEmpty) return;
  // 도시별 촬영일/기간 (거주지성 판정용).
  final cityDays = <String, Set<String>>{};
  final cityFirst = <String, DateTime>{};
  final cityLast = <String, DateTime>{};
  for (final p in domestic) {
    final key = '${p.place!.country}/${p.place!.city}';
    final d = p.takenAt!;
    cityDays.putIfAbsent(key, () => {}).add('${d.year}-${d.month}-${d.day}');
    if (cityFirst[key] == null || d.isBefore(cityFirst[key]!)) {
      cityFirst[key] = d;
    }
    if (cityLast[key] == null || d.isAfter(cityLast[key]!)) cityLast[key] = d;
  }
  bool residenceLike(String key) =>
      (cityDays[key]?.length ?? 0) >= 30 &&
      cityLast[key]!.difference(cityFirst[key]!) >= const Duration(days: 90);
  final home = inferHomeBase(items);
  for (final p in domestic) {
    final key = '${p.place!.country}/${p.place!.city}';
    if (residenceLike(key)) continue;
    if (home != null) {
      // 도시 이름이 같아도 실제 좌표가 멀면 여행이다 (집 라벨이
      // 먼 도시로 잡힌 사용자가 그 도시로 실제 여행한 경우).
      final km = _haversineKm(p.lat!, p.lng!, home.lat, home.lng);
      if (km > kFarDomesticKm) p.farDomesticTrip = true;
    } else if (kFarDomesticRegionCities.contains(p.place!.city) &&
        (cityDays[key]?.length ?? 0) <= 21 &&
        cityLast[key]!.difference(cityFirst[key]!) <=
            const Duration(days: 45)) {
      p.farDomesticTrip = true;
    }
  }
}

/// 가장 가까운 공항과 거리(km). GPS가 없으면 null.
/// 공항 목록은 airports.dart의 전 세계 주요 국제공항 (#27).
({AirportInfo airport, double km})? nearestAirport(PhotoItem p) {
  if (p.lat == null || p.lng == null) return null;
  AirportInfo? best;
  var bestKm = double.infinity;
  for (final a in kAirports) {
    final km = _haversineKm(p.lat!, p.lng!, a.lat, a.lng);
    if (km < bestKm) {
      bestKm = km;
      best = a;
    }
  }
  return best == null ? null : (airport: best, km: bestKm);
}

/// 가장 가까운 공항까지 거리(km). GPS가 없으면 null.
double? nearestAirportKm(PhotoItem p) => nearestAirport(p)?.km;

/// 거주 국가 공항 반경 안 GPS 사진인지 (공항 사진 판정).
/// 부지가 큰 공항은 airports.dart의 개별 반경을 쓴다.
bool isAirportPhoto(PhotoItem p, {double radiusKm = kTripEdgeRadiusKm}) {
  final near = nearestAirport(p);
  if (near == null ||
      !sameSovereignCountry(near.airport.country, homeCountry)) {
    return false;
  }
  return near.km <= (near.airport.radiusKm ?? radiusKm);
}

bool _tzInitialized = false;

void _ensureTimeZones() {
  if (_tzInitialized) return;
  tz_data.initializeTimeZones();
  _tzInitialized = true;
}

/// 벽시계 촬영시각을 UTC instant로 바꾼다 (#27).
///
/// 우선순위: EXIF OffsetTimeOriginal → 촬영 위치와 같은 나라의
/// 가장 가까운 공항 시간대(750km 이내) → 경도/15 어림.
/// 폴더 날짜·화면 표시는 기존 현지 날짜를 그대로 쓴다.
DateTime? photoUtcInstant(PhotoItem p) {
  final taken = p.takenAt;
  if (taken == null) return null;
  final wallAsUtc = DateTime.utc(
    taken.year,
    taken.month,
    taken.day,
    taken.hour,
    taken.minute,
    taken.second,
    taken.millisecond,
    taken.microsecond,
  );
  if (p.utcOffset != null) return wallAsUtc.subtract(p.utcOffset!);
  if (p.lat != null && p.lng != null) {
    AirportInfo? best;
    var bestKm = double.infinity;
    for (final a in kAirports) {
      if (p.place != null &&
          !sameSovereignCountry(a.country, p.place!.country)) {
        continue;
      }
      final km = _haversineKm(p.lat!, p.lng!, a.lat, a.lng);
      if (km < bestKm) {
        bestKm = km;
        best = a;
      }
    }
    if (best != null && bestKm <= 750) {
      try {
        _ensureTimeZones();
        final zoned = tz.TZDateTime(
          tz.getLocation(best.tz),
          taken.year,
          taken.month,
          taken.day,
          taken.hour,
          taken.minute,
          taken.second,
          taken.millisecond,
          taken.microsecond,
        );
        return zoned.toUtc();
      } catch (_) {
        // 시간대 데이터에 없는 이름이면 경도 어림으로 폴백한다.
      }
    }
    final approxHours = (p.lng! / 15).round().clamp(-12, 14);
    return wallAsUtc.subtract(Duration(hours: approxHours));
  }
  return wallAsUtc;
}

/// 해외 여행 구간(21일 간격 묶음, [assignTrips]와 같은 기준)의
/// 시작 직전·종료 직후 공항 사진에 tripEdge 표시를 붙인다.
///
/// - 여행 구간은 해외 GPS 사진(추정 분류 제외)만으로 정한다.
///   촬영시간이 수신일로 밀렸을 수 있는 추정 사진은 기준이 되지 않는다.
/// - 거주 국가 공항 반경([radiusKm], 큰 공항은 개별 반경) 안 국내
///   GPS 사진만 대상이다. 공항 밖 국내 사진은 시간 범위 안이어도
///   기본 제외를 유지한다 (집 사진 방지). 국내선 환승으로 여러
///   공항을 거친 사진도 시간 창 안이면 모두 포함한다.
/// - 시간 비교는 UTC로 한다 (#27). 현지 벽시계로 비교하면 장거리
///   노선에서 출국 사진이 첫 해외 사진보다 뒤로 보이거나, 귀국
///   사진이 마지막 해외 사진보다 앞으로 보인다.
/// - 표시된 사진은 국내 제외 규칙에서 빠져 여행 폴더로 정리되고,
///   무료 장수도 다른 정리 사진과 똑같이 차감된다.
/// - 여행 중간(첫~마지막 해외 사진 사이) 사진은 표시하지 않는다.
/// - 해외 사진이 없으면 국내 여행에는 적용하지 않는다.
/// - 재계산 시 옛 표시를 먼저 지워 거주 국가·설정 변경에도 맞게 다시 붙인다.
void markTripEdgeDomesticPhotos(
  List<PhotoItem> items, {
  double radiusKm = kTripEdgeRadiusKm,
  Duration window = kTripEdgeWindow,
}) {
  for (final p in items) {
    p.tripEdge = null;
    p.tripEdgePlace = null;
  }
  // 여행 구간 기준: 해외 사진 + 먼 국내 여행 사진 (#33 국내선 포함).
  final foreign =
      items
          .where(
            (p) =>
                p.place != null &&
                (!p.isDomestic || p.farDomesticTrip) &&
                p.takenAt != null &&
                !p.inferredPlace,
          )
          .map((p) => (photo: p, utc: photoUtcInstant(p)!))
          .toList()
        ..sort((a, b) {
          final byUtc = a.utc.compareTo(b.utc);
          return byUtc != 0 ? byUtc : _byTakenAtThenName(a.photo, b.photo);
        });
  if (foreign.isEmpty) return;
  // 해외 사진만으로 여행 구간 나누기 (UTC 간격 21일 초과면 다른 여행).
  final trips =
      <
        ({PhotoItem first, DateTime firstUtc, PhotoItem last, DateTime lastUtc})
      >[];
  var first = foreign.first;
  var prev = foreign.first;
  for (final entry in foreign.skip(1)) {
    if (entry.utc.difference(prev.utc) > const Duration(days: 21)) {
      trips.add((
        first: first.photo,
        firstUtc: first.utc,
        last: prev.photo,
        lastUtc: prev.utc,
      ));
      first = entry;
    }
    prev = entry;
  }
  trips.add((
    first: first.photo,
    firstUtc: first.utc,
    last: prev.photo,
    lastUtc: prev.utc,
  ));

  for (final p in items) {
    if (p.place == null ||
        !p.isDomestic ||
        p.farDomesticTrip ||
        p.takenAt == null ||
        p.inferredPlace ||
        !isAirportPhoto(p, radiusKm: radiusKm)) {
      continue;
    }
    final utc = photoUtcInstant(p)!;
    for (final trip in trips) {
      if (!utc.isAfter(trip.firstUtc) &&
          trip.firstUtc.difference(utc) <= window) {
        p.tripEdge = TripEdgeKind.departure;
        p.tripEdgePlace = trip.first.place;
        p.tripLabel = trip.first.tripLabel;
        p.segmentDate = trip.first.segmentDate;
        break;
      }
      if (!utc.isBefore(trip.lastUtc) &&
          utc.difference(trip.lastUtc) <= window) {
        p.tripEdge = TripEdgeKind.arrival;
        p.tripEdgePlace = trip.last.place;
        p.tripLabel = trip.last.tripLabel;
        p.segmentDate = trip.last.segmentDate;
        break;
      }
    }
  }
}

String _partValueFor(
  NamePart part,
  PhotoItem p,
  String folderLang,
  AppStrings fs,
) => switch (part) {
  NamePart.date => p.segmentDate ?? fs.unknownDate,
  // 출국·귀국일 국내 사진은 합류할 여행 나라의 국기를 쓴다.
  NamePart.flag =>
    p.tripEdgePlace != null
        ? flagEmoji(p.tripEdgePlace!.country)
        : p.place == null
        ? ''
        : flagEmoji(p.place!.country),
  NamePart.country => p.countryOf(folderLang, fs),
  NamePart.city => p.cityOf(folderLang, fs),
};

String composedFolderName(
  PhotoItem p, {
  required List<NamePart> nameParts,
  required String folderLang,
  required AppStrings fs,
  bool excludeCountry = false,
}) {
  final parts = nameParts
      .where((part) => !(excludeCountry && part == NamePart.country))
      .map((part) => _partValueFor(part, p, folderLang, fs))
      .where((v) => v.isNotEmpty)
      .toList();
  if (parts.isEmpty) return p.countryOf(folderLang, fs);
  return parts.join('_');
}

/// 정리 목적지 폴더 조각들 (순수 함수 — 미리보기와 실행이 같은 값을 쓴다).
/// 모든 조각은 정제돼 경로를 벗어나지 않는다.
List<String> destSegmentsFor(
  PhotoItem p, {
  required bool dateOnly,
  DateTime? periodStart,
  DateTime? periodEnd,
  bool inTravelPeriod = false,
  String travelFolderName = '',
  required List<NamePart> nameParts,
  required DepthMode depth,
  bool nestInCountry = false,
  required String folderLang,
  required AppStrings fs,
}) {
  List<String> clean(List<String> segs) =>
      segs.map(sanitizeFolderSegment).toList();
  // 날짜 방식: 나라 구분 없이 기간 날짜 폴더 하나로
  if (dateOnly && periodStart != null && periodEnd != null) {
    return clean([fs.rootFolder, dateRangeFolderName(periodStart, periodEnd)]);
  }
  if (inTravelPeriod) return clean([fs.rootFolder, travelFolderName]);
  final country = p.countryOf(folderLang, fs);
  final city = p.cityOf(folderLang, fs);
  final needCityFolder =
      depth == DepthMode.countryCity && !nameParts.contains(NamePart.city);
  if (nestInCountry) {
    final inner = composedFolderName(
      p,
      nameParts: nameParts,
      folderLang: folderLang,
      fs: fs,
      excludeCountry: true,
    );
    return clean([
      fs.rootFolder,
      country,
      if (inner != country) inner,
      if (needCityFolder) city,
    ]);
  }
  return clean([
    fs.rootFolder,
    composedFolderName(p, nameParts: nameParts, folderLang: folderLang, fs: fs),
    if (needCityFolder) city,
  ]);
}

List<PhotoItem> _samplePhotos() {
  final samples = <(String, double, double, Color, IconData, DateTime?)>[
    (
      '퀸스타운 호수.jpg',
      -45.0312,
      168.6626,
      const Color(0xFFA8D8EA),
      Icons.landscape,
      DateTime(2026, 11, 30),
    ),
    (
      '와나카 나무.jpg',
      -44.7032,
      169.1321,
      const Color(0xFFB8E6C8),
      Icons.park,
      DateTime(2026, 12, 1),
    ),
    (
      '테카포 별.jpg',
      -44.0047,
      170.4776,
      const Color(0xFFC3B2E8),
      Icons.nightlight_round,
      DateTime(2026, 11, 29),
    ),
    (
      '오클랜드 항구.jpg',
      -36.8485,
      174.7633,
      const Color(0xFF9FD8D0),
      Icons.sailing,
      DateTime(2026, 11, 27),
    ),
    (
      '그린델발트.jpg',
      46.6244,
      8.0414,
      const Color(0xFFBFE3B4),
      Icons.terrain,
      DateTime(2026, 2, 25),
    ),
    (
      '체르마트 마터호른.jpg',
      46.0207,
      7.7491,
      const Color(0xFFD6EAF8),
      Icons.filter_hdr,
      DateTime(2026, 3, 2),
    ),
    (
      '제네바 호수.jpg',
      46.2044,
      6.1432,
      const Color(0xFFAED6F1),
      Icons.waves,
      DateTime(2026, 3, 5),
    ),
    (
      '산토리니 이아.jpg',
      36.4618,
      25.3753,
      const Color(0xFFF9D5E5),
      Icons.wb_sunny,
      DateTime(2026, 1, 10),
    ),
    (
      '아테네 아크로폴리스.jpg',
      37.9715,
      23.7267,
      const Color(0xFFFDEBD0),
      Icons.account_balance,
      DateTime(2026, 12, 20),
    ),
    (
      '교토 골목.jpg',
      35.0116,
      135.7681,
      const Color(0xFFF5CBA7),
      Icons.temple_buddhist,
      DateTime(2026, 4, 3),
    ),
    (
      '도쿄 타워.jpg',
      35.6586,
      139.7454,
      const Color(0xFFFADBD8),
      Icons.location_city,
      DateTime(2026, 4, 6),
    ),
    (
      '서울 한강.jpg',
      37.5285,
      126.9327,
      const Color(0xFFD5F5E3),
      Icons.landscape,
      DateTime(2026, 5, 10),
    ),
    ('스크린샷.png', 0, 0, const Color(0xFFEAEDED), Icons.screenshot_monitor, null),
  ];
  final items = samples.map((s) {
    if (s.$2 == 0 && s.$3 == 0) {
      return PhotoItem(
        path: '',
        name: s.$1,
        sampleColor: s.$4,
        sampleIcon: s.$5,
      );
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
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: skinNotifier,
    builder: (context, _, _) => ValueListenableBuilder<int>(
      valueListenable: styleNotifier,
      builder: (context, _, _) => ValueListenableBuilder<String>(
        valueListenable: uiLangNotifier,
        builder: (context, _, _) => _buildApp(context),
      ),
    ),
  );

  Widget _buildApp(BuildContext context) {
    return MaterialApp(
      title: 'PinPiece',
      debugShowCheckedModeBanner: false,
      locale: Locale(uiLangNotifier.value),
      supportedLocales: const [Locale('ko'), Locale('en'), Locale('ja')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Pretendard',
        colorScheme: ColorScheme.light(
          primary: kTeal,
          onPrimary: Colors.white,
          secondary: kAmber,
          surface: kCard,
          onSurface: kInk,
        ),
        scaffoldBackgroundColor: kCream,
        // 상용앱 타이포 체계: 큰 굵은 제목, 촘촘한 자간, 넉넉한 행간
        textTheme: TextTheme(
          displaySmall: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            height: 1.2,
            color: kInk,
          ),
          headlineMedium: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            height: 1.25,
            color: kInk,
          ),
          headlineSmall: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            height: 1.3,
            color: kInk,
          ),
          titleLarge: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            height: 1.3,
            color: kInk,
          ),
          titleMedium: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            height: 1.35,
            color: kInk,
          ),
          titleSmall: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            height: 1.35,
            color: kInk,
          ),
          bodyLarge: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.2,
            height: 1.5,
            color: kInk,
          ),
          bodyMedium: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.15,
            height: 1.5,
            color: kInk,
          ),
          bodySmall: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.1,
            height: 1.45,
            color: kMuted,
          ),
          labelLarge: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: kInk,
          ),
          labelMedium: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
            color: kInk,
          ),
          labelSmall: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
            color: kMuted,
          ),
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: kCream,
          foregroundColor: kInk,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: kInk,
          ),
        ),
        cardTheme: CardThemeData(
          color: kCard,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: kBorder),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: kTeal,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 54),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            textStyle: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: kTealDark,
            minimumSize: const Size(0, 50),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            textStyle: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
            side: BorderSide(color: kBorder, width: 1.4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: kTealDark,
            textStyle: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: kMint,
          selectedColor: kTeal,
          labelStyle: TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: kInk,
          ),
          secondaryLabelStyle: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: BorderSide(color: kBorder),
          ),
          showCheckmark: false,
        ),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: SegmentedButton.styleFrom(
            backgroundColor: kMint,
            foregroundColor: kInk,
            selectedBackgroundColor: kTeal,
            selectedForegroundColor: Colors.white,
            textStyle: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
            side: BorderSide(color: kBorder),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: kMint,
          hintStyle: TextStyle(color: kMuted),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: kBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: kBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: kTeal, width: 1.6),
          ),
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: kCard,
          surfaceTintColor: Colors.transparent,
          showDragHandle: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: kCard,
          surfaceTintColor: Colors.transparent,
          elevation: 8,
          shadowColor: const Color(0x26000000),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: kBorder, width: 1.2),
          ),
          titleTextStyle: TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 19,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: kInk,
          ),
          contentTextStyle: TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 15,
            fontWeight: FontWeight.w500,
            height: 1.5,
            color: kInk,
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: kInk,
          contentTextStyle: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        listTileTheme: ListTileThemeData(
          titleTextStyle: TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: kInk,
          ),
          subtitleTextStyle: TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            height: 1.45,
            color: kMuted,
          ),
        ),
        dividerTheme: DividerThemeData(color: kBorder, thickness: 1),
        progressIndicatorTheme: ProgressIndicatorThemeData(
          color: kTeal,
          linearTrackColor: kMint,
        ),
      ),
      home: const HomePage(),
    );
  }
}

enum OrganizeMode { copy, move }

enum FolderLang { followUi, ko, en, ja }

enum DepthMode { countryOnly, countryCity }

enum PeriodMode { all, last7, last30, custom }

enum DestChoice { appFolder, pickedFolder }

/// 폴더 이름 조각
enum NamePart { date, flag, country, city }

/// 앱 모드: 뷰(지도+결과) / 정리(폴더 구성) / 여행(기간+폴더 이름)
enum AppMode { view, organize, travel }

/// GPS 없는 사진 추정 분류 적용 방식
enum InferredMode { askEach, auto }

const _saf = MethodChannel('pinpiece/saf');

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

/// 파란 그라데이션 실행 버튼. onPressed가 null이면 비활성(민트색)으로
/// 보인다. 정리 완료 상태에서는 비활성 + '정리 완료' 라벨로 쓴다.
class GradientActionButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final IconData icon;
  final String label;
  final double height;
  const GradientActionButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.height = 54,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: Ink(
        decoration: BoxDecoration(
          gradient: enabled ? kBlueGradient : null,
          color: enabled ? null : kMint,
          borderRadius: BorderRadius.circular(14),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: kSkin.accent.withValues(alpha: 0.35),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPressed,
          child: SizedBox(
            height: height,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 21, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 정리 완료 판정용 대상 키: 사진 식별자 + 목적지 폴더 + 복사/이동 +
/// 저장 위치. 선택이나 미리보기(폴더 구조 등)가 바뀌면 키가 달라져
/// 정리 버튼이 다시 활성화된다.
String organizeTargetKey(
  PhotoItem p, {
  required String destPath,
  required String mode,
  required String destChoice,
  String? destTreeUri,
}) =>
    '${p.uri}|${p.path}|${p.name}|'
    '${p.takenAt?.millisecondsSinceEpoch ?? 0}|'
    '$destPath|$mode|$destChoice|${destTreeUri ?? ''}';

/// 현재 대상이 전부 이미 정리 완료됐는지 (버튼 비활성화 판정).
bool allTargetsOrganized(List<String> targetKeys, Set<String> completedKeys) =>
    targetKeys.isNotEmpty && targetKeys.every(completedKeys.contains);


/// 스탬프(나라) 식별 키: 표시 언어가 바뀌어도 같은 스탬프를 가리키도록
/// 한국어 나라명을 쓴다. 공항 합류 사진은 합류 여행 나라 기준.
String stampKeyOf(PhotoItem p) =>
    (p.tripEdgePlace ?? p.place)?.country ?? '';

/// 지운 스탬프를 지도·스탬프 표시에서만 뺀다. 폴더 미리보기와
/// 정리된 폴더·사진 파일은 그대로다 (#39 지도에서 숨기기와 같은 저장 방식).
List<PhotoItem> stampVisiblePhotos(
  List<PhotoItem> photos,
  Set<String> hiddenStamps,
) => hiddenStamps.isEmpty
    ? photos
    : photos.where((p) => !hiddenStamps.contains(stampKeyOf(p))).toList();

class _HomePageState extends State<HomePage> {
  final _picker = ImagePicker();
  List<PhotoItem> _photos = [];
  AppMode _appMode = AppMode.view;
  String? _selectedCountry; // 폴더명 언어 표기
  String? _selectedCityKey; // '나라(한국어)/도시(한국어)'
  int _viewTab = 0; // 0 지도 앨범 1 폴더 미리보기 2 나라 스탬프
  String? _folderOpenKey; // 폴더 미리보기에서 펼쳐 사진 목록을 보는 폴더
  String _sortMode = 'date'; // date / country / city
  double _focusZoom = 5;
  double? _focusLat;
  double? _focusLng;
  bool _busy = false;
  bool _organizing = false;
  bool _organizeCancelRequested = false;
  int _organizeDone = 0;
  int _organizeTotal = 0;

  /// 현재 사진이 앨범 불러오기에서 왔는지 (K-1). 기간을 바꾸면 앨범을
  /// 그 기간 조건으로 다시 불러와 오래된 여행도 빠지지 않게 한다.
  bool _photosFromAlbums = false;

  /// 앨범 불러오기가 상한에 잘렸을 때의 (전체, 불러온 수, 기간 설정 여부).
  /// 기간 칩 아래에 안내를 계속 보여 준다. 잘리지 않았으면 null.
  (int, int, bool)? _albumTruncated;

  /// 기기 Android SDK (휴지통·Android 10 안내 문구 분기용). 모르면 0.
  int _sdkInt = 0;

  /// 정리 중 화면 켜 두기 중첩 깊이 (K-2). 재시도가 겹쳐도 마지막에 끈다.
  int _keepScreenOnDepth = 0;

  /// 되돌리기 기록(저널) 목록 (#40). 최신순으로만 되돌린다.
  List<OrganizeJournal> _journals = [];
  String _pkgName = '';
  int _installTimeMs = 0;
  bool _undoing = false;
  bool _undoCancelRequested = false;

  OrganizeJournal? get _latestUndoable => latestUndoable(
    _journals,
    pkg: _pkgName,
    installTimeMs: _installTimeMs,
  );

  /// 정리 결과 누적 라이브러리. 뷰모드(지도 앨범·나라 스탬프)는 현재
  /// 선택이 아니라 이 누적 결과를 보여 준다. 정리할 때마다 쌓이고,
  /// 앱 시작 시 정리 폴더 스캔으로 기존 정리분까지 복원한다.
  List<LibraryEntry> _library = [];

  /// 지운 스탬프(나라 키). settings.json에 저장돼 재실행·재스캔 후에도
  /// 되살아나지 않는다. settings.json은 백업 제외 대상이다.
  final Set<String> _hiddenStamps = {};
  List<PhotoItem> _libraryPhotos = [];

  /// 뷰모드 표시 대상: 누적 정리 결과가 있으면 그것, 없으면 현재 선택
  /// 미리보기(샘플 포함)를 그대로 보여 준다.
  List<PhotoItem> get _viewPhotos =>
      _libraryPhotos.isNotEmpty ? _libraryPhotos : _visiblePhotos;

  void _setLibrary(List<LibraryEntry> entries) {
    _library = entries;
    _libraryPhotos = entries.map(_photoItemOfLibraryEntry).toList();
    if (_libraryPhotos.isNotEmpty) _assignTrips(_libraryPhotos);
  }

  PhotoItem _photoItemOfLibraryEntry(LibraryEntry e) {
    final item = PhotoItem(
      path: '',
      uri: e.uri,
      name: e.name,
      lat: e.lat,
      lng: e.lng,
      takenAt: e.takenMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(e.takenMs)
          : null,
      place: CityInfo(e.city, e.country, e.lat, e.lng),
      isVideo: e.isVideo,
    );
    return item;
  }

  Future<File> _libraryFile() async {
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/library.json');
  }

  Future<void> _saveLibrary() async {
    try {
      final f = await _libraryFile();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(
        jsonEncode(_library.map((e) => e.toJson()).toList()),
        flush: true,
      );
      await tmp.rename(f.path);
    } catch (e) {
      _log('라이브러리 저장 실패: $e');
    }
  }

  Future<void> _loadLibrary() async {
    try {
      final f = await _libraryFile();
      if (await f.exists()) {
        final decoded = jsonDecode(await f.readAsString());
        if (decoded is List) {
          final entries = decoded
              .whereType<Map>()
              .map(
                (m) => LibraryEntry.fromJson(
                  Map<String, dynamic>.from(m),
                ),
              )
              .whereType<LibraryEntry>()
              .toList();
          if (mounted && entries.isNotEmpty) {
            setState(() => _setLibrary(mergeLibrary(const [], entries)));
          }
        }
      }
    } catch (e) {
      _log('라이브러리 불러오기 실패: $e');
    }
    await _scanOrganizedFolders();
  }

  /// 정리 폴더를 스캔해 기존 정리 결과를 라이브러리에 복원한다.
  /// 기존 항목이 우선이라 정리 때 저장한 사진별 도시는 덮어쓰지
  /// 않고(L-1), 새로 발견한 파일만 장소를 정해 추가한다.
  /// 전체 사진 접근일 때만 스캔 대조로 사라진 항목을 지운다.
  Future<void> _scanOrganizedFolders() async {
    try {
      final level = await _saf.invokeMethod<String>('photoAccessLevel');
      final raw = await _saf.invokeListMethod<dynamic>('listOrganizedMedia');
      if (raw != null) {
        final scanned = await _libraryEntriesFromScan(
          raw.whereType<Map>().toList(),
          source: 'mediastore',
        );
        if (!mounted) return;
        setState(() {
          _setLibrary(
            level == 'full'
                ? reconcileLibraryWithScan(
                    _library,
                    scanned,
                    source: 'mediastore',
                  )
                : mergeScannedLibrary(
                      _library,
                      scanned,
                      source: 'mediastore',
                      pruneMissing: false,
                    ),
          );
        });
        await _saveLibrary();
      }
    } catch (e) {
      _log('정리 폴더 스캔 실패: $e');
    }
    // SAF 지정 폴더도 같은 방식으로 복원한다.
    final treeUri = _destTreeUri;
    if (treeUri == null || treeUri.isEmpty) return;
    try {
      final raw = await _saf.invokeListMethod<dynamic>('listAllFiles', {
        'treeUri': treeUri,
      });
      if (raw == null) return;
      final files = raw
          .whereType<Map>()
          .where((m) {
            final rel = m['relPath']?.toString() ?? '';
            // 정리 루트 폴더(여행사진 등) 아래 파일만 대상.
            return _organizedRootNames.any((r) => rel.startsWith('$r/'));
          })
          .map(
            (m) => <String, dynamic>{
              'uri': m['uri'],
              'name': m['name'],
              'rel': (m['relPath']?.toString() ?? '').substring(
                0,
                (m['relPath']?.toString() ?? '').lastIndexOf('/'),
              ),
              'taken': 0,
              'modified': m['modified'],
              'isVideo': (m['mime']?.toString() ?? '').startsWith('video/'),
            },
          )
          .toList();
      final scanned = await _libraryEntriesFromScan(files, source: 'saf');
      if (!mounted) return;
      setState(() {
        _setLibrary(
          reconcileLibraryWithScan(_library, scanned, source: 'saf'),
        );
      });
      await _saveLibrary();
    } catch (e) {
      _log('지정 폴더 스캔 실패: $e');
    }
  }

  /// 스캔 파일 목록을 라이브러리 항목으로 바꾼다(L-1).
  /// 이미 라이브러리에 있는 파일은 기존 항목을 그대로 돌려주고
  /// EXIF를 읽지 않는다. 새로 발견한 파일만 장소를 정한다:
  /// 폴더 이름의 나라를 먼저 믿고 GPS는 그 나라 안 도시 선택에만
  /// 쓰며, 나라가 없는 날짜 폴더는 사진별 GPS로 정하고 GPS가
  /// 없으면 지도에서 제외한다. 표지 파일(_표지)은 제외한다.
  Future<List<LibraryEntry>> _libraryEntriesFromScan(
    List<Map<dynamic, dynamic>> files, {
    required String source,
  }) async {
    final existingByKey = {for (final e in _library) e.key: e};
    final byFolder = <String, List<Map<dynamic, dynamic>>>{};
    for (final m in files) {
      final name = m['name']?.toString() ?? '';
      if (name.startsWith('_표지')) continue;
      final rel = m['rel']?.toString() ?? '';
      byFolder.putIfAbsent(rel, () => []).add(m);
    }
    final out = <LibraryEntry>[];
    for (final folder in byFolder.entries) {
      final newFiles = <Map<dynamic, dynamic>>[];
      for (final m in folder.value) {
        final uri = m['uri']?.toString() ?? '';
        final existing = existingByKey[uri];
        if (existing != null) {
          out.add(existing);
        } else {
          newFiles.add(m);
        }
      }
      if (newFiles.isEmpty) continue; // 새 파일 없는 폴더는 EXIF 생략
      final folderPlace = _placeFromFolderName(folder.key);
      if (folderPlace == null) {
        // 날짜 폴더 등 나라를 모르는 폴더: 사진별 GPS로 정한다.
        for (final m in newFiles) {
          final gps = await _readScanGps(m);
          if (gps == null) continue; // GPS 없으면 지도 제외
          final place = nearestCity(gps.$1, gps.$2).city;
          out.add(_scanEntry(m, place, source));
        }
        continue;
      }
      // 폴더 이름의 나라 우선. 도시가 이름에 있으면 그대로 쓰고,
      // 없으면 대표 파일 GPS로 그 나라 안의 도시만 고른다.
      var place = folderPlace;
      if (place.city.isEmpty) {
        var tried = 0;
        for (final m in newFiles) {
          if (tried >= 3) break;
          if (m['isVideo'] == true) continue;
          tried++;
          final gps = await _readScanGps(m);
          if (gps == null) continue;
          final near = nearestCity(gps.$1, gps.$2).city;
          if (near.country == place.country) {
            place = near;
            break;
          }
          // 국경 근처라 옆 나라로 판정돼도 폴더 나라를 믿고 계속 찾는다.
        }
      }
      for (final m in newFiles) {
        out.add(_scanEntry(m, place, source));
      }
    }
    return out;
  }

  Future<(double, double)?> _readScanGps(Map<dynamic, dynamic> m) async {
    try {
      final exif = await _saf.invokeMapMethod<String, dynamic>('readExif', {
        'uri': m['uri']?.toString() ?? '',
        'isVideo': m['isVideo'] == true,
      });
      final lat = (exif?['lat'] as num?)?.toDouble();
      final lng = (exif?['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) return (lat, lng);
    } catch (_) {}
    return null;
  }

  LibraryEntry _scanEntry(
    Map<dynamic, dynamic> m,
    CityInfo place,
    String source,
  ) {
    final taken = (m['taken'] as num?)?.toInt() ?? 0;
    final modified = (m['modified'] as num?)?.toInt() ?? 0;
    return LibraryEntry(
      uri: m['uri']?.toString() ?? '',
      name: m['name']?.toString() ?? '',
      country: place.country,
      city: place.city,
      lat: place.lat,
      lng: place.lng,
      takenMs: taken > 0 ? taken : modified,
      isVideo: m['isVideo'] == true,
      folderRel: m['rel']?.toString() ?? '',
      source: source,
    );
  }

  /// 폴더 이름(예: 26.01_🇨🇭_스위스, 스위스/26.01_취리히)에서
  /// 나라·도시를 찾는다. GPS를 못 읽은 폴더의 폴백.
  CityInfo? _placeFromFolderName(String rel) {
    final tokens = rel
        .split(RegExp(r'[/_]'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    CityInfo? byCity;
    String? country;
    for (final token in tokens) {
      for (final c in kCities) {
        if (token == c.city ||
            token == cityNameIn(c.city, 'en') ||
            token == cityNameIn(c.city, 'ja')) {
          byCity = c;
        }
        if (token == c.country ||
            token == countryNameIn(c.country, 'en') ||
            token == countryNameIn(c.country, 'ja')) {
          country = c.country;
        }
      }
    }
    if (byCity != null && (country == null || byCity.country == country)) {
      return byCity;
    }
    if (country != null) {
      final cities = kCities.where((c) => c.country == country).toList();
      if (cities.isEmpty) return null;
      final lat =
          cities.map((c) => c.lat).reduce((a, b) => a + b) / cities.length;
      final lng =
          cities.map((c) => c.lng).reduce((a, b) => a + b) / cities.length;
      return CityInfo('', country, lat, lng);
    }
    return byCity;
  }

  /// 이번 선택에서 정리 완료된 대상 키. 현재 대상이 전부 여기 있으면
  /// 정리 버튼을 '정리 완료'로 비활성화한다. 새 선택을 불러오면 비운다.
  final Set<String> _completedOrganizeKeys = {};
  bool _isSample = false;
  OrganizeMode _mode = OrganizeMode.copy;
  FolderLang _folderLang = FolderLang.followUi;
  DepthMode _depth = DepthMode.countryOnly;
  PeriodMode _periodMode = PeriodMode.all;
  DateTimeRange? _customPeriod;
  PeriodFolderMode _periodFolderMode = PeriodFolderMode.gps;
  bool _includeDomestic = false;
  InferredMode _inferredMode = InferredMode.askEach;
  bool _inferredModeChosen = false;
  bool _showRoute = false;
  List<NamePart> _nameParts = [NamePart.date, NamePart.flag, NamePart.country];
  bool _nestInCountry = false; // UI 제거됨(0.3.4), 항상 조합 이름만 사용
  DestChoice _destChoice = DestChoice.appFolder;
  String? _destTreeUri;
  String? _destTreeName;
  List<String> _selectedAlbumIds = [];
  List<String> _selectedAlbumNames = []; // PinPiece 앨범 이동 경고용
  List<String> _selectedAlbumPaths = []; // 선택 앨범 상대 경로 (정리된 앨범 판정)
  bool _needsHomeCountryConfirm = false; // 신규 사용자 첫 실행 확인 흐름
  bool _homeCountryConfirmed = false; // 거주 국가 확인 완료 (R-8 재확인 방지)
  bool _homeCountryReconfirm = false; // 0.5.19 저장값 재확인 흐름인지
  int _nativeLogsPulled = 0; // 개발자 메뉴 로그에 반영한 네이티브 로그 수
  bool _partialNoticeShown = false; // 부분 접근 안내 세션당 1회
  final Map<String, String> _covers = {};
  final Map<String, String> _memos = {};
  int _organizedCount = 0;
  // 이미 정리한 사진 고유 키 — 같은 사진 재실행 시 무료 장수 중복 차감 방지
  final Set<String> _organizedKeys = {};
  // 기본 키(이름+촬영시각+크기 해시)만 따로 모아 Block Store에 저장한다.
  // URI 키는 _organizedKeys(로컬 설정)에만 둔다 (N-8).
  final Set<String> _organizedIdentityKeys = {};
  bool _oldFolderNoticeShown = false;
  // 평생 이용권: 스토어 재조회 결과가 기준, 로컬 값은 캐시.
  bool _lifetimeOwned = false;
  EntitlementPhase _entitlementPhase = EntitlementPhase.unknown;
  String? _lifetimePrice; // 스토어에서 받아온 가격 표시 문자열
  final BlockStoreCounter _blockStore = BlockStoreCounter();
  late final LifetimeBilling _billing = LifetimeBilling(
    onPhase: (phase) {
      if (!mounted) return;
      setState(() {
        _entitlementPhase = phase;
        _lifetimeOwned = phase == EntitlementPhase.owned;
      });
      _saveSettings();
    },
    onNotice: (notice) {
      switch (notice) {
        case BillingNotice.purchased:
          _toast(_s.purchaseSuccess);
        case BillingNotice.restored:
          _toast(_s.restoreSuccess);
        case BillingNotice.restoreNone:
          _toast(_s.restoreNone);
        case BillingNotice.pending:
          _toast(_s.purchasePending);
        case BillingNotice.canceled:
          _toast(_s.purchaseCanceled);
        case BillingNotice.failed:
          _toast(_s.purchaseFailed);
        case BillingNotice.storeUnavailable:
          _toast(_s.storeUnavailable);
        case BillingNotice.productNotFound:
          _toast(_s.productNotReady);
      }
    },
    onPrice: (price) {
      if (mounted) setState(() => _lifetimePrice = price);
    },
    log: _log,
  );
  // 여행 모드 (기본 숨김, 설정 > 개발자 메뉴에서 켜면 메인에 표시)
  bool _travelModeEnabled = false;
  DateTimeRange? _travelPeriod;
  String _travelFolderName = '';
  String _travelNameTemplate =
      'custom'; // custom | dateFlagCountry | dateCountry | flagCountryCity
  final List<String> _logs = [];
  AppStrings _s = const AppStrings('ko');

  String get _folderLangCode => switch (_folderLang) {
    FolderLang.followUi => _s.lang,
    FolderLang.ko => 'ko',
    FolderLang.en => 'en',
    FolderLang.ja => 'ja',
  };
  AppStrings get _fs => AppStrings(_folderLangCode);

  void _log(String msg) {
    _logs.add('${DateTime.now().toIso8601String()} $msg');
    if (_logs.length > 200) _logs.removeAt(0);
  }

  /// 네이티브 실패 로그(앨범 조회 실패·표지 삭제 거부 등)를
  /// 개발자 메뉴 로그로 가져온다.
  Future<void> _pullNativeLogs() async {
    try {
      final raw = await _saf.invokeListMethod<dynamic>('nativeLogs');
      final logs = (raw ?? []).map((e) => e.toString()).toList();
      if (logs.length < _nativeLogsPulled) _nativeLogsPulled = 0;
      for (var i = _nativeLogsPulled; i < logs.length; i++) {
        _log('[네이티브] ${logs[i]}');
      }
      _nativeLogsPulled = logs.length;
    } catch (_) {}
  }

  // 사진 분류(불러오기) 진행 팝업 상태
  bool _classifyCancelRequested = false;
  bool _classifyDialogOpen = false;
  final ValueNotifier<(int, int)> _classifyProgress = ValueNotifier((0, 0));

  /// "사진 분류 중이에요" 팝업을 띄운다. 취소 버튼으로 중단 가능.
  /// 닫을 때는 [_closeClassifyDialog]를 부른다.
  void _showClassifyDialog(int total) {
    _classifyCancelRequested = false;
    _classifyDialogOpen = true;
    _classifyProgress.value = (0, total);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        // 뒤로가기로 닫으면 분류 취소로 처리
        onPopInvokedWithResult: (_, _) {
          _classifyDialogOpen = false;
          _classifyCancelRequested = true;
        },
        child: Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 32),
          child: ClassifyProgressCard(
            strings: _s,
            progress: _classifyProgress,
            onCancel: () => _classifyCancelRequested = true,
          ),
        ),
      ),
    );
  }

  void _closeClassifyDialog() {
    if (_classifyDialogOpen && mounted) {
      _classifyDialogOpen = false;
      Navigator.pop(context);
    }
  }

  DateTimeRange? get _period {
    final now = DateTime.now();
    return switch (_periodMode) {
      PeriodMode.all => null,
      PeriodMode.last7 => DateTimeRange(
        start: now.subtract(const Duration(days: 7)),
        end: now,
      ),
      PeriodMode.last30 => DateTimeRange(
        start: DateTime(now.year, now.month - 1, now.day),
        end: now,
      ),
      PeriodMode.custom => _customPeriod,
    };
  }

  List<PhotoItem> get _periodPhotos {
    final period = _period;
    if (period == null) return _photos;
    return _photos
        .where((p) => isInPeriod(p.takenAt, period.start, period.end))
        .toList();
  }

  /// 날짜 방식이 실제로 적용 중인지 (기간이 설정돼 있을 때만).
  /// 앨범/사진 직접 선택 시 기간이 전체로 초기화되므로 자동으로 꺼진다.
  bool get _dateOnlyActive =>
      _period != null && _periodFolderMode == PeriodFolderMode.dateOnly;

  /// 국내 사진은 기본 제외 (직접 고른 사진·옵션 켠 경우 포함).
  /// 날짜 방식에서는 GPS를 확인하지 않으므로 국내·무GPS 사진도 모두 포함.
  List<PhotoItem> get _visiblePhotos => _periodPhotos
      .where(
        (p) => isVisiblePhoto(
          p,
          includeDomestic: _includeDomestic,
          dateOnly: _dateOnlyActive,
        ),
      )
      .toList();

  int get _domesticExcluded => _periodPhotos.length - _visiblePhotos.length;

  @override
  void initState() {
    super.initState();
    _loadSettings().then((_) async {
      if (_needsHomeCountryConfirm && mounted) {
        await _confirmHomeCountry();
      }
      // 로컬 캐시로 먼저 표시하고, 스토어 재조회로 이용권을 확정한다.
      _billing.seedCachedOwned(_lifetimeOwned);
      if (_lifetimeOwned) _entitlementPhase = EntitlementPhase.owned;
      await _mergeBlockStoreCounter();
      await _billing.init();
    });
    _saf
        .invokeMethod<int>('sdkInt')
        .then((v) {
          if (mounted && v != null) setState(() => _sdkInt = v);
        })
        .catchError((_) {});
    _loadJournals();
    _loadDestFolder().then((_) => _loadLibrary());
  }

  // ---------- 되돌리기 기록(저널) ----------
  Future<Directory> _journalDir() async {
    try {
      final path = await _saf.invokeMethod<String>('journalDir');
      if (path != null && path.isNotEmpty) return Directory(path);
    } catch (_) {}
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/organize_journal');
  }

  Future<void> _loadJournals() async {
    try {
      final info = await _saf.invokeMapMethod<String, dynamic>(
        'appInstallInfo',
      );
      _pkgName = info?['pkg']?.toString() ?? '';
      _installTimeMs = (info?['installTime'] as num?)?.toInt() ?? 0;
      _sdkInt = (info?['sdk'] as num?)?.toInt() ?? _sdkInt;
    } catch (_) {}
    try {
      final dir = await _journalDir();
      if (!await dir.exists()) return;
      final loaded = <OrganizeJournal>[];
      await for (final e in dir.list()) {
        if (e is File && e.path.endsWith('.json')) {
          try {
            loaded.add(
              OrganizeJournal.fromJson(
                jsonDecode(await e.readAsString()) as Map<String, dynamic>,
              ),
            );
          } catch (_) {}
        }
      }
      final kept = pruneJournals(
        loaded,
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
      // 보관 정책을 벗어난 기록 파일은 지운다.
      final keptIds = kept.map((j) => j.runId).toSet();
      for (final j in loaded) {
        if (!keptIds.contains(j.runId)) {
          try {
            await File('${dir.path}/${j.runId}.json').delete();
          } catch (_) {}
        }
      }
      if (!mounted) return;
      setState(() => _journals = kept);
      // 정리 중 앱이 죽었던 기록이 있으면 안내한다.
      if (kept.any((j) => j.state == JournalState.running && j.hasPending)) {
        _toast(_s.interruptedOrganizeNote);
      }
    } catch (e) {
      _log('되돌리기 기록 불러오기 실패: $e');
    }
  }

  /// 저널을 원자적으로 저장한다 (임시 파일 → 이름 변경).
  Future<void> _saveJournal(OrganizeJournal journal) async {
    try {
      final dir = await _journalDir();
      await dir.create(recursive: true);
      final tmp = File('${dir.path}/${journal.runId}.json.tmp');
      await tmp.writeAsString(jsonEncode(journal.toJson()), flush: true);
      await tmp.rename('${dir.path}/${journal.runId}.json');
      _journals = pruneJournals(
        [journal, ..._journals.where((j) => j.runId != journal.runId)],
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
      if (mounted) setState(() {});
    } catch (e) {
      _log('되돌리기 기록 저장 실패: $e');
    }
  }

  /// 정리 중에만 화면을 켜 둔다 (K-2). 실패해도 정리는 계속한다.
  Future<void> _setKeepScreenOn(bool on) async {
    if (on) {
      _keepScreenOnDepth++;
      if (_keepScreenOnDepth > 1) return;
    } else {
      if (_keepScreenOnDepth > 0) _keepScreenOnDepth--;
      if (_keepScreenOnDepth > 0) return;
    }
    try {
      await _saf.invokeMethod<bool>('keepScreenOn', {'on': on});
    } catch (_) {}
  }

  @override
  void dispose() {
    _billing.dispose();
    super.dispose();
  }

  /// Block Store에 저장된 무료 카운터와 로컬 값을 병합한다.
  /// 재설치 후에는 로컬이 비어 있어 Block Store 값이 복원되고,
  /// 병합 결과가 달라졌으면 양쪽에 다시 저장한다.
  Future<void> _mergeBlockStoreCounter() async {
    final remote = await _blockStore.load();
    if (_blockStore.available == false) {
      _log('Block Store 사용 불가 — 무료 카운터 로컬 저장으로 폴백: ${_blockStore.lastError}');
    }
    if (remote == null) {
      // 저장된 값이 없으면 현재 로컬 값을 올려둔다.
      await _persistCounterToBlockStore();
      return;
    }
    final merged = mergeCounterOnLoad(
      localCount: _organizedCount,
      localKeys: {..._organizedKeys},
      localIdentityKeys: {..._organizedIdentityKeys},
      remote: remote,
    );
    if (merged.count != _organizedCount ||
        merged.keys.length != _organizedKeys.length ||
        merged.identityKeys.length != _organizedIdentityKeys.length) {
      if (!mounted) return;
      setState(() {
        _organizedCount = merged.count;
        _organizedKeys
          ..clear()
          ..addAll(merged.keys);
        _organizedIdentityKeys
          ..clear()
          ..addAll(merged.identityKeys);
      });
      _log(
        '무료 카운터 병합: 로컬 키 ${_organizedKeys.length}개, '
        'Block Store ${remote.count}장/키 ${remote.keys.length}개 '
        '→ ${merged.count}장 (기본 키 ${merged.identityKeys.length}개)',
      );
      _saveSettings();
    }
    await _persistCounterToBlockStore();
  }

  Future<void> _persistCounterToBlockStore() async {
    // Block Store에는 카운트 + 기본 키만. URI 키는 로컬 설정에만 (N-8).
    final ok = await _blockStore.save(
      blockStoreSnapshot(
        count: _organizedCount,
        identityKeys: _organizedIdentityKeys,
      ),
    );
    if (!ok) {
      _log('Block Store 저장 실패 — 로컬에만 유지: ${_blockStore.lastError}');
    }
  }

  /// 개발자 메뉴 전용: 부풀려진 무료 카운터 정리 (R-1).
  ///
  /// 0.5.20 이하에서 키 개수로 카운트가 2~3배 부풀려진 테스트 기기를
  /// 기본 키 개수 기준으로 다시 세거나([fullReset]=false), 카운터와
  /// 키를 모두 초기화한다. Block Store 값도 함께 덮어쓴다.
  /// 정식 배포 전에는 이 수단을 제거하거나 숨겨야 한다.
  Future<void> _devFixFreeCounter({required bool fullReset}) async {
    if (!kDevMenuEnabled) return; // 릴리스에서는 호출 불가 (D-1)
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(fullReset ? '무료 카운터 초기화' : '무료 카운터 재계산'),
        content: Text(
          fullReset
              ? '정리 장수와 저장된 키를 모두 지워요. 테스트 기기 정리용이에요.'
              : '정리 장수를 기본 키 ${_organizedIdentityKeys.length}개 기준으로 '
                    '다시 세요. 0.5.20 이하에서 부풀려진 카운터를 바로잡는 용도예요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_s.ok),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      if (fullReset) {
        _organizedCount = 0;
        _organizedKeys.clear();
        _organizedIdentityKeys.clear();
      } else {
        _organizedCount = _organizedIdentityKeys.length;
      }
    });
    _log('개발자 메뉴: 무료 카운터 ${fullReset ? '초기화' : '재계산'} → $_organizedCount장');
    _saveSettings();
    await _persistCounterToBlockStore();
    _toast('무료 카운터: $_organizedCount장');
  }

  /// 신규 사용자 첫 실행: 기기 지역으로 잡은 거주 국가 기본값을
  /// 보여주고 확인/변경받는다 (N-2). 목록은 화면 언어 표기순으로
  /// 정렬하고 기기 지역 나라를 맨 위에 두며, 검색할 수 있다 (#31).
  /// 기기 지역이 데이터에 없으면 기본 선택 없이 시작해, 고르기
  /// 전에는 확인 버튼이 비활성이다.
  Future<void> _confirmHomeCountry() async {
    _needsHomeCountryConfirm = false;
    String? selected = homeCountryOptions.contains(homeCountry)
        ? homeCountry
        : null;
    var query = '';
    final deviceCountry = defaultHomeCountry();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) {
          final options = homeCountryOptionsFor(
            _s.lang,
            deviceCountry: deviceCountry,
          );
          final q = query.trim().toLowerCase();
          bool matches(String c) =>
              q.isEmpty ||
              c.toLowerCase().contains(q) ||
              countryNameIn(c, 'en').toLowerCase().contains(q) ||
              countryNameIn(c, 'ja').toLowerCase().contains(q) ||
              countryNameIn(c, _s.lang).toLowerCase().contains(q);
          final filtered = options.where(matches).toList();
          final showNone =
              q.isEmpty || _s.homeCountryNone.toLowerCase().contains(q);
          return AlertDialog(
            title: Text(_s.homeCountryConfirmTitle),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    selected == null
                        ? _s.homeCountryChooseBody
                        : _homeCountryReconfirm
                        ? _s.homeCountryReconfirmBody(
                            countryNameIn(selected!, _s.lang),
                          )
                        : _s.homeCountryConfirmBody(
                            countryNameIn(selected!, _s.lang),
                          ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: InputDecoration(
                      hintText: _s.homeCountrySearch,
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onChanged: (v) => setDialog(() => query = v),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final c in filtered)
                          ListTile(
                            dense: true,
                            leading: Text(flagEmoji(c)),
                            title: Text(countryNameIn(c, _s.lang)),
                            trailing: selected == c
                                ? const Icon(Icons.check_circle)
                                : null,
                            selected: selected == c,
                            onTap: () => setDialog(() => selected = c),
                          ),
                        if (showNone)
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.public),
                            title: Text(_s.homeCountryNone),
                            trailing: selected == ''
                                ? const Icon(Icons.check_circle)
                                : null,
                            selected: selected == '',
                            onTap: () => setDialog(() => selected = ''),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: selected == null ? null : () => Navigator.pop(ctx),
                child: Text(_s.ok),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || selected == null) return;
    setState(() => homeCountry = selected!);
    _homeCountryConfirmed = true;
    _homeCountryReconfirm = false;
    _saveSettings();
  }

  Future<File> _settingsFile() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/settings.json');

  Future<void> _loadSettings() async {
    try {
      final f = await _settingsFile();
      if (!await f.exists()) {
        // 신규 사용자: 기기 언어로 시작하고(#30), 기기 지역 기본값을
        // 첫 실행 확인 흐름에서 보여준다. 데이터에 없는 지역이면
        // 빈 값으로 두고 직접 고르게 한다(#31).
        final lang = resolveUiLang(
          saved: null,
          hasSettingsFile: false,
          deviceLanguageCode:
              WidgetsBinding.instance.platformDispatcher.locale.languageCode,
        );
        if (mounted) {
          setState(() {
            _s = AppStrings(lang);
            uiLangNotifier.value = lang;
          });
        }
        homeCountry = resolveHomeCountry(
          saved: null,
          hasSettingsFile: false,
          localeDefault: defaultHomeCountry(),
        );
        _needsHomeCountryConfirm = true;
        return;
      }
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        final lang = resolveUiLang(
          saved: m['uiLang'] as String?,
          hasSettingsFile: true,
          deviceLanguageCode:
              WidgetsBinding.instance.platformDispatcher.locale.languageCode,
        );
        _s = AppStrings(lang);
        uiLangNotifier.value = lang;
        _folderLang = FolderLang.values.firstWhere(
          (e) => e.name == m['folderLang'],
          orElse: () => FolderLang.followUi,
        );
        _depth = DepthMode.values.firstWhere(
          (e) => e.name == m['depth'],
          orElse: () => DepthMode.countryOnly,
        );
        _appMode = AppMode.values.firstWhere(
          (e) => e.name == m['appMode'],
          orElse: () => AppMode.view,
        );
        _travelNameTemplate = m['travelNameTemplate'] as String? ?? 'custom';
        _travelModeEnabled = travelModeVisible(
          devMenuEnabled: kDevMenuEnabled,
          savedEnabled: m['travelModeEnabled'] == true,
        );
        if (!_travelModeEnabled && _appMode == AppMode.travel) {
          _appMode = AppMode.view;
        }
        if (m['skinV5'] == true) {
          var skinId = m['skin'] as String?;
          if (skinId == 'butter') skinId = 'peach'; // 옛 버터 → 피치
          final skinIdx = kSkins.indexWhere((e) => e.id == skinId);
          if (skinIdx >= 0) skinNotifier.value = skinIdx;
        } else {
          // 새 아이콘 밝은 보라를 기본 테마로 한 번 전환 (이후 설정에서 변경 가능)
          skinNotifier.value = 0;
        }
        styleNotifier.value = m['style'] == 'clean' ? 1 : 0;
        _includeDomestic = m['includeDomestic'] == true;
        farDomesticTripEnabled = m['farDomesticTrip'] != false;
        tripEdgeRadiusKm =
            ((m['tripEdgeRadiusKm'] as num?)?.toDouble() ?? kTripEdgeRadiusKm)
                .clamp(1, 10);
        tripEdgeWindowHours =
            ((m['tripEdgeWindowHours'] as num?)?.toInt() ?? 24).clamp(6, 48);
        // 기존 설정 파일이 있으면 저장값이 없어도 '한국' 유지 (N-2).
        homeCountry = resolveHomeCountry(
          saved: m['homeCountry'] as String?,
          hasSettingsFile: true,
          localeDefault: defaultHomeCountry(),
        );
        // 0.5.19가 기기 언어로 저장했을 수 있는 값은 한 번 재확인 (R-8).
        _homeCountryConfirmed = m['homeCountryConfirmedV2'] == true;
        if (needsHomeCountryReconfirm(
          saved: m['homeCountry'] as String?,
          confirmed: _homeCountryConfirmed,
        )) {
          _needsHomeCountryConfirm = true;
          _homeCountryReconfirm = true;
        } else {
          _homeCountryConfirmed = true;
        }
        _inferredMode = InferredMode.values.firstWhere(
          (e) => e.name == m['inferredMode'],
          orElse: () => InferredMode.askEach,
        );
        _inferredModeChosen = m['inferredMode'] != null;
        _showRoute = m['showRoute'] == true;
        _mode = OrganizeMode.values.firstWhere(
          (e) => e.name == m['mode'],
          orElse: () => OrganizeMode.copy,
        );
        _destChoice = DestChoice.values.firstWhere(
          (e) => e.name == m['destChoice'],
          orElse: () => DestChoice.appFolder,
        );
        _periodMode = PeriodMode.values.firstWhere(
          (e) => e.name == m['periodMode'],
          orElse: () => PeriodMode.all,
        );
        _periodFolderMode = PeriodFolderMode.values.firstWhere(
          (e) => e.name == m['periodFolderMode'],
          orElse: () => PeriodFolderMode.gps,
        );
        if (m['customStart'] != null && m['customEnd'] != null) {
          _customPeriod = DateTimeRange(
            start: DateTime.parse(m['customStart'] as String),
            end: DateTime.parse(m['customEnd'] as String),
          );
        }
        _selectedAlbumIds = initialAlbumSelectionForLaunch(m['albumIds']);
        final parts = (m['nameParts'] as List?)
            ?.map((e) => NamePart.values.where((p) => p.name == e).firstOrNull)
            .whereType<NamePart>()
            .toList();
        if (parts != null && parts.isNotEmpty) {
          _nameParts = parts;
          _nestInCountry = false;
        } else if (m['structure'] == 'countryFirst') {
          _nameParts = [NamePart.date, NamePart.country];
          _nestInCountry = false;
        } else if (m['structure'] == 'dateFirst') {
          _nameParts = [NamePart.date, NamePart.country];
          _nestInCountry = false;
        }
        _hiddenStamps
          ..clear()
          ..addAll(
            (m['hiddenStamps'] as List?)?.map((e) => e.toString()) ?? [],
          );
        _covers.addAll(
          (m['covers'] as Map?)?.map(
                (k, v) => MapEntry(k.toString(), v.toString()),
              ) ??
              {},
        );
        _memos.addAll(
          (m['memos'] as Map?)?.map(
                (k, v) => MapEntry(k.toString(), v.toString()),
              ) ??
              {},
        );
        _organizedCount = (m['organizedCount'] as num?)?.toInt() ?? 0;
        _organizedIdentityKeys
          ..clear()
          ..addAll(
            (m['organizedIdentityKeys'] as List?)?.map(
                  (e) => shortOrganizedKey(e.toString()),
                ) ??
                [],
          );
        _organizedKeys
          ..clear()
          ..addAll(
            // 옛 버전의 긴 고유 키는 짧은 해시 키로 마이그레이션
            (m['organizedKeys'] as List?)?.map(
                  (e) => shortOrganizedKey(e.toString()),
                ) ??
                [],
          );
        _lifetimeOwned = m['lifetimeOwned'] == true;
        _oldFolderNoticeShown = m['oldFolderNoticeShown'] == true;
        if (m['travelStart'] != null && m['travelEnd'] != null) {
          _travelPeriod = DateTimeRange(
            start: DateTime.parse(m['travelStart'] as String),
            end: DateTime.parse(m['travelEnd'] as String),
          );
          _travelFolderName = m['travelFolderName'] as String? ?? '';
        }
      });
    } catch (e) {
      _log('설정 불러오기 실패: $e');
    }
    await _checkOldAppFolder();
  }

  /// 이전 버전 기본 저장 위치(앱 전용 폴더)의 정리 파일 목록.
  /// (파일, Pictures/PinPiece 아래 상대 폴더) 쌍으로 돌려준다.
  Future<List<(File, String)>> _oldAppFolderFiles() async {
    final base = (await getExternalStorageDirectory())?.path;
    if (base == null) return [];
    final out = <(File, String)>[];
    for (final root in ['여행사진', 'TravelPhotos', '旅行写真']) {
      final dir = Directory('$base/$root');
      if (!await dir.exists()) continue;
      await for (final e in dir.list(recursive: true, followLinks: false)) {
        if (e is File && !e.path.endsWith(kTempSuffix)) {
          final rel = e.path.substring(dir.path.length + 1);
          final parts = rel.split('/');
          final sub = parts.length > 1
              ? parts.sublist(0, parts.length - 1).join('/')
              : '';
          out.add((e, sub.isEmpty ? root : '$root/$sub'));
        }
      }
    }
    return out;
  }

  /// 이전 폴더 파일이 남아 있으면 안내하고 [갤러리 폴더로 옮기기]를
  /// 제공한다. 앱 전용 폴더는 앱 삭제 시 함께 사라지므로, "비워도
  /// 돼요" 같은 안내는 하지 않는다. 옮기기는 해시 검증 복사가 끝난
  /// 파일만 이전 폴더에서 지운다.
  Future<void> _checkOldAppFolder({bool force = false}) async {
    if (_oldFolderNoticeShown && !force) return;
    try {
      final files = await _oldAppFolderFiles();
      if (files.isEmpty) {
        if (force) _toast(_s.oldFolderEmpty);
        return;
      }
      if (!mounted) return;
      final move = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_s.storageLocation),
          content: Text(_s.oldAppFolderNote(files.length)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_s.later),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_s.moveOldFolder),
            ),
          ],
        ),
      );
      if (move == true) {
        await _moveOldAppFolder(files);
      } else {
        // 나중에를 눌러도 설정에서 다시 옮길 수 있게, 안내는 한 번만.
        _oldFolderNoticeShown = true;
        _saveSettings();
      }
    } catch (e) {
      _log('이전 폴더 확인 실패: $e');
    }
  }

  /// 이전 폴더 → Pictures/PinPiece 이동. 파일마다 검증 복사 후에만
  /// 이전 파일을 지우고, 실패한 파일은 그대로 남긴다.
  Future<void> _moveOldAppFolder(List<(File, String)> files) async {
    // Android 9 이하 갤러리 폴더 쓰기 권한
    try {
      final ok = await _saf.invokeMethod<bool>('ensureWriteAccess') ?? true;
      if (!ok) {
        _toast(_s.writeAccessDenied);
        return;
      }
    } catch (_) {}
    try {
      await _saf.invokeMethod<bool>('clearFolderCache');
    } catch (_) {}
    final progress = ValueNotifier<int>(0);
    var cancelled = false;
    if (!mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(_s.moveOldFolder),
        content: ValueListenableBuilder<int>(
          valueListenable: progress,
          builder: (_, done, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: files.isEmpty ? 1 : done / files.length,
              ),
              const SizedBox(height: 10),
              Text('$done / ${files.length}'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => cancelled = true, child: Text(_s.cancel)),
        ],
      ),
    );
    var moved = 0;
    var failed = 0;
    for (final (file, relDir) in files) {
      if (cancelled) break;
      try {
        final name = file.path.split('/').last;
        final modified = await file.lastModified();
        final res = await _saf
            .invokeMapMethod<String, dynamic>('copyToMediaStore', {
              'src': file.path,
              'relativePath': 'Pictures/PinPiece/$relDir',
              'name': sanitizeFolderSegment(name),
              'isVideo': isVideoName(name),
              'takenMs': modified.millisecondsSinceEpoch,
            });
        if (res == null || res['sha256'] == null) {
          throw Exception('복사본 검증 결과를 받지 못했어요');
        }
        // 해시 검증이 끝난 복사본이 갤러리 폴더에 있을 때만 이전 파일 삭제.
        // sameFile이면 목적지가 원본 그 자체이므로 지우지 않는다.
        if (res['sameFile'] != true) await file.delete();
        moved++;
      } catch (e) {
        failed++;
        _log('이전 폴더 옮기기 실패 ${file.path}: $e');
      }
      progress.value++;
    }
    if (mounted) Navigator.of(context, rootNavigator: true).pop();
    // progress는 다이얼로그 종료 애니메이션 동안 리스너가 남아 있어
    // 여기서 dispose하지 않는다 (일회성 notifier).
    // 전부 옮겼으면 안내 종료, 남은 파일이 있으면 다음 실행에 다시 안내.
    _oldFolderNoticeShown = failed == 0 && !cancelled;
    _saveSettings();
    _log('이전 폴더 옮기기: $moved장 이동, $failed장 실패, 취소=$cancelled');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_s.storageLocation),
        content: Text(_s.oldFolderMoved(moved, failed)),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(_s.ok)),
        ],
      ),
    );
  }

  Future<void> _saveSettings() async {
    try {
      final f = await _settingsFile();
      await f.writeAsString(
        jsonEncode({
          'uiLang': _s.lang,
          'appMode': _appMode.name,
          'travelNameTemplate': _travelNameTemplate,
          'travelModeEnabled': _travelModeEnabled,
          'skin': kSkin.id,
          'skinV2': true,
          'skinV3': true,
          'skinV4': true,
          'skinV5': true,
          'style': kCleanStyle ? 'clean' : 'stamp',
          'folderLang': _folderLang.name,
          'depth': _depth.name,
          'includeDomestic': _includeDomestic,
          'farDomesticTrip': farDomesticTripEnabled,
          'homeCountry': homeCountry,
          'homeCountryConfirmedV2': _homeCountryConfirmed,
          'tripEdgeRadiusKm': tripEdgeRadiusKm,
          'tripEdgeWindowHours': tripEdgeWindowHours,
          'inferredMode': _inferredModeChosen ? _inferredMode.name : null,
          'showRoute': _showRoute,
          'mode': _mode.name,
          'destChoice': _destChoice.name,
          'periodMode': _periodMode.name,
          'periodFolderMode': _periodFolderMode.name,
          'customStart': _customPeriod?.start.toIso8601String(),
          'customEnd': _customPeriod?.end.toIso8601String(),
          'albumIds': _selectedAlbumIds,
          'nameParts': _nameParts.map((p) => p.name).toList(),
          'nestInCountry': _nestInCountry,
          'hiddenStamps': _hiddenStamps.toList(),
          'covers': _covers,
          'memos': _memos,
          'organizedCount': _organizedCount,
          'organizedKeys': _organizedKeys.toList(),
          'organizedIdentityKeys': _organizedIdentityKeys.toList(),
          'lifetimeOwned': _lifetimeOwned,
          'oldFolderNoticeShown': _oldFolderNoticeShown,
          'travelStart': _travelPeriod?.start.toIso8601String(),
          'travelEnd': _travelPeriod?.end.toIso8601String(),
          'travelFolderName': _travelFolderName,
        }),
      );
    } catch (e) {
      _log('설정 저장 실패: $e');
    }
  }

  Future<void> _loadDestFolder() async {
    try {
      final saved = await _saf.invokeMapMethod<String, dynamic>(
        'savedDestFolder',
      );
      if (saved != null && mounted) {
        setState(() {
          _destTreeUri = saved['treeUri'] as String?;
          _destTreeName = saved['name'] as String?;
        });
      }
    } catch (_) {}
  }

  void _setPhotos(List<PhotoItem> items, {required bool sample}) {
    // 새 선택을 불러오면 정리 완료 상태는 초기화한다 (버튼 재활성화).
    _completedOrganizeKeys.clear();
    computeRecommendations(items);
    var inferred = items
        .where((p) => p.place == null && p.recommended != null)
        .toList();
    // 직접 고른 앨범 기준 추정은 앨범 선택 자체가 의사 표시라 묻지 않고 적용.
    // (묻는 창을 건너뛰면 앨범 전체가 통째로 빠지는 문제가 있었다)
    final fromAlbum = inferred.where((p) => p.recommendedFromAlbum).toList();
    if (fromAlbum.isNotEmpty && !sample) {
      _applyInferred(fromAlbum);
      inferred = inferred.where((p) => !p.recommendedFromAlbum).toList();
    }
    if (sample || _inferredMode == InferredMode.auto) {
      _applyInferred(inferred, silent: sample);
      inferred = [];
    }
    _assignTrips(items);
    if (sample) {
      _photosFromAlbums = false;
      _albumTruncated = null;
    }
    setState(() {
      _photos = items;
      _isSample = sample;
      _selectedCountry = null;
      _selectedCityKey = null;
      _focusLat = null;
      _focusLng = null;
    });
    _log('사진 ${items.length}장 불러옴 (샘플=$sample)');
    if (!sample &&
        inferred.isNotEmpty &&
        _inferredMode == InferredMode.askEach) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _askInferred(inferred);
      });
    }
  }

  void _applyInferred(List<PhotoItem> inferred, {bool silent = false}) {
    for (final p in inferred) {
      p.place = p.recommended;
      p.inferredPlace = true;
      p.recommended = null;
    }
    if (inferred.isNotEmpty && !silent) {
      _toast(_s.inferredApplied(inferred.length));
    }
  }

  /// 추정 분류 확인: 처음 한 번은 적용 방식(매번 확인/자동 적용)을
  /// 골라 설정에 저장하고, 매번 확인 모드에서는 불러올 때마다 묻는다.
  Future<void> _askInferred(List<PhotoItem> inferred) async {
    final firstTime = !_inferredModeChosen;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_s.inferredAskTitle(inferred.length)),
        content: Text(_s.inferredAskBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'skip'),
            child: Text(_s.inferredSkip),
          ),
          if (firstTime) ...[
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'askEach'),
              child: Text('${_s.inferredApplyOnce} · ${_s.inferredAskEach}'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'auto'),
              child: Text(_s.inferredAuto),
            ),
          ] else
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'apply'),
              child: Text(_s.inferredApplyOnce),
            ),
        ],
      ),
    );
    if (choice == null) return;
    if (choice == 'auto' || choice == 'askEach') {
      _inferredMode = choice == 'auto'
          ? InferredMode.auto
          : InferredMode.askEach;
      _inferredModeChosen = true;
      _saveSettings();
    }
    if (choice != 'skip') {
      setState(() {
        _applyInferred(inferred);
        _assignTrips(_photos);
      });
    }
  }

  void _assignTrips(List<PhotoItem> items) => assignTrips(items);

  String _coverKeyOf(PhotoItem p) =>
      p.uri.isNotEmpty ? p.uri : (p.path.isNotEmpty ? p.path : p.name);
  bool _isCover(PhotoItem p) => _covers.values.contains(_coverKeyOf(p));

  Future<void> _chooseCover(PhotoItem photo) async {
    if (photo.place == null) {
      _toast(_s.coverNeedsPlace);
      return;
    }
    final country = photo.countryOf(_folderLangCode, _fs);
    final trip = photo.tripLabel ?? _fs.unknownDate;
    final city = photo.cityOf(_folderLangCode, _fs);
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _s.setCover,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: Text(country),
              onTap: () => Navigator.pop(ctx, country),
            ),
            ListTile(
              leading: const Icon(Icons.flight_takeoff),
              title: Text('$country $trip'),
              onTap: () => Navigator.pop(ctx, '$country/$trip'),
            ),
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(city),
              onTap: () => Navigator.pop(ctx, '$country/$trip/$city'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: Text(_s.photoMemo),
              onTap: () => Navigator.pop(ctx, 'memo'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chosen == 'memo') {
      await _editMemo('photo:${photo.name}', photo.name);
      return;
    }
    if (chosen != null) {
      setState(() => _covers[chosen] = _coverKeyOf(photo));
      _saveSettings();
      _toast('⭐ $chosen');
    }
  }

  /// 나라 스탬프 대표 사진 지정: 그 나라 사진 중 선택, _covers에 영속 저장.
  Future<void> _chooseStampCover(String country, List<PhotoItem> photos) async {
    final chosen = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_flagForDisplay(country)} $country · ${_s.stampCover}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, 'reset'),
                    child: Text(_s.resetDefault),
                  ),
                ],
              ),
              SizedBox(height: 4),
              Text(
                _s.stampCoverHint,
                style: TextStyle(color: kMuted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: photos.length,
                  itemBuilder: (ctx, i) {
                    final p = photos[i];
                    final selected = _covers[country] == _coverKeyOf(p);
                    return GestureDetector(
                      onTap: () => Navigator.pop(ctx, p),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? kTeal : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _thumbOf(p, iconSize: 40),
                            if (selected)
                              Positioned(
                                right: 6,
                                top: 6,
                                child: Icon(
                                  Icons.check_circle,
                                  color: kTeal,
                                  size: 22,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null) return; // 시트를 그냥 닫음
    setState(() {
      if (chosen == 'reset') {
        _covers.remove(country);
      } else if (chosen is PhotoItem) {
        _covers[country] = _coverKeyOf(chosen);
      }
    });
    _saveSettings();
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
          decoration: InputDecoration(
            hintText: _s.memoHint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(_s.save),
          ),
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
      _saveSettings();
    }
  }

  String _routeOf(Map<String, List<PhotoItem>> cities) {
    final names = <String>[];
    final all = cities.values.expand((l) => l).toList()
      ..sort(
        (a, b) => (a.takenAt ?? DateTime(9999)).compareTo(
          b.takenAt ?? DateTime(9999),
        ),
      );
    for (final photo in all) {
      final name = photo.cityOf(_folderLangCode, _fs);
      if (!names.contains(name)) names.add(name);
    }
    return names.join(' → ');
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// 사진 접근 + 위치 권한. 한 번 허용하면 다시 묻지 않음.
  /// [warnPartial]이면 Android 14+ 부분 접근(일부 사진만 허용) 상태를
  /// 세션당 한 번 안내하고 사진을 더 고를 기회를 준다.
  Future<bool> _ensureAccess({
    bool warnPartial = false,
    bool toastOnDeny = true,
  }) async {
    try {
      final hasPhoto = await _saf.invokeMethod<bool>('hasPhotoAccess') ?? true;
      if (!hasPhoto) {
        final granted =
            await _saf.invokeMethod<bool>('ensurePhotoAccess') ?? false;
        if (!granted) {
          // 사진 선택기 경로는 거부해도 선택기로 이어지므로 토스트를 끈다.
          if (toastOnDeny) _toast(_s.photoAccessDenied);
          return false;
        }
      }
      if (warnPartial && !_partialNoticeShown && mounted) {
        final level = await _saf.invokeMethod<String>('photoAccessLevel');
        if (level == 'partial' && mounted) {
          _partialNoticeShown = true;
          final more = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(_s.partialPhotoAccessTitle),
              content: Text(_s.partialPhotoAccessBody),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(_s.ok),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(_s.selectMorePhotos),
                ),
              ],
            ),
          );
          if (more == true) {
            await _saf.invokeMethod<bool>('ensurePhotoAccess', {'force': true});
          }
        }
      }
      final hasLoc = await _saf.invokeMethod<bool>('hasMediaLocation') ?? true;
      if (!hasLoc && mounted) {
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(_s.mediaLocationTitle),
            content: Text(_s.mediaLocationBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(_s.later),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(_s.allow),
              ),
            ],
          ),
        );
        if (go == true) {
          final granted =
              await _saf.invokeMethod<bool>('ensureMediaLocation') ?? false;
          if (!granted) _toast(_s.mediaLocationDenied);
        } else {
          _toast(_s.mediaLocationDenied);
        }
      }
      return true;
    } catch (e) {
      _log('권한 확인 실패: $e');
      return true;
    }
  }

  Future<void> _pickAlbums() async {
    if (!await _ensureAccess(warnPartial: true)) return;
    setState(() => _busy = true);
    try {
      final raw = await _saf.invokeListMethod<dynamic>('listAlbums');
      await _pullNativeLogs();
      if (!mounted) return;
      final albums = (raw ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (albums.isEmpty) {
        _toast(_s.noAlbums);
        return;
      }
      final picked = await Navigator.push<List<String>>(
        context,
        MaterialPageRoute(
          builder: (_) => AlbumPickerPage(
            albums: albums,
            initialSelected: _selectedAlbumIds.toSet(),
            strings: _s,
            destTreeUri: _destTreeUri,
          ),
        ),
      );
      if (picked == null || picked.isEmpty) return;
      _selectedAlbumIds = picked;
      final pickedAlbums = albums
          .where((a) => picked.contains(a['id']?.toString()))
          .toList();
      _selectedAlbumNames = pickedAlbums
          .map((a) => a['name']?.toString() ?? '')
          .toList();
      _selectedAlbumPaths = pickedAlbums
          .map((a) => a['relativePath']?.toString() ?? '')
          .toList();
      // 앨범을 직접 골랐으면 이전 기간 필터(지난 7일 등 저장된 값)가
      // 앨범 사진을 통째로 제외하지 않게 전체 기간으로 되돌린다.
      _periodMode = PeriodMode.all;
      _saveSettings();
      await _loadAlbumPhotos(picked);
    } catch (e) {
      _log('앨범 불러오기 실패: $e');
      _toast(_s.loadFailed);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  /// 앨범 사진 불러오기 (K-1). [period]가 있으면 기간을 네이티브 쿼리
  /// 조건으로 넘겨 그 기간 안에서만 읽는다 — 사진이 많아도 오래된 여행이
  /// 최근 상한에 밀려 빠지지 않는다. 잘리면 토스트+기간 칩 아래 안내.
  Future<void> _loadAlbumPhotos(
    List<String> albumIds, {
    DateTimeRange? period,
  }) async {
    final (fromMs, toMs) = albumQueryRangeMs(period);
    final res = await _saf.invokeMapMethod<String, dynamic>(
      'listAlbumPhotos',
      {
        'albumIds': albumIds,
        'fromMs': fromMs,
        'toMsExclusive': toMs,
        'limit': kAlbumLoadLimit,
      },
    );
    await _pullNativeLogs();
    final list = ((res?['photos'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final total = (res?['total'] as num?)?.toInt() ?? list.length;
    if (list.isEmpty) {
      _toast(period != null ? _s.noPhotosInPeriod : _s.noPhotosInAlbums);
      return;
    }
    final items = <PhotoItem>[];
    _showClassifyDialog(list.length);
    var classifyCancelled = false;
    try {
      for (final m in list) {
        if (_classifyCancelRequested) {
          classifyCancelled = true;
          break;
        }
        final uri = m['uri'] as String;
        final name = m['name'] as String;
        final isVideo = m['isVideo'] == true || isVideoName(name);
        var durationMs = (m['duration'] as num?)?.toInt();
        double? nativeLat;
        double? nativeLng;
        String? nativeDate;
        String? nativeOffset;
        try {
          final exif = await _saf.invokeMapMethod<String, dynamic>('readExif', {
            'uri': uri,
            'isVideo': isVideo,
          });
          nativeLat = (exif?['lat'] as num?)?.toDouble();
          nativeLng = (exif?['lng'] as num?)?.toDouble();
          nativeDate = exif?['date'] as String?;
          nativeOffset = exif?['offset'] as String?;
          durationMs ??= (exif?['duration'] as num?)?.toInt();
        } catch (_) {}
        List<int> head = const [];
        if (!isVideo && (nativeLat == null || nativeDate == null)) {
          try {
            head =
                await _saf.invokeMethod<Uint8List>('readHead', {
                  'uri': uri,
                  'maxBytes': 512 * 1024,
                }) ??
                const [];
          } catch (_) {}
        }
        String? thumb;
        try {
          thumb = await _saf.invokeMethod<String>('thumbnail', {
            'uri': uri,
            'size': 480,
          });
        } catch (_) {}
        final taken = (m['taken'] as num?)?.toInt() ?? 0;
        final modified = (m['modified'] as num?)?.toInt() ?? 0;
        final item = await _photoFromBytes(
          head,
          name,
          uri: uri,
          thumbPath: thumb,
          nativeLat: nativeLat,
          nativeLng: nativeLng,
          nativeDate: nativeDate,
          nativeOffset: nativeOffset,
          albumId: m['albumId']?.toString(),
          isVideo: isVideo,
          durationMs: durationMs,
          fallbackDate: taken > 0
              ? DateTime.fromMillisecondsSinceEpoch(taken)
              : (modified > 0
                    ? DateTime.fromMillisecondsSinceEpoch(modified)
                    : null),
        );
        item.sizeBytes = (m['size'] as num?)?.toInt() ?? 0;
        items.add(item);
        _classifyProgress.value = (items.length, list.length);
      }
    } finally {
      _closeClassifyDialog();
    }
    if (classifyCancelled) {
      _toast(_s.classifyCancelled);
      return;
    }
    _photosFromAlbums = true;
    final notice = albumLoadNotice(
      total: total,
      loaded: list.length,
      periodSet: period != null,
    );
    _albumTruncated = notice == AlbumLoadNotice.none
        ? null
        : (total, list.length, period != null);
    _setPhotos(items, sample: false);
    if (notice == AlbumLoadNotice.truncatedAll) {
      _toast(_s.albumTruncatedAll(total, list.length));
    } else if (notice == AlbumLoadNotice.truncatedPeriod) {
      _toast(_s.albumTruncatedPeriod(total, list.length));
    } else {
      _toast(
        _s.loadedCount(items.length, items.where((e) => e.isVideo).length),
      );
    }
  }

  /// 기간이 바뀌면 앨범 소스인 경우 그 기간 조건으로 다시 불러온다 (K-1).
  /// 직접 고른 사진·샘플은 이미 불러온 목록에 기간 필터만 적용한다.
  Future<void> _reloadAlbumsForPeriod() async {
    if (!_photosFromAlbums || _selectedAlbumIds.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await _loadAlbumPhotos(_selectedAlbumIds, period: _period);
    } catch (e) {
      _log('기간 앨범 불러오기 실패: $e');
      _toast(_s.loadFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhotos() async {
    await _ensureAccess(toastOnDeny: false);
    setState(() => _busy = true);
    try {
      // 사진과 영상을 함께 고를 수 있게
      final files = await _picker.pickMultipleMedia();
      if (files.isEmpty) return;
      _periodMode = PeriodMode.all; // 직접 고른 파일이 기간 필터에 빠지지 않게
      _saveSettings();
      final items = <PhotoItem>[];
      _showClassifyDialog(files.length);
      var classifyCancelled = false;
      try {
        for (final f in files) {
          if (_classifyCancelRequested) {
            classifyCancelled = true;
            break;
          }
          if (isVideoName(f.name)) {
            double? nativeLat;
            double? nativeLng;
            String? nativeDate;
            String? nativeOffset;
            int? durationMs;
            try {
              final meta = await _saf.invokeMapMethod<String, dynamic>(
                'readExif',
                {'path': f.path, 'isVideo': true},
              );
              nativeLat = (meta?['lat'] as num?)?.toDouble();
              nativeLng = (meta?['lng'] as num?)?.toDouble();
              nativeDate = meta?['date'] as String?;
              nativeOffset = meta?['offset'] as String?;
              durationMs = (meta?['duration'] as num?)?.toInt();
            } catch (_) {}
            String? thumb;
            try {
              thumb = await _saf.invokeMethod<String>('thumbnail', {
                'path': f.path,
                'size': 480,
              });
            } catch (_) {}
            DateTime? modified;
            try {
              modified = await File(f.path).lastModified();
            } catch (_) {}
            items.add(
              await _photoFromBytes(
                const [],
                f.name,
                path: f.path,
                thumbPath: thumb,
                nativeLat: nativeLat,
                nativeLng: nativeLng,
                nativeDate: nativeDate,
                nativeOffset: nativeOffset,
                manualPick: true,
                isVideo: true,
                durationMs: durationMs,
                fallbackDate: modified,
              ),
            );
          } else {
            // 선택기 사본에서도 네이티브 EXIF로 GPS를 읽는다 (HEIC 포함, K-5).
            // 사본 자체에서 위치가 지워졌으면 여기서도 안 읽힌다 — 그 경우
            // 아래에서 사진 접근 허용 안내를 띄운다.
            double? nativeLat;
            double? nativeLng;
            String? nativeDate;
            String? nativeOffset;
            try {
              final meta = await _saf.invokeMapMethod<String, dynamic>(
                'readExif',
                {'path': f.path, 'isVideo': false},
              );
              nativeLat = (meta?['lat'] as num?)?.toDouble();
              nativeLng = (meta?['lng'] as num?)?.toDouble();
              nativeDate = meta?['date'] as String?;
              nativeOffset = meta?['offset'] as String?;
            } catch (_) {}
            items.add(
              await _readPhotoFile(
                f.path,
                f.name,
                manualPick: true,
                nativeLat: nativeLat,
                nativeLng: nativeLng,
                nativeDate: nativeDate,
                nativeOffset: nativeOffset,
              ),
            );
          }
          _classifyProgress.value = (items.length, files.length);
        }
      } finally {
        _closeClassifyDialog();
      }
      if (classifyCancelled) {
        _toast(_s.classifyCancelled);
        return;
      }
      _photosFromAlbums = false;
      _albumTruncated = null;
      _setPhotos(items, sample: false);
      _toast(
        _s.loadedCount(items.length, items.where((e) => e.isVideo).length),
      );
      // K-5: 선택기 사본에서 GPS가 전부 안 읽히고 사진 접근도 전체
      // 허용이 아니면, 위치가 지워진 사본일 수 있다고 안내한다.
      final withGps = items.where((p) => p.lat != null).length;
      _log('사진 선택기: ${items.length}장 중 GPS 읽힘 $withGps장');
      if (items.isNotEmpty && withGps == 0 && mounted) {
        String? level;
        try {
          level = await _saf.invokeMethod<String>('photoAccessLevel');
        } catch (_) {}
        if (level != 'full' && mounted) {
          final go = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(_s.pickerNoGpsTitle),
              content: Text(_s.pickerNoGpsBody),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(_s.ok),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(_s.allowPhotoAccess),
                ),
              ],
            ),
          );
          if (go == true) {
            final granted =
                await _saf.invokeMethod<bool>('ensurePhotoAccess', {
                  'force': true,
                }) ??
                false;
            if (granted) _toast(_s.pickerGrantedPickAlbum);
          }
        }
      }
    } catch (e) {
      _log('사진 선택 실패: $e');
      _toast(_s.loadFailed);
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

  Future<void> _pickCustomPeriod() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 2),
      initialDateRange: _customPeriod,
      helpText: _s.pickPeriod,
    );
    if (picked != null) {
      setState(() {
        _customPeriod = picked;
        _periodMode = PeriodMode.custom;
      });
      _saveSettings();
      await _askPeriodFolderMode();
      await _reloadAlbumsForPeriod();
    }
  }

  /// 여행 기간을 설정하면 폴더 만드는 방식을 확인한다:
  /// 촬영날짜로(GPS 확인 없음) vs GPS 일치·추정으로(기존 방식).
  /// 기간을 다시 설정할 때마다 다시 묻고, 선택은 저장돼 미리보기·정리에 일관 적용.
  Future<void> _askPeriodFolderMode() async {
    final period = _period;
    if (period == null || !mounted) return;
    final picked = await showModalBottomSheet<PeriodFolderMode>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => PeriodFolderModeSheet(
        strings: _s,
        current: _periodFolderMode,
        folderName: dateRangeFolderName(period.start, period.end),
        onPick: (mode) => Navigator.pop(ctx, mode),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _periodFolderMode = picked);
      _saveSettings();
    }
  }

  // ---------- 폴더 이름 조합 ----------
  String _partValue(NamePart part, PhotoItem p) =>
      _partValueFor(part, p, _folderLangCode, _fs);

  bool _inTravelPeriod(PhotoItem p) {
    if (_travelPeriod == null) return false;
    if (_travelNameTemplate == 'custom' && _travelFolderName.trim().isEmpty) {
      return false;
    }
    return isInPeriod(p.takenAt, _travelPeriod!.start, _travelPeriod!.end);
  }

  /// 여행모드 폴더 이름: 직접 입력 또는 선택한 틀대로 자동 조합
  String _travelFolderFor(PhotoItem p) {
    if (_travelNameTemplate == 'custom') {
      return sanitizeFolderSegment(_travelFolderName);
    }
    final parts = switch (_travelNameTemplate) {
      'dateFlagCountry' => [NamePart.date, NamePart.flag, NamePart.country],
      'dateCountry' => [NamePart.date, NamePart.country],
      'flagCountryCity' => [NamePart.flag, NamePart.country, NamePart.city],
      _ => [NamePart.date, NamePart.country],
    };
    final name = parts
        .map((part) => _partValue(part, p))
        .where((v) => v.isNotEmpty)
        .join('_');
    return name.isEmpty
        ? sanitizeFolderSegment(_travelFolderName)
        : sanitizeFolderSegment(name);
  }

  List<String> _destSegments(PhotoItem p) => destSegmentsFor(
    p,
    dateOnly: _dateOnlyActive,
    periodStart: _period?.start,
    periodEnd: _period?.end,
    inTravelPeriod: _inTravelPeriod(p),
    travelFolderName: _travelFolderFor(p),
    nameParts: _nameParts,
    depth: _depth,
    nestInCountry: _nestInCountry,
    folderLang: _folderLangCode,
    fs: _fs,
  );

  String get _examplePath {
    if (_dateOnlyActive) {
      final period = _period!;
      return '${_fs.rootFolder}/${dateRangeFolderName(period.start, period.end)}/';
    }
    final sample = _visiblePhotos.where((p) => p.place != null).firstOrNull;
    if (sample != null) return '${_destSegments(sample).join('/')}/';
    final greece = countryNameIn('그리스', _folderLangCode);
    final athens = cityNameIn('아테네', _folderLangCode);
    final demo = PhotoItem(
      path: '',
      name: 'demo.jpg',
      place: const CityInfo('아테네', '그리스', 37.97, 23.72),
    )..segmentDate = '26.01';
    final segs = _destSegments(demo).join('/');
    return '$segs/  ($greece · $athens)';
  }

  /// 나라 → 여행(날짜) → 도시(''이면 나라까지만)
  Map<String, Map<String, Map<String, List<PhotoItem>>>> get _grouped =>
      _groupedFor(_visiblePhotos);

  /// 뷰모드용 그룹: 누적 정리 결과 기준.
  Map<String, Map<String, Map<String, List<PhotoItem>>>> get _viewGrouped =>
      _groupedFor(_viewPhotos);

  Map<String, Map<String, Map<String, List<PhotoItem>>>> _groupedFor(
    List<PhotoItem> photos,
  ) {
    final result = <String, Map<String, Map<String, List<PhotoItem>>>>{};
    for (final p in photos) {
      final cityKey = _depth == DepthMode.countryCity
          ? p.cityOf(_folderLangCode, _fs)
          : '';
      result
          .putIfAbsent(p.countryOf(_folderLangCode, _fs), () => {})
          .putIfAbsent(p.tripLabel ?? _fs.unknownDate, () => {})
          .putIfAbsent(cityKey, () => [])
          .add(p);
    }
    final sorted = result.entries.toList()
      ..sort((a, b) {
        if (a.key == _fs.noLocation) return 1;
        if (b.key == _fs.noLocation) return -1;
        return a.key.compareTo(b.key);
      });
    return {for (final e in sorted) e.key: e.value};
  }

  List<PhotoItem> get _targets => _visiblePhotos
      .where((p) => isOrganizeTarget(p, dateOnly: _dateOnlyActive))
      .toList();

  String _organizeKeyOf(PhotoItem p) => organizeTargetKey(
    p,
    destPath: _destSegments(p).join('/'),
    mode: _mode.name,
    destChoice: _destChoice.name,
    destTreeUri: _destTreeUri,
  );

  /// 현재 선택·미리보기 그대로 이미 정리 완료됐는지.
  /// 완료면 정리 버튼을 '정리 완료'로 비활성화한다.
  bool get _organizeDoneForCurrentTargets => allTargetsOrganized(
    _targets.map(_organizeKeyOf).toList(),
    _completedOrganizeKeys,
  );

  String? get _organizeBlockReason {
    if (_photos.isEmpty) return _s.reasonNoPhotos;
    if (_isSample) return _s.reasonSample;
    if (_visiblePhotos.isEmpty) {
      return _domesticExcluded > 0 && _periodPhotos.isNotEmpty
          ? _s.reasonDomestic
          : _s.reasonPeriod;
    }
    if (_targets.isEmpty) return _s.reasonNoPlace;
    return null;
  }

  Future<void> _pickDestFolder() async {
    try {
      final picked = await _saf.invokeMapMethod<String, dynamic>(
        'pickDestFolder',
      );
      if (picked == null) return;
      setState(() {
        _destTreeUri = picked['treeUri'] as String?;
        _destTreeName = picked['name'] as String?;
        _destChoice = DestChoice.pickedFolder;
      });
      _saveSettings();
    } catch (e) {
      _log('정리 위치 지정 실패: $e');
      _toast(_s.loadFailed);
    }
  }

  void _showPaywall({String? note, VoidCallback? onPartialOrganize}) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.workspace_premium_outlined,
                size: 44,
                color: kAmber,
              ),
              const SizedBox(height: 12),
              Text(
                _s.lifetimeTitle,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 8),
              Text(_s.lifetimeBody, textAlign: TextAlign.center),
              if (note != null) ...[
                const SizedBox(height: 8),
                Text(
                  note,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kCoral, fontSize: 13),
                ),
              ],
              SizedBox(height: 8),
              Text(
                _lifetimeOwned
                    ? _s.lifetimeOwned
                    : _s.freeRemainingWithLifetime(
                        freeRemainingCount(_organizedCount),
                        _lifetimePrice,
                      ),
                style: TextStyle(color: kMuted),
              ),
              if (_entitlementPhase == EntitlementPhase.pending) ...[
                const SizedBox(height: 8),
                Text(
                  _s.purchasePending,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kMuted, fontSize: 13),
                ),
              ],
              const SizedBox(height: 18),
              if (!_lifetimeOwned)
                FilledButton(
                  onPressed: _entitlementPhase == EntitlementPhase.pending
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _billing.buy();
                        },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: Text(
                    _lifetimePrice != null
                        ? _s.buyLifetimePrice(_lifetimePrice!)
                        : _s.buyLifetime,
                  ),
                ),
              if (onPartialOrganize != null) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onPartialOrganize();
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: Text(_s.organizeWithinFreeQuota),
                ),
              ],
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _billing.restore();
                },
                child: Text(_s.restorePurchase),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 정리에서 빠지는 항목과 이유 (위치 없음/국내 제외/기간 밖/샘플).
  /// 먼 도시 국내 사진(domesticFarCity)은 확인 필요 묶음으로 따로
  /// 보여 주고 포함 버튼을 단다 (#35).
  List<(PhotoItem, ExcludedReason)> _excludedItems() {
    final out = <(PhotoItem, ExcludedReason)>[];
    final periodSet = _period != null;
    for (final p in _photos) {
      final reason = excludedReasonFor(
        p,
        inPeriod: !periodSet || _periodPhotos.contains(p),
        includeDomestic: _includeDomestic,
        dateOnly: _dateOnlyActive,
      );
      if (reason != null) out.add((p, reason));
    }
    return out;
  }

  /// 빠지는/실패 항목 행: 파일명 대신 사진 이미지로 보여준다.
  Widget _photoReasonRow(
    PhotoItem photo,
    String reason, {
    VoidCallback? onInclude,
  }) {
    final date = photo.takenAt;
    final dateLabel = date == null
        ? ''
        : '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 56,
              height: 56,
              child: _thumbOf(photo, targetPx: 240, iconSize: 24),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reason,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (dateLabel.isNotEmpty)
                  Text(
                    dateLabel,
                    style: TextStyle(fontSize: 12, color: kMuted),
                  ),
              ],
            ),
          ),
          if (onInclude != null)
            TextButton(
              onPressed: onInclude,
              child: Text(_s.includeAsTripPhoto),
            ),
        ],
      ),
    );
  }

  Future<void> _showExcludedDetail() async {
    if (_excludedItems().isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) {
          final items = _excludedItems();
          final farCity = [
            for (final e in items)
              if (e.$2.code == ExcludedReasonCode.domesticFarCity) e,
          ];
          final rest = [
            for (final e in items)
              if (e.$2.code != ExcludedReasonCode.domesticFarCity) e,
          ];
          void include(PhotoItem photo) {
            // 포함 버튼: 직접 고른 사진과 같은 취급으로 정리 대상에 넣는다.
            setState(() => photo.manualPick = true);
            setDialog(() {});
          }

          return AlertDialog(
            title: Text(_s.excludedTitle(items.length)),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (farCity.isNotEmpty) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _s.farCityExcludedGroup(farCity.length),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              for (final e in farCity) {
                                e.$1.manualPick = true;
                              }
                            });
                            setDialog(() {});
                          },
                          child: Text(_s.includeAllAsTripPhotos),
                        ),
                      ],
                    ),
                    for (final e in farCity)
                      _photoReasonRow(
                        e.$1,
                        excludedReasonLabel(e.$2, _s),
                        onInclude: () => include(e.$1),
                      ),
                    const Divider(),
                  ],
                  for (final e in rest)
                    _photoReasonRow(e.$1, excludedReasonLabel(e.$2, _s)),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(_s.ok),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _organize() async {
    // 이미 정리 완료된 선택은 다시 실행하지 않는다 (버튼도 비활성).
    if (_organizeDoneForCurrentTargets) return;
    final reason = _organizeBlockReason;
    if (reason != null) {
      _toast(reason);
      return;
    }
    final targets = _targets;
    // 무료 한도 게이트: 남은 장수 + 500장까지는 여행 중간에서 자르지
    // 않고 끝까지 허용하되, 그 상한을 넘는 대량 실행은 실행 전에 막고
    // 결제 안내를 띄운다 (남은 1장으로 2만 장 무료 정리 방지).
    // 이미 정리한 사진만 다시 실행하는 경우는 차감이 없어 항상 허용.
    // 키는 이름+촬영시각+크기 기본 키와 옛 URI 키를 함께 대조한다.
    final seenGroups = <String>{};
    var newUniqueCount = 0;
    // 여행(목적지 폴더) 단위 묶음: 부분 정리(N-3)에서 여행을
    // 중간에서 자르지 않고 앞에서부터 채우기 위해 함께 센다.
    final tripPhotos = <String, List<PhotoItem>>{};
    final tripNew = <String, int>{};
    final tripEarliest = <String, DateTime>{};
    for (final p in targets) {
      final folder = _destSegments(p).join('/');
      tripPhotos.putIfAbsent(folder, () => []).add(p);
      final taken = p.takenAt;
      if (taken != null &&
          (tripEarliest[folder] == null ||
              taken.isBefore(tripEarliest[folder]!))) {
        tripEarliest[folder] = taken;
      }
      final group = organizedKeysFor(
        uri: p.uri,
        name: p.name,
        takenAt: p.takenAt,
        size: p.sizeBytes,
      ).map(shortOrganizedKey).toList();
      final signature = group.first;
      if (!seenGroups.add(signature)) continue;
      if (!group.any(_organizedKeys.contains)) {
        newUniqueCount++;
        tripNew[folder] = (tripNew[folder] ?? 0) + 1;
      }
    }
    final gate = decideOrganizeGate(
      lifetimeOwned: _lifetimeOwned,
      organizedCount: _organizedCount,
      newUniqueCount: newUniqueCount,
    );
    if (gate == OrganizeGate.blockedPaywall) {
      final remaining = freeRemainingCount(_organizedCount);
      // 여행 단위 부분 정리: 오래된 여행부터 채우되, 남은 장수+500을
      // 넘는 큰 여행은 건너뛰고 뒤의 작은 여행을 계속 포함한다 (R-4).
      final folders = tripPhotos.keys.toList()
        ..sort((a, b) {
          final ea = tripEarliest[a];
          final eb = tripEarliest[b];
          if (ea != null && eb != null) {
            final c = ea.compareTo(eb);
            if (c != 0) return c;
          } else if (ea != null) {
            return -1;
          } else if (eb != null) {
            return 1;
          }
          return a.compareTo(b);
        });
      final plan = planTripQuota(
        tripNewCounts: [for (final f in folders) tripNew[f] ?? 0],
        remaining: remaining,
      );
      // 한도를 넘는 큰 여행은 건너뛰고 뒤의 작은 여행을 포함한다 (R-4).
      final included = <PhotoItem>[
        for (final i in plan.includedIndexes) ...tripPhotos[folders[i]]!,
      ];
      // 미뤄진 장수는 새로 차감될 장수 합으로 센다 (R-3).
      // 이미 정리돼 차감이 없는 사진은 세지 않는다.
      final deferredPhotos = plan.deferredNew;
      _showPaywall(
        note: remaining > 0 ? _s.freeCapNote(remaining, newUniqueCount) : null,
        onPartialOrganize: plan.includedTrips > 0
            ? () => _confirmOrganize(
                included,
                deferredTrips: plan.deferredTrips,
                deferredPhotos: deferredPhotos,
              )
            : null,
      );
      return;
    }
    await _confirmOrganize(targets);
  }

  /// 정리 전 미리보기 + 확정. 부분 정리(N-3)에서는 포함된 여행만
  /// [targets]로 받고, 미뤄진 여행 수를 미리보기·결과에 안내한다.
  Future<void> _confirmOrganize(
    List<PhotoItem> targets, {
    int deferredTrips = 0,
    int deferredPhotos = 0,
  }) async {
    // 정리 전 미리보기 + 확정
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _s.previewTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _countLabel(targets),
                  style: TextStyle(color: kMuted, fontSize: 13),
                ),
                if (deferredTrips > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      _s.partialTripsPreviewNote(deferredTrips, deferredPhotos),
                      style: TextStyle(color: kCoral, fontSize: 12.5),
                    ),
                  ),
                if (targets.any((p) => p.tripEdge != null))
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      _s.tripEdgeIncludedNote(
                        targets
                            .where((p) => p.tripEdge == TripEdgeKind.departure)
                            .length,
                        targets
                            .where((p) => p.tripEdge == TripEdgeKind.arrival)
                            .length,
                      ),
                      style: TextStyle(color: kTealDark, fontSize: 12.5),
                    ),
                  ),
                if (_excludedItems().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: InkWell(
                      onTap: () {
                        Navigator.pop(ctx, false);
                        _showExcludedDetail();
                      },
                      child: Text(
                        _s.excludedReasonsLink(_excludedItems().length),
                        style: TextStyle(
                          color: kCoral,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                Builder(
                  builder: (_) {
                    final names = <String, int>{};
                    for (final t in targets) {
                      names[t.name] = (names[t.name] ?? 0) + 1;
                    }
                    final dup = names.values.where((c) => c > 1).length;
                    if (dup == 0) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        _s.duplicateNamesNote(dup),
                        style: TextStyle(color: kMuted, fontSize: 12),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                _folderTreePreview(targets),
                const SizedBox(height: 14),
                SegmentedButton<OrganizeMode>(
                  segments: [
                    ButtonSegment(
                      value: OrganizeMode.copy,
                      label: Text(_s.copy),
                    ),
                    ButtonSegment(
                      value: OrganizeMode.move,
                      label: Text(_s.move),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (v) {
                    setState(() => _mode = v.first);
                    setSheet(() {});
                    _saveSettings();
                  },
                ),
                if (_mode == OrganizeMode.move &&
                    [
                      for (var i = 0; i < _selectedAlbumNames.length; i++)
                        isOrganizedAlbum(
                          name: _selectedAlbumNames[i],
                          relativePath: i < _selectedAlbumPaths.length
                              ? _selectedAlbumPaths[i]
                              : '',
                          destTreeUri: _destTreeUri,
                        ),
                    ].any((v) => v)) ...[
                  const SizedBox(height: 8),
                  Text(
                    _s.pinPieceAlbumMoveNote,
                    style: TextStyle(color: kCoral, fontSize: 12.5),
                  ),
                ],
                if (_mode == OrganizeMode.move && _sdkInt >= 30) ...[
                  const SizedBox(height: 8),
                  Text(
                    _s.moveToTrashNote,
                    style: TextStyle(color: kMuted, fontSize: 12.5),
                  ),
                ],
                const SizedBox(height: 10),
                SegmentedButton<DestChoice>(
                  segments: [
                    ButtonSegment(
                      value: DestChoice.appFolder,
                      label: Text(_s.appFolder),
                    ),
                    ButtonSegment(
                      value: DestChoice.pickedFolder,
                      label: Text(_destTreeName ?? _s.pickedFolder),
                    ),
                  ],
                  selected: {_destChoice},
                  onSelectionChanged: (v) async {
                    if (v.first == DestChoice.pickedFolder &&
                        _destTreeUri == null) {
                      Navigator.pop(ctx, false);
                      await _pickDestFolder();
                      return;
                    }
                    setState(() => _destChoice = v.first);
                    setSheet(() {});
                    _saveSettings();
                  },
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: Text(_s.cancel),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: () => Navigator.pop(ctx, true),
                        icon: const Icon(Icons.check),
                        label: Text(
                          '${_s.organizeConfirm} (${targets.length})',
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed != true) return;
    await _runOrganize(
      targets,
      deferredTrips: deferredTrips,
      deferredPhotos: deferredPhotos,
    );
  }

  /// 원본 일괄 삭제 호출.
  /// (삭제된 uri 집합, 휴지통으로 간 uri 집합, 동의 거부 여부, 기기 SDK)
  /// 동의 요청은 500장씩 나눠 보낸다 (K-4: 수천 개 URI 한 번에 넘기면
  /// 바인더 전송 한도에 걸릴 수 있음). 사용자가 한 묶음을 거부하면
  /// 나머지 묶음은 묻지 않고 멈춘다.
  Future<(Set<String>, Set<String>, bool, int)> _deleteOriginalsBatch(
    List<PhotoItem> uriItems,
  ) async {
    final (deletedAll, trashedAll, refused, sdk) =
        await _deleteUrisBatch(uriItems.map((p) => p.uri).toList());
    return (deletedAll, trashedAll, refused, sdk);
  }

  Future<(Set<String>, Set<String>, bool, int)> _deleteUrisBatch(
    List<String> uris,
  ) async {
    final deletedAll = <String>{};
    final trashedAll = <String>{};
    var refused = false;
    var sdk = _sdkInt;
    for (final chunk in chunkList(uris, kDeleteChunkSize)) {
      try {
        final res = await _saf.invokeMapMethod<String, dynamic>(
          'deleteOriginals',
          {'uris': chunk},
        );
        deletedAll.addAll(
          (res?['deleted'] as List?)?.map((e) => e.toString()) ??
              const <String>[],
        );
        trashedAll.addAll(
          (res?['trashed'] as List?)?.map((e) => e.toString()) ??
              const <String>[],
        );
        sdk = (res?['sdk'] as num?)?.toInt() ?? sdk;
        final nativeLog = res?['log']?.toString() ?? '';
        if (nativeLog.isNotEmpty) _log('원본 삭제: $nativeLog');
        if (res?['consentRefused'] == true) {
          refused = true;
          break;
        }
      } catch (e) {
        _log('원본 삭제 호출 실패: $e');
        break;
      }
    }
    return (deletedAll, trashedAll, refused, sdk);
  }

  /// 정리 실행 래퍼: 정리 중에만 화면을 켜 둔다 (K-2).
  /// 삭제 동의 창까지 포함해 끝나면 반드시 끈다.
  Future<void> _runOrganize(
    List<PhotoItem> targets, {
    int deferredTrips = 0,
    int deferredPhotos = 0,
  }) async {
    await _setKeepScreenOn(true);
    try {
      await _runOrganizeInner(
        targets,
        deferredTrips: deferredTrips,
        deferredPhotos: deferredPhotos,
      );
    } finally {
      await _setKeepScreenOn(false);
    }
  }

  Future<void> _runOrganizeInner(
    List<PhotoItem> targets, {
    int deferredTrips = 0,
    int deferredPhotos = 0,
  }) async {
    // 배치 시작 시 목적지 폴더 목록 캐시를 비운다 (배치 안에서만 재사용).
    try {
      await _saf.invokeMethod<bool>('clearFolderCache');
    } catch (_) {}
    setState(() {
      _busy = true;
      _organizing = true;
      _organizeCancelRequested = false;
      _organizeDone = 0;
      _organizeTotal = targets.length;
    });
    var done = 0;
    var skippedAlready = 0;
    var failed = 0;
    var deleteFailed = 0;
    var consentRefused = false;
    var deleteSdk = _sdkInt;
    String? firstError;
    final failures = <(PhotoItem, String)>[];
    final deleteFailures = <PhotoItem>[];
    final toPicked =
        _destChoice == DestChoice.pickedFolder && _destTreeUri != null;

    // 기본 저장 위치는 갤러리 폴더(Pictures/PinPiece/여행사진/...)다.
    // 앱 전용 폴더(Android/data)는 앱 삭제 시 함께 사라져 쓰지 않는다.
    // 지정 폴더(SAF)를 고른 사용자는 그 위치를 그대로 유지한다.
    // 저장 위치를 조용히 바꾸는 대체 경로는 없다 — 실패는 실패로 남고
    // 원본은 지우지 않는다.
    // 반환: (이미 정리됨 여부, 목적지가 원본 그 자체인지, 목적지 URI,
    // 해시·크기·수정일·폴더 조각 — 되돌리기 기록용)
    Future<
      ({
        bool alreadyExists,
        bool sameFile,
        String destUri,
        String sha256,
        int size,
        int modifiedMs,
        List<String> segments,
      })
    >
    copyOne(PhotoItem p) async {
      final segments = _destSegments(p);
      final src = p.uri.isNotEmpty ? p.uri : p.path;
      final Map<String, dynamic>? res;
      if (toPicked) {
        final destDir = await _saf.invokeMethod<String>('ensureDir', {
          'treeUri': _destTreeUri,
          'segments': segments,
        });
        // 네이티브에서 해시 검증까지 끝낸 뒤에만 성공으로 본다.
        res = await _saf.invokeMapMethod<String, dynamic>('copyTo', {
          'src': src,
          'destDirUri': destDir,
          'name': sanitizeFolderSegment(p.name),
        });
      } else {
        res = await _saf.invokeMapMethod<String, dynamic>('copyToMediaStore', {
          'src': src,
          'relativePath': 'Pictures/PinPiece/${segments.join('/')}',
          'name': sanitizeFolderSegment(p.name),
          'isVideo': p.isVideo,
          'takenMs': p.takenAt?.millisecondsSinceEpoch ?? 0,
        });
      }
      if (res == null || res['sha256'] == null) {
        throw Exception('복사본 검증 결과를 받지 못했어요');
      }
      final size = (res['size'] as num?)?.toInt() ?? 0;
      if (size > 0) p.sizeBytes = size;
      final destUri = res['uri']?.toString() ?? '';
      return (
        alreadyExists: res['alreadyExists'] == true,
        // 네이티브 판정 + Dart 이중 확인: 목적지가 원본 그 자체면 삭제 금지
        sameFile: res['sameFile'] == true || isSameUri(p.uri, destUri),
        destUri: destUri,
        sha256: res['sha256']?.toString() ?? '',
        size: size,
        modifiedMs: (res['modifiedMs'] as num?)?.toInt() ?? 0,
        segments: segments,
      );
    }

    // Android 9 이하는 갤러리 폴더 쓰기에 WRITE_EXTERNAL_STORAGE 권한이
    // 필요하다. 거부되면 시작하지 않고 안내한다 (원본은 그대로).
    if (!toPicked) {
      var writeOk = true;
      try {
        writeOk =
            await _saf.invokeMethod<bool>('ensureWriteAccess', {
              'purpose': 'galleryWrite',
            }) ??
            true;
      } catch (_) {}
      if (!writeOk) {
        if (mounted) {
          setState(() {
            _busy = false;
            _organizing = false;
          });
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(_s.resultTitle),
              content: Text(_s.writeAccessDenied),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(_s.ok),
                ),
              ],
            ),
          );
        }
        return;
      }
    }

    // Android 10 이동 모드 (K-3): 레거시 저장소 권한이 있어야 원본을
    // 직접 지울 수 있다. 거부돼도 복사는 진행하고, 원본이 남으면
    // 결과 화면에서 이유를 안내한다.
    if (_mode == OrganizeMode.move) {
      try {
        final ok =
            await _saf.invokeMethod<bool>('ensureWriteAccess', {
              'purpose': 'legacyDelete',
            }) ??
            true;
        if (!ok) _log('Android 10 원본 삭제 권한 거부 — 원본이 남을 수 있음');
      } catch (_) {}
    }

    // 시작 전 용량 확인: 필요한 용량(원본 크기 합)과 남은 공간을 비교해
    // 부족하면 시작하지 않는다. 크기를 모르는 파일은 파일 길이로 보완한다.
    // 지정 폴더는 남은 공간을 알 수 없어 복사 중 용량 부족 오류로 안전 중단한다.
    if (!toPicked) {
      var needed = 0;
      for (final p in targets) {
        if (p.sizeBytes > 0) {
          needed += p.sizeBytes;
        } else if (p.path.isNotEmpty) {
          try {
            needed += await File(p.path).length();
          } catch (_) {}
        }
      }
      int? available;
      try {
        final docs = await getApplicationDocumentsDirectory();
        available = await _saf.invokeMethod<int>('availableBytes', {
          'path': docs.path,
        });
      } catch (_) {}
      if (needed > 0 &&
          !hasEnoughSpace(availableBytes: available, neededBytes: needed)) {
        if (mounted) {
          setState(() {
            _busy = false;
            _organizing = false;
          });
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(_s.resultTitle),
              content: Text(_s.storageFullNote),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(_s.ok),
                ),
              ],
            ),
          );
        }
        return;
      }
    }

    // 이동 모드: 복사·검증이 끝났거나 이미 정리됨이 확인된 원본만 모아
    // 마지막에 삭제한다. 복사 실패한 원본은 절대 지우지 않는다.
    // Android 11+는 다른 앱 소유 미디어를 휴지통 동의 창으로 보내며
    // (createTrashRequest), 500장씩 나눠 동의를 받는다 (K-4/K-6).
    final copiedForDelete = <PhotoItem>[];
    final destUriOf = <PhotoItem, String>{};
    var sameFileKept = 0;

    // 되돌리기 기록(저널) (#40): 먼저 쓰고 나중에 실행한다.
    // 정리 중 앱이 죽어도 무엇이 복사됐는지 남아 되돌릴 수 있다.
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final journal = OrganizeJournal(
      runId: '$nowMs-${targets.length}',
      atMs: nowMs,
      pkg: _pkgName,
      installTimeMs: _installTimeMs,
      sdk: _sdkInt,
      mode: _mode.name,
      destKind: toPicked ? 'saf' : 'mediastore',
      destTreeUri: toPicked ? (_destTreeUri ?? '') : '',
      items: [],
    );
    await _saveJournal(journal);
    final journalItemOf = <PhotoItem, UndoItem>{};
    (String, String) albumInfoOf(PhotoItem p) {
      final idx = _selectedAlbumIds.indexOf(p.albumId ?? '');
      if (idx < 0) return ('', '');
      return (
        idx < _selectedAlbumNames.length ? _selectedAlbumNames[idx] : '',
        idx < _selectedAlbumPaths.length ? _selectedAlbumPaths[idx] : '',
      );
    }

    final batch = await runOrganizeBatch<PhotoItem>(
      targets,
      isCancelled: () => _organizeCancelRequested,
      onProgress: (doneCount, total) {
        if (mounted) setState(() => _organizeDone = doneCount);
      },
      copyOne: (p) async {
        final r = await copyOne(p);
        if (r.destUri.isNotEmpty) destUriOf[p] = r.destUri;
        if (r.sameFile) {
          // 목적지 파일이 원본 그 자체 (PinPiece 폴더 재이동 등).
          // 지우면 유일한 정리본이 사라지므로 삭제 대상에서 제외한다.
          sameFileKept++;
          _log('이미 정리 폴더에 있는 원본이라 삭제 제외: ${p.name}');
        } else if (r.destUri.isNotEmpty) {
          // 새로 만든 복사본만 되돌리기 대상(created=true).
          // alreadyExists 재사용 파일은 이전 정리 결과라 절대 지우지 않는다.
          final (albumName, albumRel) = albumInfoOf(p);
          final item = UndoItem(
            name: p.name,
            copyUri: r.destUri,
            copyRel: toPicked
                ? r.segments.join('/')
                : 'Pictures/PinPiece/${r.segments.join('/')}',
            copySize: r.size,
            copySha256: r.sha256,
            copyModifiedMs: r.modifiedMs,
            created: !r.alreadyExists,
            origUri: p.uri,
            origRel: albumRel,
            origAlbumName: albumName,
            origTakenMs: p.takenAt?.millisecondsSinceEpoch ?? 0,
            isVideo: p.isVideo,
          );
          journal.items.add(item);
          journalItemOf[p] = item;
          if (journal.items.length % 100 == 0) {
            await _saveJournal(journal);
          }
        }
        if (shouldDeleteOriginal(
          moveMode: _mode == OrganizeMode.move,
          copyVerified: !r.alreadyExists,
          alreadyExists: r.alreadyExists,
          sameFile: r.sameFile,
        )) {
          copiedForDelete.add(p);
        }
        return r.alreadyExists;
      },
    );
    done = batch.done.length;
    skippedAlready = batch.skipped.length;
    failed = batch.failures.length;
    final cancelled = batch.cancelled;
    final storageFull = batch.storageFull;
    for (final (p, e) in batch.failures) {
      firstError ??= e.toString();
      failures.add((p, _s.copyFailedReason(e)));
      _log('정리 실패 ${p.name}: $e');
    }
    if (copiedForDelete.isNotEmpty) {
      final uriItems = copiedForDelete.where((p) => p.uri.isNotEmpty).toList();
      final pathItems = copiedForDelete.where((p) => p.uri.isEmpty).toList();
      if (uriItems.isNotEmpty) {
        // U-3: 삭제 동의 창이 떠 있는 동안 앱이 죽어도 기록이 실제와
        // 어긋나지 않게, 삭제 직전에 unknown으로 바꾸고 전체 저장한다.
        for (final p in uriItems) {
          journalItemOf[p]?.origResult = OrigResult.unknown;
        }
        await _saveJournal(journal);
        final (deletedUris, trashedUris, refused, sdk) =
            await _deleteOriginalsBatch(
          uriItems,
        );
        consentRefused = refused;
        deleteSdk = sdk;
        for (final p in uriItems) {
          // 되돌리기 기록: 휴지통으로 갔는지 영구 삭제됐는지 남긴다.
          final item = journalItemOf[p];
          if (item != null) {
            item.origResult = origResultAfterDelete(
              trashed: trashedUris.contains(p.uri),
              deleted: deletedUris.contains(p.uri),
            );
          }
          if (!deletedUris.contains(p.uri)) {
            deleteFailed++;
            deleteFailures.add(p);
          }
        }
        await _saveJournal(journal);
        _log('원본 삭제 결과: ${deletedUris.length}/${uriItems.length}개 삭제됨');
      }
      for (final p in pathItems) {
        // 직접 고른 파일의 path는 앱 캐시 복사본이라 원본 삭제가 안 된다.
        // 캐시만 지우고, 원본이 남았다고 솔직히 알린다.
        var removed = false;
        if (p.path.isNotEmpty) {
          try {
            await File(p.path).delete();
            removed = true;
          } catch (_) {}
        }
        _log('직접 고른 파일 ${p.name}: 캐시 삭제=$removed, 원본은 갤러리에 남음');
        deleteFailed++;
        deleteFailures.add(p);
      }
    }
    // 표지 사진 _표지 파일 (취소 시 생략). 기존 표지를 지우고 다시 써서
    // "_표지 (1)"이 쌓이지 않게 하고, 실패는 로그와 결과 화면에 남긴다
    // (R-7: 삭제 거부·이름 변경 실패 시 갤러리에 표지가 2개 남을 수 있음).
    // 원본은 이동 모드에서 이미 지워졌을 수 있어 정리된 복사본을 원본으로 쓴다.
    var coverFailed = 0;
    for (final p in cancelled ? const <PhotoItem>[] : targets.where(_isCover)) {
      try {
        final segments = _destSegments(p);
        var src = destUriOf[p] ?? (p.uri.isNotEmpty ? p.uri : p.path);
        var ext = '.jpg';
        if (p.isVideo) {
          // 동영상 표지는 썸네일 이미지를 _표지.jpg로 저장한다.
          var thumb = p.thumbPath;
          if (thumb == null || !await File(thumb).exists()) {
            thumb = await _saf.invokeMethod<String>('thumbnail', {
              'uri': p.uri.isNotEmpty ? p.uri : null,
              'path': p.path.isNotEmpty ? p.path : null,
              'size': 1080,
            });
          }
          if (thumb == null || !await File(thumb).exists()) {
            _log('표지 저장 실패 ${p.name}: 동영상 썸네일을 만들 수 없음');
            coverFailed++;
            continue;
          }
          src = thumb;
        } else {
          final dot = p.name.lastIndexOf('.');
          if (dot > 0) ext = p.name.substring(dot);
        }
        if (toPicked) {
          final destDir = await _saf.invokeMethod<String>('ensureDir', {
            'treeUri': _destTreeUri,
            'segments': segments,
          });
          // 임시 이름으로 검증 복사 후 기존 표지 삭제·이름 변경 (N-6).
          // 복사가 실패하면 기존 표지가 그대로 남는다.
          final res = await _saf.invokeMapMethod<String, dynamic>(
            'replaceCoverInDir',
            {'src': src, 'destDirUri': destDir, 'name': '_표지$ext'},
          );
          if (res == null || res['sha256'] == null) {
            _log('표지 저장 실패 ${p.name}: 검증 결과를 받지 못함');
            coverFailed++;
          } else if (res['renamed'] != true) {
            _log('표지 이름 변경 실패 ${p.name}: ${res['name']}로 남음');
            coverFailed++;
          }
        } else {
          final rel = 'Pictures/PinPiece/${segments.join('/')}';
          final res = await _saf
              .invokeMapMethod<String, dynamic>('replaceCoverInMediaStore', {
                'src': src,
                'relativePath': rel,
                'name': '_표지$ext',
                'takenMs': p.takenAt?.millisecondsSinceEpoch ?? 0,
              });
          if (res == null || res['sha256'] == null) {
            _log('표지 저장 실패 ${p.name}: 검증 결과를 받지 못함');
            coverFailed++;
          } else if (res['renamed'] != true) {
            _log('표지 이름 변경 실패 ${p.name}: ${res['name']}로 남음');
            coverFailed++;
          }
        }
      } catch (e) {
        _log('표지 저장 실패 ${p.name}: $e');
        coverFailed++;
      }
    }
    await _pullNativeLogs();
    // 무료 장수는 처음 정리되는 사진만 센다 (재실행·중복 건너뜀은 차감 없음).
    // 이름+촬영시각+크기 키와 원본/목적지 URI 키를 함께 저장해, 이동 후
    // URI가 바뀌어도 같은 사진으로 알아본다.
    final counted = countNewOrganizedKeyGroups(
      _organizedKeys,
      [...batch.done, ...batch.skipped].map(
        (p) => organizedKeysFor(
          uri: p.uri,
          name: p.name,
          takenAt: p.takenAt,
          size: p.sizeBytes,
          destUri: destUriOf[p] ?? '',
        ).map(shortOrganizedKey),
      ),
    );
    _organizedKeys
      ..clear()
      ..addAll(counted.keys);
    // Block Store용 기본 키만 따로 모은다 (URI 키는 로컬에만, N-8).
    for (final p in [...batch.done, ...batch.skipped]) {
      final identity = blockStoreIdentityKey(
        name: p.name,
        takenAt: p.takenAt,
        size: p.sizeBytes,
      );
      if (identity != null) {
        _organizedIdentityKeys.add(shortOrganizedKey(identity));
      }
    }
    _organizedCount += counted.newlyCounted;
    // 되돌리기 기록 확정. 무료 장수는 되돌려도 반환하지 않는다 (#40).
    journal.counted = counted.newlyCounted;
    journal.state = cancelled ? JournalState.partial : JournalState.done;
    await _saveJournal(journal);
    // 누적 라이브러리에 이번 정리 결과를 쌓는다. 다음 정리가 이전
    // 나라를 지도에서 지우지 않게 하는 핵심 기록이다.
    final libraryAdded = <LibraryEntry>[];
    for (final p in [...batch.done, ...batch.skipped]) {
      final place = p.tripEdgePlace ?? p.place;
      final destUri = destUriOf[p] ?? '';
      if (place == null || destUri.isEmpty) continue;
      libraryAdded.add(
        LibraryEntry(
          uri: destUri,
          name: p.name,
          country: place.country,
          city: place.city,
          lat: place.lat,
          lng: place.lng,
          takenMs: p.takenAt?.millisecondsSinceEpoch ?? 0,
          isVideo: p.isVideo,
          folderRel: toPicked
              ? _destSegments(p).join('/')
              : 'Pictures/PinPiece/${_destSegments(p).join('/')}',
          source: toPicked ? 'saf' : 'mediastore',
        ),
      );
    }
    if (libraryAdded.isNotEmpty) {
      _setLibrary(mergeLibrary(_library, libraryAdded));
      await _saveLibrary();
    }
    _saveSettings();
    // 재설치 후에도 무료 카운터가 이어지도록 Block Store에도 저장.
    _persistCounterToBlockStore();
    if (mounted) {
      setState(() {
        _busy = false;
        _organizing = false;
        // 전부 성공했을 때만 완료로 표시해 정리 버튼을 비활성화한다.
        // 취소·복사 실패·원본 삭제 실패·표지 실패가 있으면 다시
        // 실행할 수 있게 버튼을 남긴다.
        if (isOrganizeFullyComplete(
          cancelled: cancelled,
          failed: failed,
          deleteFailed: deleteFailed,
          coverFailed: coverFailed,
        )) {
          _completedOrganizeKeys.addAll(targets.map(_organizeKeyOf));
        }
      });
    }
    final destDesc = toPicked
        ? '${_destTreeName ?? ''} / ${_fs.rootFolder}'
        : 'Pictures/PinPiece/${_fs.rootFolder}';
    final cancelNote = cancelled
        ? '${_s.organizeCancelledNote(done, targets.length - done - skippedAlready)}\n\n'
        : '';
    if (!mounted) return;
    final excluded = _excludedItems();
    final deleteOutcome = classifyDeleteResult(
      requested: copiedForDelete.where((p) => p.uri.isNotEmpty).length,
      deleted:
          copiedForDelete.where((p) => p.uri.isNotEmpty).length -
          deleteFailures.where((p) => p.uri.isNotEmpty).length,
      consentRefused: consentRefused,
    );
    final retryableDelete = deleteFailures
        .where((p) => p.uri.isNotEmpty)
        .toList();
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          cancelled
              ? _s.organizeCancelledTitle
              : failed == 0
              ? _s.doneTitle
              : _s.resultTitle,
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$cancelNote${_s.doneBody(done, failed)}\n\n$destDesc\n$_examplePath'
                  '${skippedAlready > 0 ? '\n\n${_s.alreadyOrganizedNote(skippedAlready)}' : ''}'
                  '${deferredTrips > 0 ? '\n\n${_s.deferredTripsNote(deferredTrips, deferredPhotos)}' : ''}'
                  '${coverFailed > 0 ? '\n\n${_s.coverReplaceFailedNote(coverFailed)}' : ''}'
                  '${sameFileKept > 0 ? '\n\n${_s.sameFileKeptNote(sameFileKept)}' : ''}'
                  '${storageFull ? '\n\n${_s.storageFullNote}' : ''}'
                  '${deleteOutcome == DeleteConsentOutcome.refused
                      ? '\n\n${_s.deleteRefusedNote(retryableDelete.length)}'
                      : deleteSdk == 29 && retryableDelete.isNotEmpty
                      ? '\n\n${_s.android10DeleteLeftNote(retryableDelete.length)}'
                      : deleteFailed > 0
                      ? '\n\n${_s.deleteFailedNote(deleteFailed)}'
                      : ''}'
                  '\n\n${_lifetimeOwned ? _s.lifetimeOwned : _s.freeRemainingWithLifetime(freeRemainingCount(_organizedCount), _lifetimePrice)}',
                ),
                if (failures.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    _s.failedItemsTitle(failures.length),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  for (final f in failures) _photoReasonRow(f.$1, f.$2),
                ],
                if (deleteFailures.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    _s.copiedOriginalsLeftTitle(deleteFailures.length),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  for (final f in deleteFailures)
                    _photoReasonRow(f, _s.originalStillThere),
                ],
                if (excluded.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    _s.excludedItemsTitle(excluded.length),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  for (final e in excluded.take(50))
                    _photoReasonRow(e.$1, excludedReasonLabel(e.$2, _s)),
                  if (excluded.length > 50)
                    Text(
                      _s.moreItems(excluded.length - 50),
                      style: const TextStyle(fontSize: 12),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (failures.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'retry'),
              child: Text(_s.retryFailedOnly),
            ),
          if (retryableDelete.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'retryDelete'),
              child: Text(_s.retryDelete),
            ),
          if (journal.hasPending)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'undo'),
              child: Text(_s.undoLast),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'ok'),
            child: Text(retryableDelete.isNotEmpty ? _s.keepOriginals : _s.ok),
          ),
        ],
      ),
    );
    if (action == 'undo') {
      await _undoLastOrganize();
    } else if (action == 'retry' && failures.isNotEmpty) {
      await _runOrganize(failures.map((f) => f.$1).toList());
    } else if (action == 'retryDelete' && retryableDelete.isNotEmpty) {
      await _setKeepScreenOn(true);
      for (final p in retryableDelete) {
        journalItemOf[p]?.origResult = OrigResult.unknown;
      }
      await _saveJournal(journal);
      final (deletedUris, trashedUris, refused, sdk) =
            await _deleteOriginalsBatch(
        retryableDelete,
      );
      await _setKeepScreenOn(false);
      // 다시 지우기 결과도 되돌리기 기록에 반영한다.
      // N-2: 지워지지 않은 항목(동의 거절 등)은 unknown으로 남기지
      // 않고 본 정리와 같게 kept로 되돌린다.
      for (final p in retryableDelete) {
        final item = journalItemOf[p];
        if (item != null) {
          item.origResult = origResultAfterDelete(
            trashed: trashedUris.contains(p.uri),
            deleted: deletedUris.contains(p.uri),
          );
        }
      }
      await _saveJournal(journal);
      final remaining = retryableDelete
          .where((p) => !deletedUris.contains(p.uri))
          .length;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_s.resultTitle),
          content: Text(
            remaining == 0
                ? _s.originalsDeleted
                : refused
                ? _s.deleteRefusedNote(remaining)
                : sdk == 29
                ? _s.android10DeleteLeftNote(remaining)
                : _s.deleteFailedNote(remaining),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_s.ok),
            ),
          ],
        ),
      );
    }
    // 실패한 것만 다시 정리하는 경우를 빼고, 완료 창을 닫으면
    // 선택·미리보기·버튼 개수를 전부 초기화한다 (0.5.41).
    if (action != 'retry') _resetSelectionAfterOrganize();
  }

  /// 정리 완료 후 선택·미리보기·개수 표시를 전부 0으로 초기화한다.
  /// 앨범 선택, 불러온 사진, 정리 대상 개수가 이전 값으로 남지 않게
  /// 한다 (0.5.41). 지도·스탬프 누적 기록은 그대로 둔다.
  void _resetSelectionAfterOrganize() {
    if (!mounted) return;
    setState(() {
      _selectedAlbumIds = [];
      _selectedAlbumNames = [];
      _selectedAlbumPaths = [];
      _photos = [];
      _isSample = false;
      _photosFromAlbums = false;
      _albumTruncated = null;
      _completedOrganizeKeys.clear();
      _selectedCountry = null;
      _selectedCityKey = null;
      _focusLat = null;
      _focusLng = null;
      _organizeDone = 0;
      _organizeTotal = 0;
    });
    _saveSettings();
  }

  /// 폴더 경로 표시 이름. Pictures/PinPiece 접두사는 떼고 보여 준다.
  String _undoFolderLabel(String rel) {
    var label = rel.trim();
    for (final prefix in ['Pictures/PinPiece/', 'Pictures/PinPiece']) {
      if (label.startsWith(prefix)) {
        label = label.substring(prefix.length);
        break;
      }
    }
    return label.isEmpty ? rel : label;
  }

  /// 정리 기록 목록. 앱을 껐다 켜도 저널 파일에서 다시 읽어 남는다.
  /// 최신 미완료 기록만 폴더를 골라 복구할 수 있고, 오래된 기록은
  /// 차례가 올 때까지 이유와 함께 비활성으로 보여 준다.
  /// 정리 기록·폴더 복구 화면. 앱을 껐다 켜도 저널 파일에서 다시
  /// 읽어 남는다. 파일 단위 판정(#42)이라 기록 순서와 관계없이
  /// 아무 정리 폴더나 골라 복구할 수 있다.
  Future<void> _showUndoHistory() async {
    final visible = visibleJournals(
      _journals,
      pkg: _pkgName,
      installTimeMs: _installTimeMs,
    );
    final folderCounts = folderUndoCounts(visible);
    if (folderCounts.isEmpty) {
      _toast(_s.undoNone);
      return;
    }
    final folders = folderCounts.keys.toList()..sort();
    final selected = <String>{};
    final picked = await showModalBottomSheet<Set<String>?>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _s.undoHistory,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(_s.undoHistoryHint, style: TextStyle(color: kMuted)),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final folder in folders)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: const Icon(Icons.folder_outlined),
                          title: Text(_undoFolderLabel(folder)),
                          subtitle: Text(
                            _s.undoFolderSummary(
                              folderCounts[folder]!.files,
                              folderCounts[folder]!.origRestores,
                            ),
                          ),
                          value: selected.contains(folder),
                          onChanged: (v) => setSheet(() {
                            if (v == true) {
                              selected.add(folder);
                            } else {
                              selected.remove(folder);
                            }
                          }),
                        ),
                      const Divider(),
                      for (final j in visible)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.history_outlined),
                          title: Text(
                            _s.undoRecordSummary(
                              DateTime.fromMillisecondsSinceEpoch(
                                j.atMs,
                              ).toString().substring(0, 16),
                              j.pendingCount,
                              j.isMove,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, <String>{}),
                      child: Text(_s.undoAllFolders),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(_s.cancel),
                    ),
                    FilledButton(
                      onPressed: selected.isEmpty
                          ? null
                          : () => Navigator.pop(ctx, {...selected}),
                      child: Text(_s.undoRestore),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // 취소(null)면 아무것도 바꾸지 않는다. 빈 집합은 전체 복구.
    if (picked == null || !mounted) return;
    await _undoOrganize(folders: picked.isEmpty ? null : picked);
  }

  Future<void> _undoLastOrganize() => _undoOrganize();

  /// 정리 되돌리기 실행 (#41·#42 파일 단위 판정).
  /// - [folders]가 있으면 그 폴더들의 복사본 파일만, 없으면 전체.
  /// - 복사본 파일마다 모든 기록 항목을 묶어, 원본 복원을 먼저 하고
  ///   원본이 휴지통 밖에 있을 때만 복사본을 지운다 (U-1).
  /// - 재사용(created=false) 항목도 원본 복원 대상이다 (U-2).
  /// - 만든 기록이 없는 파일·편집된 파일은 남긴다.
  Future<void> _undoOrganize({Set<String>? folders}) async {
    if (_undoing) return;
    final visible = visibleJournals(
      _journals,
      pkg: _pkgName,
      installTimeMs: _installTimeMs,
    );
    final groups = planFileUndo(visible, folders);
    if (groups.isEmpty) {
      _toast(_s.undoNone);
      return;
    }
    // 지정 폴더(SAF) 권한이 지금 폴더와 다르면 막는다 (U-5 출시 후).
    final safMismatch = groups.any(
      (g) => g.refs.any(
        (r) =>
            r.$1.destKind == 'saf' &&
            r.$1.destTreeUri.isNotEmpty &&
            r.$1.destTreeUri != _destTreeUri,
      ),
    );
    if (safMismatch) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_s.undoHistory),
          content: Text(_s.undoFolderPermissionNote),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_s.ok),
            ),
          ],
        ),
      );
      return;
    }
    // 사진 접근이 일부만 허용된 상태에서는 원본·복사본 조회가
    // "없음"으로 나와 복구가 된 것처럼 기록만 완료될 수 있다.
    // 갤러리 폴더가 얽힌 복구는 전체 접근일 때만 진행하고,
    // 아니면 이유와 해결 방법을 안내하고 중단한다.
    final needsGallery = groups.any(
      (g) => g.refs.any((r) => r.$1.destKind == 'mediastore'),
    );
    if (needsGallery) {
      String? level;
      try {
        level = await _saf.invokeMethod<String>('photoAccessLevel');
      } catch (_) {}
      if (level != null && level != 'full' && mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(_s.undoHistory),
            content: Text(_s.undoPhotoAccessNote),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(_s.ok),
              ),
            ],
          ),
        );
        return;
      }
    }
    final folderNames = groups.map((g) => g.copyRel).toSet().toList()
      ..sort();
    // N-2: "만든 사진 N장"은 만든 기록이 있는 그룹만 센다.
    final counts = undoConfirmCounts(groups);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_s.undoConfirmTitle),
        content: Text(
          [
            _s.undoFolderConfirmBody(
              folderNames.map(_undoFolderLabel).join(', '),
              counts.createdFiles,
              counts.restoreOriginals,
              // N-2: 휴지통 30일 안내는 sdk≥30 + 전부 mediastore일 때만.
              trash30: undoTrashNoteApplies(sdk: _sdkInt, groups: groups),
            ),
            _s.undoFreeNote,
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_s.undoRestore),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    _undoing = true;
    _undoCancelRequested = false;
    final summary = UndoSummary();
    final progress = ValueNotifier<int>(0);
    final affected = <OrganizeJournal>{
      for (final g in groups) ...g.refs.map((r) => r.$1),
    };
    await _setKeepScreenOn(true);
    for (final j in affected) {
      j.state = JournalState.undoing;
      await _saveJournal(j);
    }
    if (!mounted) {
      _undoing = false;
      await _setKeepScreenOn(false);
      return;
    }
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(_s.undoing),
        content: ValueListenableBuilder<int>(
          valueListenable: progress,
          builder: (_, done, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: groups.isEmpty ? 1 : done / groups.length,
              ),
              const SizedBox(height: 10),
              Text('$done / ${groups.length}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _undoCancelRequested = true,
            child: Text(_s.cancel),
          ),
        ],
      ),
    );

    Future<Map<String, dynamic>?> mediaInfoOf(String uri) async {
      if (uri.isEmpty) return null;
      try {
        return await _saf.invokeMapMethod<String, dynamic>('mediaInfo', {
          'uri': uri,
        });
      } catch (_) {
        return null;
      }
    }

    Future<OrigState> origStateOf(UndoItem item) async {
      // N-1: 다시 복사해 되살린 원본은 새 URI(restoredUri)로 조회한다.
      // 옛 origUri를 보면 missing이라 복사본이 영영 남는다.
      final info = await mediaInfoOf(item.effectiveOrigUri);
      if (info == null || info['error'] == true) return OrigState.unknown;
      if (info['exists'] != true) return OrigState.missing;
      return info['isTrashed'] == true
          ? OrigState.inTrash
          : OrigState.present;
    }

    Future<CopyCheck> copyCheckOf(FileUndoGroup g) async {
      final item = g.checkItem;
      final info = await mediaInfoOf(g.copyUri);
      // 조회 오류·권한 부족은 "없음"이 아니다. 없는 것으로 처리하면
      // 폴더가 남았는데 기록만 완료돼 다시 복구할 수 없게 된다.
      final bool? exists = (info == null || info['error'] == true)
          ? null
          : info['exists'] == true;
      final size = (info?['size'] as num?)?.toInt() ?? 0;
      final modified = (info?['modified'] as num?)?.toInt() ?? 0;
      var check = checkCopy(
        item: item,
        exists: exists,
        actualSize: size,
        actualModifiedMs: modified,
      );
      if (check == CopyCheck.same &&
          needsHashCheck(
            item: item,
            actualSize: size,
            actualModifiedMs: modified,
          )) {
        String? sha;
        try {
          final h = await _saf.invokeMapMethod<String, dynamic>('hashUri', {
            'uri': g.copyUri,
          });
          sha = h?['sha256']?.toString();
        } catch (_) {}
        check = checkCopy(
          item: item,
          exists: exists,
          actualSize: size,
          actualModifiedMs: modified,
          actualSha256: sha,
        );
      }
      return check;
    }

    try {
      // 1) 원본 복원 먼저 (U-2: created와 무관). unknown(U-3)은
      //    조회해 휴지통이면 복원, 밖에 있으면 kept로 판단한다.
      final trashRestore = <UndoItem>[];
      final recopy = <(FileUndoGroup, UndoItem)>[];
      for (final g in groups) {
        if (_undoCancelRequested) {
          summary.cancelled = true;
          break;
        }
        for (final item in g.origRestores) {
          final state = await origStateOf(item);
          switch (planOrigRestore(
            item: item,
            origInTrash: state == OrigState.inTrash,
            origExistsOutsideTrash: state == OrigState.present,
          )) {
            case OrigRestorePlan.copyOnly:
              item.origResult = OrigResult.kept;
            case OrigRestorePlan.trashRestore:
              trashRestore.add(item);
            case OrigRestorePlan.recopy:
              recopy.add((g, item));
          }
        }
      }
      for (final j in affected) {
        await _saveJournal(j);
      }

      if (!summary.cancelled) {
        // 2) 휴지통 복원 (500장 단위 동의). 거절하면 복사본을 지우지 않는다.
        for (final chunk in chunkList(trashRestore, kDeleteChunkSize)) {
          if (_undoCancelRequested) {
            summary.cancelled = true;
            break;
          }
          try {
            final res = await _saf.invokeMapMethod<String, dynamic>(
              'restoreOriginals',
              {'uris': chunk.map((e) => e.origUri).toList()},
            );
            final restored =
                (res?['restored'] as List?)?.map((e) => e.toString()).toSet() ??
                <String>{};
            final log = res?['log']?.toString() ?? '';
            if (log.isNotEmpty) _log('원본 복원: $log');
            for (final item in chunk) {
              if (restored.contains(item.origUri)) {
                item.origResult = OrigResult.kept;
                summary.restoredOriginals++;
              } else {
                // 복원 안 된 것은 다시 복사로 넘긴다.
                final g = groups.firstWhere(
                  (g) => g.refs.any((r) => identical(r.$2, item)),
                );
                recopy.add((g, item));
              }
            }
            if (res?['consentRefused'] == true) {
              summary.consentRefused = true;
              break;
            }
          } catch (e) {
            _log('원본 복원 호출 실패: $e');
            for (final item in chunk) {
              final g = groups.firstWhere(
                (g) => g.refs.any((r) => identical(r.$2, item)),
              );
              recopy.add((g, item));
            }
          }
          for (final j in affected) {
            await _saveJournal(j);
          }
        }
      }

      if (!summary.consentRefused && !summary.cancelled) {
        // 3) 다시 복사 (휴지통에서 비워졌거나 영구 삭제였던 원본).
        //    복사본이 없으면 다시 복사할 수 없어 실패로 남긴다.
        if (recopy.isNotEmpty) {
          var needed = 0;
          for (final (_, item) in recopy) {
            needed += item.copySize;
          }
          int? available;
          try {
            final docs = await getApplicationDocumentsDirectory();
            available = await _saf.invokeMethod<int>('availableBytes', {
              'path': docs.path,
            });
          } catch (_) {}
          if (needed > 0 &&
              !hasEnoughSpace(
                availableBytes: available,
                neededBytes: needed,
              )) {
            for (final (_, item) in recopy) {
              item.undo = UndoItemState.failed;
              summary.failed++;
            }
            recopy.clear();
            if (mounted) _toast(_s.undoStorageFullNote);
          }
        }
        for (final (g, item) in recopy) {
          if (_undoCancelRequested) {
            summary.cancelled = true;
            break;
          }
          if (await copyCheckOf(g) == CopyCheck.missing) {
            item.undo = UndoItemState.failed;
            summary.failed++;
            continue;
          }
          try {
            final (rel, _) = recopyRelPath(item);
            final res = await _saf.invokeMapMethod<String, dynamic>(
              'copyToMediaStore',
              {
                'src': g.copyUri,
                'relativePath': rel,
                'name': sanitizeFolderSegment(item.name),
                'isVideo': item.isVideo,
                'takenMs': item.origTakenMs,
              },
            );
            if (res == null || res['sha256'] == null) {
              throw Exception('복원 복사 검증 결과를 받지 못했어요');
            }
            // N-1: 되살린 원본의 새 URI를 기록해야 4단계 판정에서
            // 원본이 있는 것으로 보고 복사본을 지운다. URI가 없으면
            // 성공으로 치지 않고 실패로 남겨 재시도하게 한다
            // (재시도 시 같은 파일이 alreadyExists로 잡혀 URI를 받는다).
            final restoredUri = res['uri']?.toString() ?? '';
            if (restoredUri.isEmpty) {
              throw Exception('복원된 원본 위치를 받지 못했어요');
            }
            if (restoredUri == g.copyUri) {
              // 복사본 그 자체가 원본 위치인 경우. 지우면 유일한
              // 파일이 사라지므로 기록하지 않고 남긴다 (안전 쪽).
              throw Exception('복원 위치가 정리 복사본과 같아요');
            }
            item.restoredUri = restoredUri;
            item.origResult = OrigResult.kept;
            item.restoredAsNewFile = true;
            summary.restoredOriginals++;
            summary.restoredAsNewFiles++;
            // 앱이 여기서 종료돼도 새 원본 URI가 기록에 남게 바로 저장.
            for (final r in g.refs) {
              if (identical(r.$2, item)) await _saveJournal(r.$1);
            }
          } catch (e) {
            item.undo = UndoItemState.failed;
            summary.failed++;
            _log('원본 다시 복사 실패 ${item.name}: $e');
          }
        }
        for (final j in affected) {
          await _saveJournal(j);
        }
      }

      if (!summary.consentRefused && !summary.cancelled) {
        // 4) 파일마다 복사본 삭제 판정 (U-1: 원본이 밖에 있을 때만).
        final deletable = <FileUndoGroup>[];
        for (final g in groups) {
          if (_undoCancelRequested) {
            summary.cancelled = true;
            break;
          }
          final check = await copyCheckOf(g);
          final origStates = <OrigState>[];
          for (final r in g.refs) {
            origStates.add(await origStateOf(r.$2));
          }
          final decision = decideCopy(
            group: g,
            origStatesAfterRestore: origStates,
            copyCheck: check,
          );
          switch (decision) {
            case CopyDecision.delete:
              deletable.add(g);
            case CopyDecision.alreadyGone:
              summary.skippedMissing++;
              for (final r in g.refs) {
                // 원본 복원이 끝난 항목만 완료. 원본도 없으면 실패로 남긴다.
                r.$2.undo = r.$2.needsOrigRestore
                    ? UndoItemState.failed
                    : UndoItemState.done;
              }
            case CopyDecision.keepNoOriginal:
              summary.keptNoOriginal++;
              for (final r in g.refs) {
                // 재시도 가능하게 실패로 남긴다 (원본을 되살리면 다시 가능).
                if (r.$2.needsCopyDelete || r.$2.needsOrigRestore) {
                  r.$2.undo = UndoItemState.failed;
                }
              }
            case CopyDecision.keepUnknown:
              summary.keptUnknown++;
              for (final r in g.refs) {
                if (r.$2.needsCopyDelete || r.$2.needsOrigRestore) {
                  r.$2.undo = UndoItemState.failed;
                }
              }
            case CopyDecision.keepNoCreator:
              summary.keptNoCreator++;
              for (final r in g.refs) {
                r.$2.undo = r.$2.needsOrigRestore
                    ? UndoItemState.failed
                    : UndoItemState.skippedNoCreator;
              }
            case CopyDecision.keepEdited:
              summary.skippedEdited++;
              for (final r in g.refs) {
                r.$2.undo = r.$2.needsOrigRestore
                    ? UndoItemState.failed
                    : UndoItemState.skippedEdited;
              }
          }
          progress.value++;
        }
        for (final j in affected) {
          await _saveJournal(j);
        }

        // 5) 삭제 확정 파일만 지운다.
        if (!summary.cancelled && deletable.isNotEmpty) {
          final needConsent = <FileUndoGroup>[];
          for (final g in deletable) {
            if (_undoCancelRequested) {
              summary.cancelled = true;
              break;
            }
            var removed = false;
            final destKind = g.creator == null
                ? 'mediastore'
                : g.refs.firstWhere((r) => r.$2.created).$1.destKind;
            if (destKind == 'mediastore') {
              try {
                removed =
                    await _saf.invokeMethod<bool>('trashOwn', {
                      'uri': g.copyUri,
                    }) ??
                    false;
              } catch (_) {}
            }
            if (removed) {
              summary.removedCopies++;
              for (final r in g.refs) {
                r.$2.undo = UndoItemState.done;
              }
            } else {
              needConsent.add(g);
            }
          }
          if (needConsent.isNotEmpty && !summary.cancelled) {
            final (deleted, _, refused, _) = await _deleteUrisBatch(
              needConsent.map((e) => e.copyUri).toList(),
            );
            if (refused) summary.consentRefused = true;
            for (final g in needConsent) {
              if (deleted.contains(g.copyUri)) {
                summary.removedCopies++;
                for (final r in g.refs) {
                  r.$2.undo = UndoItemState.done;
                }
              } else {
                final info = await mediaInfoOf(g.copyUri);
                if (info != null &&
                    info['error'] != true &&
                    (info['exists'] != true || info['isTrashed'] == true)) {
                  summary.removedCopies++;
                  for (final r in g.refs) {
                    r.$2.undo = UndoItemState.done;
                  }
                } else {
                  summary.failed++;
                  for (final r in g.refs) {
                    if (r.$2.needsCopyDelete) {
                      r.$2.undo = UndoItemState.failed;
                    } else if (!r.$2.needsOrigRestore) {
                      r.$2.undo = UndoItemState.done;
                    }
                  }
                }
              }
            }
          }
          for (final j in affected) {
            await _saveJournal(j);
          }

        }
        // 6) 빈 폴더 정리: 복사본이 다 지워졌거나 이미 없는 폴더는 표지(_표지)까지
        // 지워 갤러리에서 폴더가 사라지게 한다. 표지 말고 다른
        // 파일이 남아 있으면 네이티브가 아무것도 지우지 않는다.
        // 아직 복구할 항목이 남은 폴더는 건드리지 않는다.
        final doneFolders = <String>{
          for (final g in groups)
            if (g.refs.every((r) => r.$2.undo == UndoItemState.done))
              g.copyRel,
        };
        for (final folder in doneFolders) {
          final stillPending = visible.any(
            (j) => j.items.any(
              (i) => i.copyRel == folder && i.undoable,
            ),
          );
          if (stillPending) continue;
          final sample = groups.firstWhere((g) => g.copyRel == folder);
          final journal = sample.refs
            .firstWhere((r) => r.$2.created, orElse: () => sample.refs.first)
            .$1;
          try {
            final Map<String, dynamic>? res;
            if (journal.destKind == 'saf' &&
                journal.destTreeUri.isNotEmpty) {
              res = await _saf.invokeMapMethod<String, dynamic>(
                'cleanupSafFolder',
                {
                  'treeUri': journal.destTreeUri,
                  'segments': folder.split('/'),
                },
              );
              // 상위 폴더도 비었으면 함께 정리한다.
              final segments = folder.split('/');
              for (var i = segments.length - 1; i >= 1; i--) {
                try {
                  await _saf.invokeMethod<bool>('deleteDirIfEmpty', {
                    'treeUri': journal.destTreeUri,
                    'segments': segments.sublist(0, i),
                  });
                } catch (_) {}
              }
            } else {
              res = await _saf.invokeMapMethod<String, dynamic>(
                'cleanupOrganizedFolder',
                {'relativePath': folder},
              );
            }
            if (((res?['remaining'] as num?)?.toInt() ?? -1) == 0) {
              summary.cleanedFolders++;
            }
          } catch (e) {
            _log('빈 폴더 정리 실패 $folder: $e');
          }
        }
      }
    } finally {
      for (final j in affected) {
        j.state = j.hasPending ? JournalState.partial : JournalState.undone;
        await _saveJournal(j);
      }
      // 되돌리기로 지워진(또는 이미 없는) 복사본은 지도에서도 뺀다.
      // 남긴 복사본(편집·원본 없음·기록 지남)은 그대로 표시한다.
      final removedUris = <String>{
        for (final g in groups)
          if (g.refs.every((r) => r.$2.undo == UndoItemState.done))
            g.copyUri,
      };
      if (removedUris.isNotEmpty) {
        _setLibrary(removeFromLibrary(_library, removedUris));
        await _saveLibrary();
      }
      await _setKeepScreenOn(false);
      _undoing = false;
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        setState(() {});
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_s.undoHistory),
        content: Text(
          [
            if (summary.consentRefused) _s.undoRefusedNote,
            _s.undoResultBody(
              removed: summary.removedCopies,
              restored: summary.restoredOriginals,
              restoredNew: summary.restoredAsNewFiles,
              edited: summary.skippedEdited,
              missing: summary.skippedMissing,
              failed: summary.failed,
              keptNoOriginal: summary.keptNoOriginal,
              keptNoCreator: summary.keptNoCreator,
              keptUnknown: summary.keptUnknown,
              cleanedFolders: summary.cleanedFolders,
            ),
            _s.undoFreeNote,
          ].join('\n\n'),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_s.ok),
          ),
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
        photo.inferredPlace = false;
        photo.borderNeedsReview = false;
        photo.borderOtherPlace = null;
        photo.borderFarFromCity = false;
        photo.recommended = null;
        photo.inferenceConfidence = null;
        photo.recommendReason = null;
        _assignTrips(_photos);
      });
      _toast(
        '${photo.name} → ${countryNameIn(chosen.country, _folderLangCode)} ${cityNameIn(chosen.city, _folderLangCode)}',
      );
    }
  }

  // ---------- 미리보기 ----------
  Widget _folderTreePreview([List<PhotoItem>? photos]) {
    final counts = <String, int>{};
    for (final p in photos ?? _targets) {
      final key = _destSegments(p).join('/');
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final keys = counts.keys.toList()..sort();
    if (keys.isEmpty) {
      return Text(
        _organizeBlockReason ?? _s.reasonNoPhotos,
        style: TextStyle(color: kMuted),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final k in keys)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Icon(Icons.folder, color: kSkin.accentDeep, size: 18),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      k,
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text('${counts[k]}', style: TextStyle(color: kMuted)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// 갤러리에서 보일 모습 미리보기 (스크린샷 형태: 국기 썸네일+경로+폴더명+장수)
  Widget _galleryPreview() {
    final byFolder = <String, List<PhotoItem>>{};
    for (final p in _targets) {
      byFolder.putIfAbsent(_destSegments(p).join('/'), () => []).add(p);
    }
    final entries = byFolder.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kMint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.photo_library_outlined, size: 18, color: kTealDark),
              const SizedBox(width: 6),
              Text(
                _s.galleryPreview,
                style: TextStyle(fontWeight: FontWeight.w600, color: kTealDark),
              ),
            ],
          ),
          SizedBox(height: 12),
          if (entries.isEmpty)
            Text(_examplePath, style: TextStyle(color: kMuted, fontSize: 13))
          else
            SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: entries.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (_, i) {
                  final e = entries[i];
                  final sample = e.value.first;
                  final segs = _destSegments(sample);
                  final parent = segs.length > 2 ? segs[segs.length - 2] : null;
                  final flag = _dateOnlyActive
                      ? '📅'
                      : sample.place == null
                      ? '📁'
                      : flagEmoji(sample.place!.country);
                  return SizedBox(
                    width: 150,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 150,
                          height: 84,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [kSkin.accentSoft, kSkin.accent],
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            flag,
                            style: const TextStyle(fontSize: 30),
                          ),
                        ),
                        SizedBox(height: 6),
                        if (parent != null)
                          Text(
                            '$parent ›',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: kMuted),
                          ),
                        Text(
                          segs.last,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _countLabel(e.value),
                          style: TextStyle(fontSize: 12, color: kMuted),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  /// 표시 크기에 맞는 해상도로 사진을 보여준다.
  /// [targetPx]는 긴 변 기준 목표 해상도(기기 픽셀). 작은 타일은 480,
  /// 2열 그리드는 900, 큰 카드는 1600, 전체화면은 2048을 쓴다.
  Widget _thumbOf(
    PhotoItem p, {
    double iconSize = 40,
    int targetPx = 480,
    BoxFit fit = BoxFit.cover,
  }) {
    final Widget base;
    if (p.thumbPath == null && p.path.isEmpty && p.uri.isEmpty) {
      base = Container(
        color: p.sampleColor,
        child: Icon(p.sampleIcon, size: iconSize, color: Colors.white),
      );
    } else {
      base = _PhotoImage(photo: p, targetPx: targetPx, fit: fit);
    }
    if (!p.isVideo) return base;
    // 영상: 대표 프레임 위에 재생 표시 + 길이
    final dur = durationLabel(p.durationMs);
    return Stack(
      fit: StackFit.expand,
      children: [
        base,
        Center(
          child: Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.play_arrow, color: Colors.white, size: 22),
          ),
        ),
        if (dur.isNotEmpty)
          Positioned(
            right: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                dur,
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
          ),
      ],
    );
  }

  /// 개수 표기: 영상이 섞여 있으면 "N장 · 영상 M개"로 명확히
  String _countLabel(Iterable<PhotoItem> items) {
    final list = items.toList();
    final videos = list.where((e) => e.isVideo).length;
    if (videos == 0) return _s.countOnly(list.length);
    return '${_s.countOnly(list.length)} · ${_s.videoCount(videos)}';
  }

  /// 폴더 이름 조각 칩: 선택 시 파란 배경 + 원형 순서 배지
  Widget _namePartChip(NamePart part, String label) {
    final idx = _nameParts.indexOf(part);
    final selected = idx >= 0;
    return Material(
      color: selected ? kTeal : kMint,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          setState(() {
            if (selected) {
              if (_nameParts.length > 1) _nameParts.remove(part);
            } else {
              _nameParts.add(part);
            }
          });
          _saveSettings();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${idx + 1}',
                    style: TextStyle(
                      color: kTealDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                SizedBox(width: 8),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : kInk,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nameBuilderCard() {
    final labels = {
      NamePart.date: _s.partDate,
      NamePart.flag: _s.partFlag,
      NamePart.country: _s.partCountry,
      NamePart.city: _s.partCity,
    };
    return Card(
      elevation: 0,
      color: kCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE8E2D9)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _s.folderComposition,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _nameParts = [
                        NamePart.date,
                        NamePart.flag,
                        NamePart.country,
                      ];
                      _nestInCountry = false;
                    });
                    _saveSettings();
                  },
                  child: Text(_s.resetDefault),
                ),
              ],
            ),
            SizedBox(height: 4),
            Text(
              _s.folderNameHint,
              style: TextStyle(color: kMuted, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final part in NamePart.values)
                  _namePartChip(part, labels[part]!),
              ],
            ),
            const SizedBox(height: 12),
            _galleryPreview(),
          ],
        ),
      ),
    );
  }

  Widget _travelModeCard() {
    final count = _visiblePhotos.where(_inTravelPeriod).length;
    return Card(
      elevation: 0,
      color: kCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.luggage_outlined, color: kCoral),
                const SizedBox(width: 8),
                Text(
                  _s.travelMode,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            SizedBox(height: 6),
            Text(
              _travelPeriod == null
                  ? _s.travelModeHint
                  : '${_fmtRange(_travelPeriod!)} · ${_travelNameTemplate == 'custom' ? _travelFolderName : _s.travelTemplate}'
                        '${count > 0 ? ' · ${_s.travelModeCount(count)}' : ''}',
              style: TextStyle(color: kMuted),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                OutlinedButton(
                  onPressed: _editTravelMode,
                  child: Text(
                    _travelPeriod == null ? _s.travelModeSet : _s.edit,
                  ),
                ),
                if (_travelPeriod != null)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _travelPeriod = null;
                        _travelFolderName = '';
                      });
                      _saveSettings();
                    },
                    child: Text(_s.turnOff),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _fmtRange(DateTimeRange r) =>
      '${r.start.year}.${r.start.month}.${r.start.day} ~ ${r.end.year}.${r.end.month}.${r.end.day}';

  Future<void> _editTravelMode() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 3),
      initialDateRange:
          _travelPeriod ??
          DateTimeRange(start: now, end: now.add(const Duration(days: 7))),
      helpText: _s.travelMode,
    );
    if (range == null || !mounted) return;
    final controller = TextEditingController(text: _travelFolderName);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_s.travelFolderName),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: _s.travelFolderHint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(_s.save),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    setState(() {
      _travelPeriod = range;
      _travelFolderName = name;
      _travelNameTemplate = 'custom';
    });
    _saveSettings();
    _toast(_s.travelModeSaved);
  }


  Future<bool> _confirmStampDelete(String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_s.stampDeleteTitle),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_s.stampDelete),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _hideStamps(Set<String> keys) {
    setState(() {
      _hiddenStamps.addAll(keys.where((k) => k.isNotEmpty));
      if (_selectedCountry != null &&
          keys.any(
            (k) => countryNameIn(k, _folderLangCode) == _selectedCountry,
          )) {
        _selectedCountry = null;
        _selectedCityKey = null;
      }
    });
    _saveSettings();
  }

  void _restoreStamps(Set<String> keys) {
    setState(() => _hiddenStamps.removeAll(keys));
    _saveSettings();
  }

  /// 설정 > 스탬프 관리: 전체/선택 삭제와 지운 스탬프 다시 추가.
  void _showStampManager() {
    final selected = <String>{};
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final counts = <String, int>{};
          for (final p in _viewPhotos) {
            final k = stampKeyOf(p);
            if (k.isNotEmpty) counts[k] = (counts[k] ?? 0) + 1;
          }
          final keys = counts.keys.toList()..sort();
          final visibleKeys = keys
              .where((k) => !_hiddenStamps.contains(k))
              .toList();
          Future<void> deleteKeys(Set<String> ks) async {
            if (ks.isEmpty) return;
            final body = ks.length == 1
                ? _s.stampDeleteBody(countryNameIn(ks.first, _s.lang))
                : _s.stampDeleteManyBody(ks.length);
            if (!await _confirmStampDelete(body)) return;
            _hideStamps(ks);
            selected.removeAll(ks);
            if (ctx.mounted) setSheet(() {});
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _s.stampManager,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _s.stampManagerHint,
                      style: TextStyle(color: kMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    if (keys.isEmpty)
                      Text(_s.stampNone, style: TextStyle(color: kMuted))
                    else ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: visibleKeys.isEmpty
                                ? null
                                : () => deleteKeys(visibleKeys.toSet()),
                            child: Text(_s.stampDeleteAll),
                          ),
                          OutlinedButton(
                            onPressed: selected.isEmpty
                                ? null
                                : () => deleteKeys({...selected}),
                            child: Text(
                              '${_s.stampDeleteSelected} (${selected.length})',
                            ),
                          ),
                          OutlinedButton(
                            onPressed: _hiddenStamps.isEmpty
                                ? null
                                : () {
                                    _restoreStamps({..._hiddenStamps});
                                    setSheet(() {});
                                  },
                            child: Text(_s.stampRestoreAll),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (final k in keys)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: selected.contains(k),
                          onChanged: _hiddenStamps.contains(k)
                              ? null
                              : (v) => setSheet(() {
                                  v == true
                                      ? selected.add(k)
                                      : selected.remove(k);
                                }),
                          title: Text(
                            '${flagEmoji(k)} ${countryNameIn(k, _s.lang)}',
                          ),
                          subtitle: Text(
                            '${counts[k]} · ${_hiddenStamps.contains(k) ? _s.stampHidden : _s.stampVisible}',
                          ),
                          secondary: _hiddenStamps.contains(k)
                              ? TextButton(
                                  onPressed: () {
                                    _restoreStamps({k});
                                    setSheet(() {});
                                  },
                                  child: Text(_s.stampRestore),
                                )
                              : TextButton(
                                  onPressed: () => deleteKeys({k}),
                                  child: Text(_s.stampDelete),
                                ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _s.settings,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        _s.uiLang,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(width: 10),
                      for (final (code, label) in const [
                        ('ko', '한국어'),
                        ('en', 'English'),
                        ('ja', '日本語'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(label),
                            selected: _s.lang == code,
                            onSelected: (_) {
                              setState(() {
                                _s = AppStrings(code);
                                uiLangNotifier.value = code;
                              });
                              setSheet(() {});
                              _saveSettings();
                            },
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: 18),
                  Text(
                    _s.styleTitle,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  SizedBox(height: 4),
                  Text(
                    _s.styleHint,
                    style: TextStyle(fontSize: 12.5, color: kMuted),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final (value, label) in [
                        (0, _s.styleStamp),
                        (1, _s.styleClean),
                      ])
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: value == 0 ? 10 : 0,
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () {
                                styleNotifier.value = value;
                                setState(() {});
                                setSheet(() {});
                                _saveSettings();
                              },
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: value == 1
                                      ? const Color(0xFFF2F2F7)
                                      : const Color(0xFFFAF6EC),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: styleNotifier.value == value
                                        ? kSkin.accentDeep
                                        : kBorder,
                                    width: styleNotifier.value == value
                                        ? 2.2
                                        : 1,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: value == 1
                                            ? Colors.white
                                            : const Color(0xFFFFFCF4),
                                        borderRadius: BorderRadius.circular(
                                          value == 1 ? 12 : 6,
                                        ),
                                        border: Border.all(
                                          color: value == 1
                                              ? const Color(0xFFE5E5EA)
                                              : const Color(0xFFE2D8C2),
                                          style: value == 1
                                              ? BorderStyle.solid
                                              : BorderStyle.solid,
                                        ),
                                      ),
                                      alignment: Alignment.centerLeft,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            width: 56,
                                            height: 7,
                                            color: value == 1
                                                ? Color(0xFF1C1C1E)
                                                : Color(0xFF3E352C),
                                          ),
                                          SizedBox(height: 5),
                                          Container(
                                            width: 84,
                                            height: 5,
                                            color: kMuted.withValues(
                                              alpha: 0.6,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: kSkin.accent,
                                        borderRadius: BorderRadius.circular(11),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        if (styleNotifier.value == value)
                                          Icon(
                                            Icons.check_circle,
                                            size: 17,
                                            color: kSkin.accentDeep,
                                          ),
                                        if (styleNotifier.value == value)
                                          const SizedBox(width: 4),
                                        Text(
                                          label,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: 18),
                  Text(
                    _s.skinColorTitle,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  SizedBox(height: 4),
                  Text(
                    _s.skinColorHint,
                    style: TextStyle(fontSize: 12.5, color: kMuted),
                  ),
                  const SizedBox(height: 10),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: kSkins.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 0.82,
                        ),
                    itemBuilder: (ctx, i) {
                      final selected = skinNotifier.value == i;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          skinNotifier.value = i;
                          setState(() {});
                          setSheet(() {});
                          _saveSettings();
                        },
                        child: Column(
                          children: [
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: kSkins[i].accentSoft,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected
                                        ? kSkins[i].accentDeep
                                        : kBorder,
                                    width: selected ? 2.2 : 1,
                                  ),
                                ),
                                padding: const EdgeInsets.all(7),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: kSkins[i].accent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: selected
                                        ? const Icon(
                                            Icons.check,
                                            color: Colors.white,
                                            size: 22,
                                          )
                                        : (kSkins[i].id == 'photo'
                                              ? const Icon(
                                                  Icons.image_outlined,
                                                  color: Colors.white,
                                                  size: 20,
                                                )
                                              : null),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: 5),
                            Text(
                              _s.skinName(kSkins[i].id),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: selected ? kSkin.accentDeep : kInk,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        _s.depth,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(width: 10),
                      SegmentedButton<DepthMode>(
                        segments: [
                          ButtonSegment(
                            value: DepthMode.countryOnly,
                            label: Text(_s.countryOnly),
                          ),
                          ButtonSegment(
                            value: DepthMode.countryCity,
                            label: Text(_s.countryCity),
                          ),
                        ],
                        selected: {_depth},
                        onSelectionChanged: (v) {
                          setState(() => _depth = v.first);
                          setSheet(() {});
                          _saveSettings();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _s.folderLang,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text(_s.followUi),
                              selected: _folderLang == FolderLang.followUi,
                              onSelected: (_) {
                                setState(
                                  () => _folderLang = FolderLang.followUi,
                                );
                                setSheet(() {});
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
                                  setSheet(() {});
                                  _saveSettings();
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_s.homeCountry),
                    subtitle: Text(_s.homeCountryHint),
                    trailing: DropdownButton<String>(
                      value: homeCountry,
                      items: [
                        for (final c in homeCountryOptionsFor(
                          _s.lang,
                          deviceCountry: defaultHomeCountry(),
                        ))
                          DropdownMenuItem(
                            value: c,
                            child: Text(countryNameIn(c, _s.lang)),
                          ),
                        DropdownMenuItem(
                          value: '',
                          child: Text(_s.homeCountryNone),
                        ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => homeCountry = v);
                        _homeCountryConfirmed = true; // 직접 고른 값 (R-8)
                        setSheet(() {});
                        _saveSettings();
                      },
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_s.includeDomestic),
                    subtitle: Text(_s.includeDomesticHint),
                    value: _includeDomestic,
                    onChanged: (v) {
                      setState(() => _includeDomestic = v);
                      setSheet(() {});
                      _saveSettings();
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_s.farDomesticTrip),
                    subtitle: Text(_s.farDomesticTripHint),
                    value: farDomesticTripEnabled,
                    onChanged: (v) {
                      setState(() => farDomesticTripEnabled = v);
                      setSheet(() {});
                      _assignTrips(_photos);
                      _saveSettings();
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _s.tripEdgeTitle,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _s.tripEdgeHint,
                    style: TextStyle(fontSize: 12, color: kMuted),
                  ),
                  Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(
                          _s.tripEdgeRadiusLabel(tripEdgeRadiusKm),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: tripEdgeRadiusKm,
                          min: 1,
                          max: 10,
                          divisions: 9,
                          onChanged: (v) {
                            setState(() => tripEdgeRadiusKm = v);
                            setSheet(() {});
                            _assignTrips(_photos);
                            _saveSettings();
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(
                          _s.tripEdgeWindowLabel(tripEdgeWindowHours),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: tripEdgeWindowHours.toDouble(),
                          min: 6,
                          max: 48,
                          divisions: 7,
                          onChanged: (v) {
                            setState(() => tripEdgeWindowHours = v.round());
                            setSheet(() {});
                            _assignTrips(_photos);
                            _saveSettings();
                          },
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _s.inferredModeTitle,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        ChoiceChip(
                          label: Text(_s.inferredAskEach),
                          selected: _inferredMode == InferredMode.askEach,
                          onSelected: (_) {
                            setState(() {
                              _inferredMode = InferredMode.askEach;
                              _inferredModeChosen = true;
                            });
                            setSheet(() {});
                            _saveSettings();
                          },
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(_s.inferredAuto),
                          selected: _inferredMode == InferredMode.auto,
                          onSelected: (_) {
                            setState(() {
                              _inferredMode = InferredMode.auto;
                              _inferredModeChosen = true;
                              _applyInferred(
                                _photos
                                    .where(
                                      (p) =>
                                          p.place == null &&
                                          p.recommended != null,
                                    )
                                    .toList(),
                              );
                              _assignTrips(_photos);
                            });
                            setSheet(() {});
                            _saveSettings();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _s.storageLocation,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _destChoice == DestChoice.pickedFolder &&
                            _destTreeUri != null
                        ? '${_destTreeName ?? _s.pickedFolder} / ${_fs.rootFolder}'
                        : 'Pictures/PinPiece/${_fs.rootFolder}',
                    style: TextStyle(fontSize: 13, color: kMuted),
                  ),
                  if (_destChoice == DestChoice.appFolder) ...[
                    const SizedBox(height: 2),
                    Text(
                      _s.galleryFolderHint,
                      style: TextStyle(fontSize: 12, color: kMuted),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          await _pickDestFolder();
                          if (ctx.mounted) setSheet(() {});
                        },
                        icon: const Icon(Icons.folder_open_outlined, size: 18),
                        label: Text(_s.pickFolderAgain),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _checkOldAppFolder(force: true),
                        icon: const Icon(
                          Icons.drive_file_move_outlined,
                          size: 18,
                        ),
                        label: Text(_s.moveOldFolder),
                      ),
                      OutlinedButton.icon(
                        onPressed: _destChoice == DestChoice.appFolder
                            ? null
                            : () {
                                setState(
                                  () => _destChoice = DestChoice.appFolder,
                                );
                                setSheet(() {});
                                _saveSettings();
                              },
                        icon: const Icon(Icons.home_outlined, size: 18),
                        label: Text(_s.useAppFolder),
                      ),
                    ],
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.workspace_premium_outlined,
                      color: kAmber,
                    ),
                    title: Text(
                      _lifetimeOwned
                          ? _s.lifetimeOwned
                          : _s.freeRemainingWithLifetime(
                              freeRemainingCount(_organizedCount),
                              _lifetimePrice,
                            ),
                    ),
                    subtitle: Text(
                      _entitlementPhase == EntitlementPhase.pending
                          ? _s.purchasePending
                          : _s.lifetimeTitle,
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showPaywall();
                    },
                  ),

                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.local_post_office_outlined),
                    title: Text(_s.stampManager),
                    subtitle: Text(_s.stampManagerHint),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showStampManager();
                    },
                  ),
                  Builder(
                    builder: (_) {
                      final journals = visibleJournals(
                        _journals,
                        pkg: _pkgName,
                        installTimeMs: _installTimeMs,
                      );
                      final j = _latestUndoable;
                      final folderCounts = folderUndoCounts(
                        visibleJournals(
                          _journals,
                          pkg: _pkgName,
                          installTimeMs: _installTimeMs,
                        ),
                      );
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.undo_outlined),
                        title: Text(_s.undoHistory),
                        subtitle: Text(
                          journals.isEmpty
                              ? _s.undoNone
                              : j == null
                              ? _s.undoHistoryHint
                              : _s.undoLastHint(
                                  DateTime.fromMillisecondsSinceEpoch(
                                    j.atMs,
                                  ).toString().substring(0, 16),
                                  j.pendingCount,
                                  j.isMove,
                                ),
                        ),
                        enabled: folderCounts.isNotEmpty && !_undoing,
                        onTap: folderCounts.isEmpty
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                _showUndoHistory();
                              },
                      );
                    },
                  ),
                  // D-2: 방침 URL이 비어 있으면 항목 자체를 숨긴다.
                  if (kPrivacyPolicyUrl.isNotEmpty)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: Text(_s.privacyPolicy),
                      subtitle: Text(_s.privacyPolicyHint),
                      trailing: const Icon(Icons.open_in_new, size: 18),
                      onTap: () async {
                        try {
                          await _saf.invokeMethod<bool>('openUrl', {
                            'url': kPrivacyPolicyUrl,
                          });
                        } catch (_) {
                          _toast(_s.loadFailed);
                        }
                      },
                    ),
                  // D-1: 로그 복사는 일반 메뉴로. 복사 전에 파일 이름·
                  // 경로·URI·좌표를 가린다.
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.copy_all_outlined),
                    title: Text(_s.logCopy),
                    subtitle: Text(_s.logCopyHint),
                    onTap: () async {
                      await Clipboard.setData(
                        ClipboardData(
                          text: sanitizeLogForSharing(
                            '[PinPiece $kAppVersion 로그]\n'
                            '${_logs.isEmpty ? '(로그 없음)' : _logs.join('\n')}',
                          ),
                        ),
                      );
                      _toast(_s.logCopied);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.info_outline),
                    title: const Text('PinPiece $kAppVersion'),
                  ),
                  // D-1: 개발자 메뉴는 릴리스에서 숨긴다.
                  if (kDevMenuEnabled)
                    ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(_s.developerMenu),
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('여행모드 표시'),
                        subtitle: const Text('켜면 메인 상단에 여행모드가 보여요'),
                        value: _travelModeEnabled,
                        onChanged: (v) {
                          setState(() {
                            _travelModeEnabled = v;
                            if (!v && _appMode == AppMode.travel) {
                              _appMode = AppMode.view;
                            }
                          });
                          setSheet(() {});
                          _saveSettings();
                        },
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const _DevComparePage(),
                              ),
                            );
                          },
                          icon: const Icon(Icons.compare_arrows, size: 18),
                          label: const Text('폴더 비교·누락 원인 분석'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // R-1: 부풀려진 테스트 기기 카운터 정리 (개발자 메뉴 전용).
                      // 정식 배포 전 제거/숨김 검토 필요.
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                await _devFixFreeCounter(fullReset: false);
                                if (ctx.mounted) setSheet(() {});
                              },
                              icon: const Icon(
                                Icons.calculate_outlined,
                                size: 18,
                              ),
                              label: const Text('무료 카운터 재계산'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                await _devFixFreeCounter(fullReset: true);
                                if (ctx.mounted) setSheet(() {});
                              },
                              icon: const Icon(
                                Icons.restart_alt_outlined,
                                size: 18,
                              ),
                              label: const Text('무료 카운터 초기화'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'PinPiece $kAppVersion\n'
                          'organized=$_organizedCount lifetime=$_lifetimeOwned '
                          'phase=${_entitlementPhase.name} '
                          'price=${_lifetimePrice ?? '-'} '
                          'blockStore=${_blockStore.available ?? '?'}\n'
                          '${_logs.isEmpty ? '(로그 없음)' : _logs.reversed.take(30).join('\n')}',
                          style: TextStyle(fontSize: 11, color: kMuted),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------- 모드 ----------
  void _setAppMode(AppMode mode) {
    setState(() => _appMode = mode);
    _saveSettings(); // 다음 실행에도 이 모드로 시작
  }

  /// 목업의 파란 그라데이션 버튼 (앨범 고르기 / 이대로 정리 실행)
  Widget _gradientButton({
    required VoidCallback? onPressed,
    required IconData icon,
    required String label,
    double height = 54,
  }) => GradientActionButton(
    onPressed: onPressed,
    icon: icon,
    label: label,
    height: height,
  );

  Widget _modeSwitch() {
    final items = [
      (AppMode.view, Icons.map_outlined, _s.modeView),
      (AppMode.organize, Icons.create_new_folder_outlined, _s.modeOrganize),
      if (kDevMenuEnabled && _travelModeEnabled)
        (AppMode.travel, Icons.luggage_outlined, _s.modeTravel),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (mode, icon, label) in items)
            Tooltip(
              message: label,
              child: Material(
                color: _appMode == mode ? kSkin.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _setAppMode(mode),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    child: Icon(
                      icon,
                      size: 23,
                      color: _appMode == mode ? kInk : kMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 스크린샷 하단 바: 홈 · 지도 · 폴더 · 스탬프
  Widget _bottomIconBar() {
    final items = <(IconData, String, bool, VoidCallback)>[
      (
        Icons.home_outlined,
        _s.navHome,
        _appMode == AppMode.organize,
        () => _setAppMode(AppMode.organize),
      ),
      (
        Icons.map_outlined,
        _s.navMap,
        _appMode == AppMode.view && _viewTab == 0,
        () => setState(() {
          _appMode = AppMode.view;
          _viewTab = 0;
        }),
      ),
      (
        Icons.folder_outlined,
        _s.navFolders,
        _appMode == AppMode.view && _viewTab == 1,
        () => setState(() {
          _appMode = AppMode.view;
          _viewTab = 1;
        }),
      ),
      (
        Icons.local_post_office_outlined,
        _s.navStamps,
        _appMode == AppMode.view && _viewTab == 2,
        () => setState(() {
          _appMode = AppMode.view;
          _viewTab = 2;
        }),
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: kCard,
        border: Border(top: BorderSide(color: kBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final (icon, label, selected, onTap) in items)
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon,
                          size: 25,
                          color: selected ? kSkin.accentDeep : kMuted,
                        ),
                        SizedBox(height: 2),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: selected ? kSkin.accentDeep : kMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String? _koCountryForDisplay(String displayCountry) {
    for (final e in kCountryIso.entries) {
      if (countryNameIn(e.key, _folderLangCode) == displayCountry) {
        return e.key;
      }
    }
    return null;
  }

  /// 사진 고르기 카드 (정리모드)
  Widget _pickCard() {
    return StampCard(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
      child: Padding(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _s.headline,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_outlined, size: 16, color: kTealDark),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _s.privacyNote,
                    style: TextStyle(color: kMuted, height: 1.45),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _gradientButton(
              onPressed: _busy ? null : _pickAlbums,
              icon: Icons.photo_album_outlined,
              label: _s.pickAlbums,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _pickPhotos,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(_s.pickPhotos),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: _busy ? null : _toggleSample,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                      horizontal: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _isSample && _photos.isNotEmpty
                        ? _s.closeSample
                        : _s.sample,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(_s.periodAll),
                  selected: _periodMode == PeriodMode.all,
                  onSelected: (_) async {
                    if (_periodMode == PeriodMode.all) return;
                    setState(() => _periodMode = PeriodMode.all);
                    _saveSettings();
                    await _reloadAlbumsForPeriod();
                  },
                ),
                ChoiceChip(
                  label: Text(_s.period7),
                  selected: _periodMode == PeriodMode.last7,
                  onSelected: (_) async {
                    setState(() => _periodMode = PeriodMode.last7);
                    _saveSettings();
                    await _askPeriodFolderMode();
                    await _reloadAlbumsForPeriod();
                  },
                ),
                ChoiceChip(
                  label: Text(_s.period30),
                  selected: _periodMode == PeriodMode.last30,
                  onSelected: (_) async {
                    setState(() => _periodMode = PeriodMode.last30);
                    _saveSettings();
                    await _askPeriodFolderMode();
                    await _reloadAlbumsForPeriod();
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    _periodMode == PeriodMode.custom && _customPeriod != null
                        ? _fmtRange(_customPeriod!)
                        : _s.periodCustom,
                  ),
                  onPressed: _pickCustomPeriod,
                ),
              ],
            ),
            if (_albumTruncated != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 16, color: kCoral),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _albumTruncated!.$3
                            ? _s.albumTruncatedPeriod(
                                _albumTruncated!.$1,
                                _albumTruncated!.$2,
                              )
                            : _s.albumTruncatedAll(
                                _albumTruncated!.$1,
                                _albumTruncated!.$2,
                              ),
                        style: TextStyle(fontSize: 13, color: kCoral),
                      ),
                    ),
                  ],
                ),
              ),
            if (_period != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Icon(
                      _dateOnlyActive
                          ? Icons.calendar_month_outlined
                          : Icons.place_outlined,
                      size: 16,
                      color: kTealDark,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${_s.periodFolderCurrent}: '
                        '${_dateOnlyActive ? _s.periodFolderDateTitle : _s.periodFolderGpsTitle}',
                        style: TextStyle(fontSize: 13, color: kMuted),
                      ),
                    ),
                    TextButton(
                      onPressed: _askPeriodFolderMode,
                      child: Text(_s.periodFolderChange),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
    ),
  );

  /// 큰 대표사진 + 세부 정보 카드 (욱영진기록 스타일)
  Widget _tripCard(
    String country,
    String tripLabel,
    Map<String, List<PhotoItem>> cities,
  ) {
    final photos = cities.values.expand((l) => l).toList();
    final cover = photos.firstWhere(
      (p) => _isCover(p),
      orElse: () => photos.firstWhere(
        (p) => p.thumbPath != null || p.path.isNotEmpty,
        orElse: () => photos.first,
      ),
    );
    final dates = photos.map((p) => p.takenAt).whereType<DateTime>().toList()
      ..sort();
    final cityNames = <String>[];
    final byTime = [...photos]
      ..sort(
        (a, b) => (a.takenAt ?? DateTime(2100)).compareTo(
          b.takenAt ?? DateTime(2100),
        ),
      );
    for (final p in byTime) {
      if (p.place == null) continue;
      final name = cityNameIn(p.place!.city, _s.lang);
      if (!cityNames.contains(name)) cityNames.add(name);
    }
    final koCountry = _koCountryForDisplay(country);
    final enName = koCountry == null
        ? country
        : countryNameIn(koCountry, 'en').toUpperCase();
    String dateLine = tripLabel;
    if (dates.isNotEmpty) {
      final a = dates.first, b = dates.last;
      final days = DateTime(
        b.year,
        b.month,
        b.day,
      ).difference(DateTime(a.year, a.month, a.day)).inDays;
      dateLine = _s.tripDateRange(a, b, days);
    }
    final memo = _memos['$country/$tripLabel'];
    return Card(
      elevation: 0,
      color: kCard,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Color(0xFFE8E2D9)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() {
          _selectedCountry = country;
          _selectedCityKey = null;
        }),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                SizedBox(
                  height: 215,
                  width: double.infinity,
                  child: _thumbOf(cover, iconSize: 72, targetPx: 1600),
                ),
                Positioned(
                  top: 14,
                  left: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _isSample
                          ? _s.sample
                          : _s.photoCountChip(
                              photos.length,
                              photos.where((e) => e.isVideo).length,
                            ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    enName,
                    style: TextStyle(
                      letterSpacing: 2,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: kMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_flagForDisplay(country)} $country',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 6),
                  Text(dateLine, style: TextStyle(color: kMuted)),
                  if (cityNames.isNotEmpty) ...[
                    SizedBox(height: 4),
                    Text(
                      cityNames.join(' → '),
                      style: TextStyle(color: kMuted),
                    ),
                  ],
                  if (memo != null) ...[
                    SizedBox(height: 6),
                    Text(
                      '💌 $memo',
                      style: TextStyle(
                        color: kMuted,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (cityNames.isNotEmpty)
                        Chip(
                          label: Text(_s.cityCountChip(cityNames.length)),
                          visualDensity: VisualDensity.compact,
                        ),
                      Chip(
                        label: Text(
                          _s.photoCountChip(
                            photos.length,
                            photos.where((e) => e.isVideo).length,
                          ),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.edit_note, size: 18),
                        label: Text(_s.tripMemo),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _editMemo(
                          '$country/$tripLabel',
                          '$country $tripLabel',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _tripCards(
    Map<String, Map<String, Map<String, List<PhotoItem>>>> grouped,
    List<String> countries,
  ) => [
    for (final c in countries)
      for (final trip in grouped[c]!.entries)
        _tripCard(c, trip.key, trip.value),
  ];

  /// 사진 전체화면 뷰어 (스와이프로 넘기기, 폰/패드 공통)
  void _openViewer(List<PhotoItem> photos, int index) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _PhotoViewerPage(
          photos: photos,
          initialIndex: index,
          strings: _s,
          folderLangCode: _folderLangCode,
          thumbOf: (p) => _thumbOf(p, iconSize: 96, targetPx: 1200),
          onPlace: _placeManually,
          onCover: _chooseCover,
        ),
      ),
    );
  }

  Widget _photoGrid(List<PhotoItem> photos) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.92,
      ),
      itemCount: photos.length,
      itemBuilder: (context, i) => _PhotoTile(
        photo: photos[i],
        strings: _s,
        folderLangCode: _folderLangCode,
        isCover: _isCover(photos[i]),
        thumb: _thumbOf(photos[i], iconSize: 72, targetPx: 900),
        onTap: () => _openViewer(photos, i),
        onLongPress: () => _chooseCover(photos[i]),
      ),
    );
  }

  /// 나라 → 여행 → 도시 사진 목록 (뷰모드)
  List<Widget> _photoSections(
    Map<String, Map<String, Map<String, List<PhotoItem>>>> grouped,
    List<String> visibleCountries,
  ) {
    if (_selectedCityKey != null) {
      final parts = _selectedCityKey!.split('/');
      final photos = _visiblePhotos
          .where(
            (p) =>
                p.place != null &&
                p.place!.country == parts[0] &&
                p.place!.city == parts[1],
          )
          .toList();
      return [
        Row(
          children: [
            const Icon(Icons.place, size: 20, color: kCoral),
            const SizedBox(width: 4),
            Text(
              '${cityNameIn(parts[1], _s.lang)} · ${photos.length}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _photoGrid(photos),
        const SizedBox(height: 18),
      ];
    }
    return [
      for (final c in visibleCountries) ...[
        InkWell(
          onTap: () => setState(() {
            _selectedCountry = _selectedCountry == c ? null : c;
          }),
          child: Row(
            children: [
              if (_covers[c] != null && _covers[c]!.startsWith('/'))
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      File(_covers[c]!),
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      cacheWidth: 120,
                    ),
                  ),
                ),
              Text(
                '${_flagForDisplay(c)} $c',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 21,
                ),
              ),
              if (_covers[c] != null) const Text(' ⭐'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final trip in grouped[c]!.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.flight_takeoff, size: 18, color: kTeal),
                    const SizedBox(width: 4),
                    Text(
                      trip.key,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit_note, size: 20),
                      tooltip: _s.tripMemo,
                      onPressed: () =>
                          _editMemo('$c/${trip.key}', '$c ${trip.key}'),
                    ),
                  ],
                ),
                if (_showRoute)
                  Text(
                    _routeOf(trip.value),
                    style: TextStyle(color: kTealDark, fontSize: 13),
                  ),
                if (_memos['$c/${trip.key}'] != null)
                  Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Text(
                      '💌 ${_memos['$c/${trip.key}']}',
                      style: TextStyle(
                        color: kMuted,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (final entry in trip.value.entries) ...[
            if (entry.key.isNotEmpty) ...[
              Row(
                children: [
                  const Icon(Icons.place, size: 18, color: kCoral),
                  const SizedBox(width: 4),
                  Text(
                    '${entry.key} · ${entry.value.length}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_note, size: 19),
                    tooltip: _s.cityMemo,
                    onPressed: () =>
                        _editMemo('$c/${trip.key}/${entry.key}', entry.key),
                  ),
                ],
              ),
              if (_memos['$c/${trip.key}/${entry.key}'] != null)
                Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text(
                    '💌 ${_memos['$c/${trip.key}/${entry.key}']}',
                    style: TextStyle(
                      color: kMuted,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            _photoGrid(entry.value),
            const SizedBox(height: 18),
          ],
        ],
      ],
    ];
  }

  /// 뷰모드 (MVP 스크린샷 구성): 나라 칩 + 정렬 + 탭(지도 앨범/폴더 미리보기/나라 스탬프)
  List<Widget> _viewModeBody(
    Map<String, Map<String, Map<String, List<PhotoItem>>>> grouped,
    List<String> countries,
    Set<String> visitedIso,
    List<MapPin> pins,
    List<MapPin> cityLabels,
    List<MapPin> countryLabels,
  ) {
    if (_viewPhotos.isEmpty) {
      return [
        SizedBox(height: 48),
        Icon(Icons.map_outlined, size: 72, color: kTeal),
        SizedBox(height: 14),
        Center(
          child: Text(
            _s.viewEmpty,
            textAlign: TextAlign.center,
            style: TextStyle(color: kMuted, height: 1.6),
          ),
        ),
        const SizedBox(height: 22),
        FilledButton.icon(
          onPressed: () => _setAppMode(AppMode.organize),
          icon: const Icon(Icons.create_new_folder_outlined),
          label: Text(_s.goOrganize),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ];
    }

    final wide = MediaQuery.sizeOf(context).width >= 700;
    // 지운 스탬프는 지도·스탬프에서만 빼고 폴더 미리보기(grouped)는 유지.
    final mapStampPhotos = stampVisiblePhotos(_viewPhotos, _hiddenStamps);
    final visibleCountryNames = mapStampPhotos
        .map((p) => p.countryOf(_folderLangCode, _fs))
        .toSet();
    final realCountries = countries
        .where((c) => c != _fs.noLocation && visibleCountryNames.contains(c))
        .toList();

    List<PhotoItem> sortedPhotos(List<PhotoItem> list) {
      final out = [...list];
      switch (_sortMode) {
        case 'country':
          out.sort(
            (a, b) => a
                .countryOf(_folderLangCode, _fs)
                .compareTo(b.countryOf(_folderLangCode, _fs)),
          );
        case 'city':
          out.sort(
            (a, b) => a
                .cityOf(_folderLangCode, _fs)
                .compareTo(b.cityOf(_folderLangCode, _fs)),
          );
        default:
          out.sort(
            (a, b) => (a.takenAt ?? DateTime(2100)).compareTo(
              b.takenAt ?? DateTime(2100),
            ),
          );
      }
      return out;
    }

    final filtered = sortedPhotos(
      mapStampPhotos.where((p) {
        if (_selectedCountry == null) return true;
        return p.countryOf(_folderLangCode, _fs) == _selectedCountry;
      }).toList(),
    );

    void selectCountry(String? c) => setState(() {
      _selectedCountry = c;
      _selectedCityKey = null;
      if (c == null) {
        _focusLat = null;
        _focusLng = null;
      } else {
        final list = mapStampPhotos
            .where(
              (p) => p.place != null && p.countryOf(_folderLangCode, _fs) == c,
            )
            .toList();
        if (list.isNotEmpty) {
          _focusLat =
              list.map((p) => p.place!.lat).reduce((a, b) => a + b) /
              list.length;
          _focusLng =
              list.map((p) => p.place!.lng).reduce((a, b) => a + b) /
              list.length;
          _focusZoom = 5;
        }
      }
    });

    void selectCity(String key) => setState(() {
      _selectedCityKey = _selectedCityKey == key ? null : key;
      if (_selectedCityKey != null) {
        final parts = key.split('/');
        _selectedCountry = countryNameIn(parts[0], _folderLangCode);
        final city = kCities
            .where((c) => c.country == parts[0] && c.city == parts[1])
            .firstOrNull;
        _focusLat = city?.lat;
        _focusLng = city?.lng;
        _focusZoom = 7;
      }
    });

    // 도시 목록 (국기+도시+나라+장수)
    final cityMap = <String, List<PhotoItem>>{};
    for (final p in filtered.where((p) => p.place != null)) {
      cityMap
          .putIfAbsent('${p.place!.country}/${p.place!.city}', () => [])
          .add(p);
    }
    final cityEntries = cityMap.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    Widget cityRow(MapEntry<String, List<PhotoItem>> e) {
      final parts = e.key.split('/');
      final selected = _selectedCityKey == e.key;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: selected ? kSkin.accentSoft : kCard,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => selectCity(e.key),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Text(
                    flagEmoji(parts[0]),
                    style: const TextStyle(fontSize: 26),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    cityNameIn(parts[1], _s.lang),
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                  SizedBox(width: 8),
                  Text(
                    countryNameIn(parts[0], _s.lang),
                    style: TextStyle(color: kMuted),
                  ),
                  const Spacer(),
                  Text(
                    _countLabel(e.value),
                    style: TextStyle(
                      color: kTeal,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // 사진 목록 카드 (2열, 큰 썸네일+도시 칩+파일명+날짜+GPS 배지)
    Widget photoCardGrid(List<PhotoItem> photos, {int? columns}) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns ?? (wide ? 3 : 2),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.78,
        ),
        itemCount: photos.length,
        itemBuilder: (context, i) {
          final p = photos[i];
          final date = p.takenAt == null
              ? ''
              : '${p.takenAt!.year}.${p.takenAt!.month.toString().padLeft(2, '0')}.${p.takenAt!.day.toString().padLeft(2, '0')}';
          return GestureDetector(
            onTap: () => _openViewer(photos, i),
            onLongPress: () => _chooseCover(p),
            child: Container(
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: kBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _thumbOf(p, iconSize: 72, targetPx: 900),
                        if (p.place != null)
                          Positioned(
                            left: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${flagEmoji(p.place!.country)} ${cityNameIn(p.place!.city, _s.lang)}',
                                style: TextStyle(
                                  color: kInk,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              date,
                              style: TextStyle(color: kMuted, fontSize: 12.5),
                            ),
                            const SizedBox(width: 6),
                            if (p.hasGps || p.place != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFD9EBDD),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  _s.gpsOk,
                                  style: const TextStyle(
                                    color: Color(0xFF4E7A5A),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    final mapPins = [
      for (final e in cityMap.entries)
        MapPin(
          e.value.first.place!.lat,
          e.value.first.place!.lng,
          cityNameIn(e.key.split('/')[1], _s.lang),
        ),
    ];

    Widget mapTab() {
      // 모든 도시 핀에 대표 사진 말풍선 표시 (선택한 도시는 조금 크게).
      // 대표 사진으로 지정한 사진이 그 도시에 있으면 그 사진을 쓴다.
      final bubbles =
          <
            ({
              double lat,
              double lng,
              double width,
              double height,
              Widget child,
            })
          >[];
      for (final e in cityEntries) {
        final photo = representativePhotoOf(e.value, _covers, _coverKeyOf);
        if (photo == null) continue;
        final selected = _selectedCityKey == e.key;
        final size = selected ? 88.0 : 72.0;
        bubbles.add((
          lat: e.value.first.place!.lat,
          lng: e.value.first.place!.lng,
          width: size,
          height: size + 10,
          child: GestureDetector(
            onTap: () => selectCity(e.key),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: size,
                  height: size,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected ? kTeal : kBorder,
                      width: selected ? 2 : 1,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 8),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: _thumbOf(photo, targetPx: 900),
                  ),
                ),
                CustomPaint(
                  size: const Size(18, 10),
                  painter: _BubbleTailPainter(),
                ),
              ],
            ),
          ),
        ));
      }
      final map = TileMap(
        bubbles: bubbles,
        lang: _s.lang,
        pins: mapPins,
        focusLat: _focusLat,
        focusLng: _focusLng,
        focusZoom: _focusZoom,
        height: wide ? 640 : 400,
        offlineText: _s.mapOffline,
        onPinTap: (pin) {
          final e = cityEntries
              .where(
                (e) => cityNameIn(e.key.split('/')[1], _s.lang) == pin.label,
              )
              .firstOrNull;
          if (e != null) selectCity(e.key);
        },
      );
      final countryCount = cityMap.keys
          .map((k) => k.split('/').first)
          .toSet()
          .length;
      Widget summaryChip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: kSkin.accentSoft,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: kSkin.accentDeep),
            SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: kInk,
              ),
            ),
          ],
        ),
      );
      final right = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              summaryChip(Icons.public, _s.countriesCount(countryCount)),
              summaryChip(
                Icons.location_city_outlined,
                _s.cityCountChip(cityMap.length),
              ),
              summaryChip(Icons.photo_outlined, _countLabel(filtered)),
            ],
          ),
          const SizedBox(height: 14),
          for (final e in cityEntries) cityRow(e),
          if (_selectedCityKey != null &&
              cityMap[_selectedCityKey] != null) ...[
            const SizedBox(height: 6),
            photoCardGrid(sortedPhotos(cityMap[_selectedCityKey]!)),
          ],
        ],
      );
      if (wide) {
        // 목업 구성: 왼쪽 지도에 기록된 앨범 목록, 오른쪽 지도
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _s.albumsOnMap,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  right,
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(flex: 6, child: map),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          map,
          SizedBox(height: 12),
          Text(_s.mapHint, style: TextStyle(color: kMuted, height: 1.55)),
          const SizedBox(height: 16),
          right,
        ],
      );
    }

    Widget folderTab() {
      // 여행 단위 트리: 📁2026 일본 여행 날짜·장수 > 국기 나라 > 📁도시 장수
      final byTrip = <String, List<PhotoItem>>{};
      for (final p in filtered.where((p) => p.place != null)) {
        byTrip.putIfAbsent(p.tripLabel ?? p.segmentDate ?? '', () => []).add(p);
      }
      final trips = byTrip.entries.toList()
        ..sort((a, b) {
          final da = a.value
              .map((p) => p.takenAt)
              .whereType<DateTime>()
              .fold<DateTime?>(
                null,
                (m, d) => m == null || d.isBefore(m) ? d : m,
              );
          final db = b.value
              .map((p) => p.takenAt)
              .whereType<DateTime>()
              .fold<DateTime?>(
                null,
                (m, d) => m == null || d.isBefore(m) ? d : m,
              );
          return (da ?? DateTime(2100)).compareTo(db ?? DateTime(2100));
        });
      String fmt(DateTime d) =>
          '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final trip in trips) ...[
            Builder(
              builder: (_) {
                final dates =
                    trip.value
                        .map((p) => p.takenAt)
                        .whereType<DateTime>()
                        .toList()
                      ..sort();
                final countryNames = <String>[];
                for (final p in trip.value) {
                  final n = countryNameIn(p.place!.country, _s.lang);
                  if (!countryNames.contains(n)) countryNames.add(n);
                }
                final year = dates.isEmpty ? '' : '${dates.first.year} ';
                // 폴더(여행/나라/도시)를 누르면 그 폴더 사진 목록을 펼친다
                Widget folderRow({
                  required String key,
                  required double indent,
                  required Widget label,
                  required List<PhotoItem> photos,
                }) {
                  final open = _folderOpenKey == key;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () =>
                            setState(() => _folderOpenKey = open ? null : key),
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: indent,
                            top: 6,
                            bottom: 6,
                            right: 8,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                open ? Icons.expand_more : Icons.chevron_right,
                                size: 20,
                                color: kMuted,
                              ),
                              const SizedBox(width: 4),
                              Flexible(child: label),
                            ],
                          ),
                        ),
                      ),
                      if (open) ...[
                        const SizedBox(height: 6),
                        Padding(
                          padding: EdgeInsets.only(left: indent + 24),
                          child: photoCardGrid(
                            sortedPhotos(photos),
                            columns: wide ? 3 : 2,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    folderRow(
                      key: 'trip:${trip.key}',
                      indent: 0,
                      photos: trip.value,
                      label: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        children: [
                          Text(
                            '📁 $year${_s.tripTitle(countryNames.join(' · '))}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 19,
                            ),
                          ),
                          if (dates.isNotEmpty)
                            Text(
                              '${fmt(dates.first)} ~ ${fmt(dates.last)} · ${_countLabel(trip.value)}',
                              style: TextStyle(color: kMuted),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final country in countryNames) ...[
                      Builder(
                        builder: (_) {
                          final countryPhotos = trip.value
                              .where(
                                (p) =>
                                    countryNameIn(p.place!.country, _s.lang) ==
                                    country,
                              )
                              .toList();
                          final cityPhotos = <String, List<PhotoItem>>{};
                          for (final p in countryPhotos) {
                            final city = cityNameIn(p.place!.city, _s.lang);
                            cityPhotos.putIfAbsent(city, () => []).add(p);
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              folderRow(
                                key: 'country:${trip.key}/$country',
                                indent: 28,
                                photos: countryPhotos,
                                label: Text(
                                  '${_flagForDisplay(country)} $country · ${_countLabel(countryPhotos)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              for (final e in cityPhotos.entries)
                                folderRow(
                                  key: 'city:${trip.key}/$country/${e.key}',
                                  indent: 56,
                                  photos: e.value,
                                  label: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: kMint,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          '📁 ${e.key}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        _countLabel(e.value),
                                        style: TextStyle(color: kMuted),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 18),
                  ],
                );
              },
            ),
          ],
        ],
      );
    }

    Widget stampTab() {
      final shown = _selectedCountry == null
          ? realCountries
          : realCountries.where((c) => c == _selectedCountry).toList();
      if (shown.isEmpty) {
        return Column(
          children: [
            const SizedBox(height: 32),
            Icon(Icons.local_post_office_outlined, size: 56, color: kTeal),
            const SizedBox(height: 12),
            Text(
              _s.stampAllHidden,
              textAlign: TextAlign.center,
              style: TextStyle(color: kMuted, height: 1.5),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _showStampManager,
              child: Text(_s.stampManager),
            ),
          ],
        );
      }
      // 첨부 사진 양식: 파스텔 그라데이션(보라/민트/하늘 교대) + 큰 대표 이모지
      const gradients = [
        [Color(0xFFD8C7F5), Color(0xFF9B7EDE)],
        [Color(0xFFB8F1E0), Color(0xFF3EC6A7)],
        [Color(0xFFBDE6FA), Color(0xFF4FA8E0)],
      ];
      const countryEmoji = {
        '일본': '🌸',
        'Japan': '🌸',
        '日本': '🌸',
        '스위스': '🏔️',
        'Switzerland': '🏔️',
        'スイス': '🏔️',
        '그리스': '🏛️',
        'Greece': '🏛️',
        'ギリシャ': '🏛️',
        '뉴질랜드': '🥝',
        'New Zealand': '🥝',
        'ニュージーランド': '🥝',
        '한국': '🏯',
        '대한민국': '🏯',
        'South Korea': '🏯',
        'Korea': '🏯',
        '韓国': '🏯',
        '프랑스': '🗼',
        'France': '🗼',
        'フランス': '🗼',
        '이탈리아': '🍕',
        'Italy': '🍕',
        'イタリア': '🍕',
        '스페인': '💃',
        'Spain': '💃',
        'スペイン': '💃',
        '영국': '🎡',
        'United Kingdom': '🎡',
        'イギリス': '🎡',
        '독일': '🏰',
        'Germany': '🏰',
        'ドイツ': '🏰',
        '미국': '🗽',
        'United States': '🗽',
        'USA': '🗽',
        'アメリカ': '🗽',
        '중국': '🐼',
        'China': '🐼',
        '中国': '🐼',
        '대만': '🧋',
        'Taiwan': '🧋',
        '台湾': '🧋',
        '태국': '🐘',
        'Thailand': '🐘',
        'タイ': '🐘',
        '베트남': '🍜',
        'Vietnam': '🍜',
        'ベトナム': '🍜',
        '호주': '🦘',
        'Australia': '🦘',
        'オーストラリア': '🦘',
        '캐나다': '🍁',
        'Canada': '🍁',
        'カナダ': '🍁',
        '오스트리아': '🎻',
        'Austria': '🎻',
        'オーストリア': '🎻',
        '체코': '🏰',
        'Czechia': '🏰',
        'チェコ': '🏰',
        '네덜란드': '🌷',
        'Netherlands': '🌷',
        'オランダ': '🌷',
        '포르투갈': '🚋',
        'Portugal': '🚋',
        'ポルトガル': '🚋',
        '튀르키예': '🎈',
        '터키': '🎈',
        'Turkey': '🎈',
        'Türkiye': '🎈',
        'トルコ': '🎈',
        '아이슬란드': '🌋',
        'Iceland': '🌋',
        'アイスランド': '🌋',
        '노르웨이': '🌌',
        'Norway': '🌌',
        'ノルウェー': '🌌',
        '핀란드': '🦌',
        'Finland': '🦌',
        'フィンランド': '🦌',
        '인도네시아': '🌴',
        'Indonesia': '🌴',
        'インドネシア': '🌴',
        '필리핀': '🏝️',
        'Philippines': '🏝️',
        'フィリピン': '🏝️',
        '싱가포르': '🦁',
        'Singapore': '🦁',
        'シンガポール': '🦁',
        '홍콩': '🌃',
        'Hong Kong': '🌃',
        '香港': '🌃',
        '괌': '🏖️',
        'Guam': '🏖️',
        'グアム': '🏖️',
        '하와이': '🌺',
        'Hawaii': '🌺',
        'ハワイ': '🌺',
      };
      String fmtDate(DateTime d) =>
          '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
      Widget stampCard(int i) {
        final c = shown[i];
        final photos = mapStampPhotos
            .where((p) => p.countryOf(_folderLangCode, _fs) == c)
            .toList();
        final cities = <String>[];
        for (final p in photos.where(
          (p) => p.place != null && p.place!.city.isNotEmpty,
        )) {
          final n = cityNameIn(p.place!.city, _s.lang);
          if (!cities.contains(n)) cities.add(n);
        }
        final dates =
            photos.map((p) => p.takenAt).whereType<DateTime>().toList()..sort();
        final period = dates.isEmpty
            ? ''
            : dates.first == dates.last
            ? fmtDate(dates.first)
            : '${fmtDate(dates.first)} ~ ${fmtDate(dates.last)}';
        final flag = _flagForDisplay(c);
        // 나라 대표 사진 지정값 우선, 없으면 표시 가능한 첫 사진
        final stampPhoto = representativePhotoOf(photos, _covers, _coverKeyOf);
        // 사진 영역: 우표 모드는 소인이 사진 모서리에 겹치고 좌측
        // 하단에 물결선이 걸친다. 깔끔한 스타일은 기존 배치 유지.
        Widget photoStack() {
          return Stack(
            clipBehavior: Clip.none,
            children: [
              AspectRatio(
                aspectRatio: 1.06,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(kCleanStyle ? 18 : 14),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: gradients[i % gradients.length],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: stampPhoto != null
                        ? SizedBox.expand(
                            // 태블릿 큰 카드(약 850dp×DPR)에서도
                            // 선명하게 전체화면 단계 해상도 사용
                            child: _thumbOf(stampPhoto, targetPx: 2048),
                          )
                        : Text(
                            countryEmoji[c] ?? (flag.isEmpty ? '📍' : flag),
                            style: const TextStyle(fontSize: 72),
                          ),
                  ),
                ),
              ),
              if (kCleanStyle)
                Positioned(
                  left: 16,
                  bottom: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      flag.isEmpty ? c : '$flag $c',
                      style: TextStyle(
                        color: kInk,
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                  ),
                )
              else ...[
                Positioned(
                  right: -16,
                  top: -16,
                  child: Postmark(
                    text: dates.isEmpty ? '' : fmtDate(dates.first),
                  ),
                ),
                const Positioned(
                  left: -18,
                  bottom: 26,
                  child: PostmarkWaves(),
                ),
              ],
            ],
          );
        }

        Widget collectedChip() {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFD9EBDD),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              _s.collectedCount(
                photos.length,
                photos.where((e) => e.isVideo).length,
              ),
              style: const TextStyle(
                color: Color(0xFF4E7A5A),
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          );
        }

        Widget coverMenu() {
          return PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: kInk),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onSelected: (v) async {
              if (v == 'cover') {
                _chooseStampCover(c, photos);
              } else if (v == 'delete') {
                final key = photos.isEmpty ? '' : stampKeyOf(photos.first);
                if (key.isEmpty) return;
                if (await _confirmStampDelete(_s.stampDeleteBody(c))) {
                  _hideStamps({key});
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'cover', child: Text(_s.stampCover)),
              PopupMenuItem(value: 'delete', child: Text(_s.stampDelete)),
            ],
          );
        }

        // 우표 모드 아래쪽: 도시명 크게 + PIN PIECE 번호, 날짜 범위,
        // 국기+나라 칩과 장수 칩 (참조 이미지 양식)
        Widget stampCaption() {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 0, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        cities.isEmpty ? c : cities.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(
                        'PIN PIECE ${(i + 1).toString().padLeft(2, '0')}',
                        style: TextStyle(
                          color: kMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    coverMenu(),
                  ],
                ),
                const SizedBox(height: 3),
                Text(period, style: TextStyle(color: kMuted, fontSize: 14)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: kBorder),
                      ),
                      child: Text(
                        flag.isEmpty ? c : '$flag $c',
                        style: TextStyle(
                          color: kInk,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const Spacer(),
                    collectedChip(),
                  ],
                ),
              ],
            ),
          );
        }

        // 깔끔한 스타일 아래쪽: 기존 양식 유지
        Widget cleanCaption() {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 0, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cities.isEmpty ? c : cities.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        period,
                        style: TextStyle(color: kMuted, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
                collectedChip(),
                coverMenu(),
              ],
            ),
          );
        }

        return GestureDetector(
          onTap: () {
            selectCountry(c);
            setState(() => _viewTab = 0);
          },
          onLongPress: () => _chooseStampCover(c, photos),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: StampCard(
              padding: kCleanStyle
                  ? const EdgeInsets.fromLTRB(18, 18, 18, 8)
                  : const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  photoStack(),
                  if (kCleanStyle) cleanCaption() else stampCaption(),
                ],
              ),
            ),
          ),
        );
      }

      if (wide) {
        // 목업 구성: 왼쪽 큰 나라 스탬프, 오른쪽 폴더 미리보기
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Column(
                children: [for (var i = 0; i < shown.length; i++) stampCard(i)],
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _s.folderPreview,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  folderTab(),
                ],
              ),
            ),
          ],
        );
      }
      return Column(
        children: [for (var i = 0; i < shown.length; i++) stampCard(i)],
      );
    }

    // 상단 나라 칩
    Widget countryChip(String? c) {
      final selected = _selectedCountry == c;
      return Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => selectCountry(c),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              gradient: selected ? kBlueGradient : null,
              color: selected ? null : kCard,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? Colors.transparent : kBorder,
              ),
            ),
            child: Text(
              c == null ? _s.all : '${_flagForDisplay(c)} $c',
              style: TextStyle(
                color: selected ? Colors.white : kInk,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ),
        ),
      );
    }

    final tabs = [_s.mapAlbum, _s.folderPreview, _s.countryStamps];

    return [
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          countryChip(null),
          for (final c in realCountries) countryChip(c),
        ],
      ),
      const SizedBox(height: 14),
      Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: kBorder),
          ),
          child: DropdownButton<String>(
            value: _sortMode,
            underline: const SizedBox.shrink(),
            dropdownColor: kCard,
            items: [
              DropdownMenuItem(value: 'date', child: Text(_s.sortByDate)),
              DropdownMenuItem(value: 'country', child: Text(_s.sortByCountry)),
              DropdownMenuItem(value: 'city', child: Text(_s.sortByCity)),
            ],
            onChanged: (v) => setState(() => _sortMode = v ?? 'date'),
          ),
        ),
      ),
      if (!wide) const SizedBox(height: 18),
      if (!wide)
        Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _viewTab = i),
                  child: Column(
                    children: [
                      Text(
                        tabs[i],
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _viewTab == i ? kBlueSky : kMuted,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        height: 4,
                        color: _viewTab == i ? kBlueSky : kBorder,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      const SizedBox(height: 20),
      switch (_viewTab) {
        1 => folderTab(),
        2 => stampTab(),
        _ => mapTab(),
      },
      const SizedBox(height: 20),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kBorder),
        ),
        child: Row(
          children: [
            Icon(Icons.route_outlined, size: 20, color: kBlueSky),
            const SizedBox(width: 10),
            Text(
              _s.showRoute,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            const Spacer(),
            Switch(
              value: _showRoute,
              activeTrackColor: kTeal,
              onChanged: (v) {
                setState(() => _showRoute = v);
                _saveSettings();
              },
            ),
          ],
        ),
      ),
      if (_showRoute) ...[
        _sectionTitle(_s.resultPreview),
        ..._tripCards(
          grouped,
          _selectedCountry == null
              ? countries
              : countries.where((c) => c == _selectedCountry).toList(),
        ),
      ],
    ];
  }

  /// 정리모드: 사진 고르기 + 폴더 구성만 (지도 없음)
  /// 목업 빈 상태: 폴더·핀·퍼즐 일러스트 + 문구
  Widget _emptyIllustration() {
    return Column(
      children: [
        SizedBox(
          height: 118,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 108,
                top: 6,
                child: Icon(Icons.location_on, size: 26, color: kBlueSky),
              ),
              Positioned(
                right: 104,
                top: 34,
                child: Icon(Icons.location_on, size: 22, color: kCoral),
              ),
              Positioned(
                left: 118,
                bottom: 8,
                child: Icon(
                  Icons.extension,
                  size: 30,
                  color: Color(0xFF9B7EDE),
                ),
              ),
              Positioned(
                right: 114,
                bottom: 4,
                child: Icon(Icons.extension, size: 28, color: kBlueSky),
              ),
              Icon(Icons.folder, size: 84, color: kSkin.accentDeep),
              Positioned(
                right: 128,
                top: 0,
                child: Icon(Icons.photo, size: 30, color: kMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _s.emptyTitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        SizedBox(height: 6),
        Text(
          _s.emptyHint,
          textAlign: TextAlign.center,
          style: TextStyle(color: kMuted, height: 1.5),
        ),
      ],
    );
  }

  List<Widget> _organizeModeBody(
    Map<String, Map<String, Map<String, List<PhotoItem>>>> grouped,
    List<String> countries,
    int recommendCount,
  ) {
    // 01. 사진 가져오기 (사진 없을 때)
    if (_photos.isEmpty) {
      return [
        _pickCard(),
        const SizedBox(height: 40),
        _emptyIllustration(),
        const SizedBox(height: 24),
      ];
    }
    // 02. 폴더 규칙 설정 (사진 있을 때)
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              '${_isSample ? '${_s.sample} ' : ''}${_visiblePhotos.length}'
              ' · ${countries.where((c) => c != _fs.noLocation).length} ${_s.countriesUnit}'
              '${recommendCount > 0 ? ' · ${_s.recommended} $recommendCount' : ''}'
              '${_domesticExcluded > 0 ? ' · ${_s.domesticExcluded(_domesticExcluded)}' : ''}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
          TextButton.icon(
            onPressed: _busy ? null : _pickAlbums,
            icon: const Icon(Icons.photo_album_outlined, size: 18),
            label: Text(_s.pickAlbums),
          ),
          TextButton.icon(
            onPressed: _busy ? null : _pickPhotos,
            icon: const Icon(Icons.photo_library_outlined, size: 18),
            label: Text(_s.pickPhotos),
          ),
        ],
      ),
      const SizedBox(height: 6),
      _nameBuilderCard(),
      const SizedBox(height: 12),
      _folderTreePreview(),
      _sectionTitle(_s.resultPreview),
      ..._tripCards(grouped, countries),
      _sectionTitle(_s.photoList),
      ..._photoSections(grouped, countries),
    ];
  }

  /// 여행모드: 기간 + 폴더 이름(직접/틀)
  List<Widget> _travelModeBodyLeft() {
    final templates = [
      ('custom', _s.travelCustomName),
      ('dateFlagCountry', '${_s.partDate}_${_s.partFlag}_${_s.partCountry}'),
      ('dateCountry', '${_s.partDate}_${_s.partCountry}'),
      ('flagCountryCity', '${_s.partFlag}_${_s.partCountry}_${_s.partCity}'),
    ];
    return [
      Text(_s.travelModePageHint, style: TextStyle(color: kMuted, height: 1.5)),
      const SizedBox(height: 16),
      _travelModeCard(),
      _sectionTitle(_s.travelTemplate),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (value, label) in templates)
            ChoiceChip(
              label: Text(label),
              selected: _travelNameTemplate == value,
              onSelected: (_) {
                setState(() => _travelNameTemplate = value);
                _saveSettings();
              },
            ),
        ],
      ),
      SizedBox(height: 12),
      Text(_examplePath, style: TextStyle(color: kMuted, fontSize: 13)),
    ];
  }

  List<Widget> _travelModeBody() {
    final matching = _visiblePhotos.where(_inTravelPeriod).toList();
    return [
      ..._travelModeBodyLeft(),
      if (_travelPeriod != null && matching.isNotEmpty) ...[
        _sectionTitle(_s.travelModeCount(matching.length)),
        _photoGrid(matching),
      ],
    ];
  }

  /// 넓은 화면(태블릿/폴드/듀오) 상단 헤더: 로고 + 가운데 탭 + 우상단 캡슐
  PreferredSizeWidget _wideHeader() {
    final tabs = [_s.mapAlbum, _s.folderPreview, _s.countryStamps];
    return PreferredSize(
      preferredSize: const Size.fromHeight(68),
      child: Container(
        decoration: BoxDecoration(
          color: kCard,
          border: Border(bottom: BorderSide(color: kBorder)),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset('assets/logo.png', width: 38, height: 38),
                ),
                const SizedBox(width: 10),
                Text(
                  'PinPiece',
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: kInk,
                  ),
                ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < tabs.length; i++)
                          InkWell(
                            onTap: () => setState(() {
                              _appMode = AppMode.view;
                              _viewTab = i;
                            }),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    tabs[i],
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight:
                                          _appMode == AppMode.view &&
                                              _viewTab == i
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                      color:
                                          _appMode == AppMode.view &&
                                              _viewTab == i
                                          ? kInk
                                          : kMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Container(
                                    height: 3,
                                    width: 44,
                                    color:
                                        _appMode == AppMode.view &&
                                            _viewTab == i
                                        ? kSkin.accent
                                        : Colors.transparent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: kCard,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: kBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _modeSwitch(),
                      IconButton(
                        icon: const Icon(Icons.settings_outlined),
                        onPressed: _showSettings,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 넓은 화면 정리모드: 왼쪽 사진 넣기/폴더 구성, 오른쪽 빈 상태/결과
  Widget _wideOrganizeBody(
    Map<String, Map<String, Map<String, List<PhotoItem>>>> grouped,
    List<String> countries,
    int recommendCount,
  ) {
    if (_photos.isEmpty) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 4,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 10, 20),
              children: [
                _pickCard(),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    color: kCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kBorder),
                  ),
                  child: Text(
                    _s.noPhotosSelectedYet,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kMuted),
                  ),
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            flex: 6,
            child: Center(
              child: SingleChildScrollView(child: _emptyIllustration()),
            ),
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 4,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 10, 24),
            children: [
              Text(
                _s.folderComposition,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${_isSample ? '${_s.sample} ' : ''}${_countLabel(_visiblePhotos)}'
                ' · ${countries.where((c) => c != _fs.noLocation).length} ${_s.countriesUnit}'
                '${recommendCount > 0 ? ' · ${_s.recommended} $recommendCount' : ''}'
                '${_domesticExcluded > 0 ? ' · ${_s.domesticExcluded(_domesticExcluded)}' : ''}',
                style: TextStyle(color: kMuted, fontSize: 13),
              ),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: _busy ? null : _pickAlbums,
                    icon: const Icon(Icons.photo_album_outlined, size: 18),
                    label: Text(_s.pickAlbums),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _pickPhotos,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(_s.pickPhotos),
                  ),
                ],
              ),
              _nameBuilderCard(),
              const SizedBox(height: 12),
              _folderTreePreview(),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 6,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 20, 24),
            children: [
              Text(
                _s.resultPreview,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              ..._tripCards(grouped, countries),
              _sectionTitle(_s.photoList),
              ..._photoSections(grouped, countries),
            ],
          ),
        ),
      ],
    );
  }

  /// 넓은 화면 여행모드: 왼쪽 설정, 오른쪽 해당 기간 사진
  Widget _wideTravelBody() {
    final matching = _visiblePhotos.where(_inTravelPeriod).toList();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 4,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 10, 24),
            children: _travelModeBodyLeft(),
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 6,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 20, 24),
            children: [
              if (_travelPeriod != null && matching.isNotEmpty) ...[
                _sectionTitle(_s.travelModeCount(matching.length)),
                _photoGrid(matching),
              ] else
                Center(child: _emptyIllustration()),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _grouped;
    final countries = grouped.keys.toList();
    final viewGrouped = _viewGrouped;
    final viewCountries = viewGrouped.keys.toList();
    final recommendCount = _visiblePhotos
        .where((p) => p.recommended != null)
        .length;
    final reason = _organizeBlockReason;

    // 지도 데이터 (뷰모드)
    final visitedIso = <String>{};
    final pins = <MapPin>[];
    final countryLabels = <MapPin>[];
    final cityLabels = <MapPin>[];
    final seenCity = <String>{};
    final countryCoords = <String, List<PhotoItem>>{};
    for (final p in stampVisiblePhotos(_viewPhotos, _hiddenStamps)
        .where((p) => p.place != null)) {
      countryCoords.putIfAbsent(p.place!.country, () => []).add(p);
      final iso = kCountryIso[p.place!.country];
      if (iso != null) visitedIso.add(iso);
      // 영토 사진은 본국도 방문한 나라로 칠한다 (괌 → 미국).
      final sovereignIso = kCountryIso[sovereignCountry(p.place!.country)];
      if (sovereignIso != null) visitedIso.add(sovereignIso);
      final key = '${p.place!.country}/${p.place!.city}';
      if (seenCity.add(key)) {
        pins.add(MapPin(p.place!.lat, p.place!.lng, p.place!.city));
        cityLabels.add(
          MapPin(
            p.place!.lat,
            p.place!.lng,
            cityNameIn(p.place!.city, _s.lang),
            priority: 3,
          ),
        );
      }
    }
    countryCoords.forEach((country, list) {
      final lat =
          list.map((p) => p.place!.lat).reduce((a, b) => a + b) / list.length;
      final lng =
          list.map((p) => p.place!.lng).reduce((a, b) => a + b) / list.length;
      countryLabels.add(
        MapPin(lat, lng, countryNameIn(country, _s.lang), priority: 3),
      );
    });
    // 방문 여부와 상관없이 주요 나라·도시명을 앱 언어로 옅게 깐다.
    const majorCountries = {
      '한국',
      '일본',
      '중국',
      '미국',
      '캐나다',
      '멕시코',
      '브라질',
      '영국',
      '프랑스',
      '독일',
      '이탈리아',
      '스페인',
      '러시아',
      '인도',
      '호주',
      '뉴질랜드',
      '태국',
      '베트남',
      '인도네시아',
      '튀르키예',
      '이집트',
      '남아프리카공화국',
      '아르헨티나',
      '칠레',
      '페루',
      '몽골',
      '스위스',
      '그리스',
      '네덜란드',
      '스웨덴',
      '노르웨이',
      '핀란드',
      '폴란드',
    };
    final seenCountryLabel = {for (final l in countryLabels) l.label};
    final firstCityOf = <String, CityInfo>{};
    final cityCountOf = <String, int>{};
    for (final c in kCities) {
      firstCityOf.putIfAbsent(c.country, () => c);
      cityCountOf[c.country] = (cityCountOf[c.country] ?? 0) + 1;
    }
    firstCityOf.forEach((country, city) {
      final label = countryNameIn(country, _s.lang);
      if (seenCountryLabel.contains(label)) return;
      countryLabels.add(
        MapPin(
          city.lat,
          city.lng,
          label,
          priority: majorCountries.contains(country)
              ? 2
              : ((cityCountOf[country] ?? 0) >= 3 ? 1 : 0),
        ),
      );
    });
    final perCountryShown = <String, int>{};
    for (final c in kCities) {
      final shown = perCountryShown[c.country] ?? 0;
      if (shown >= 2) continue;
      perCountryShown[c.country] = shown + 1;
      final key = '${c.country}/${c.city}';
      if (seenCity.contains(key)) continue;
      cityLabels.add(
        MapPin(
          c.lat,
          c.lng,
          cityNameIn(c.city, _s.lang),
          priority: majorCountries.contains(c.country) ? 2 : 1,
        ),
      );
    }

    final wide = MediaQuery.sizeOf(context).width >= 700;
    return Scaffold(
      appBar: wide
          ? _wideHeader()
          : AppBar(
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/logo.png',
                      width: 36,
                      height: 36,
                    ),
                  ),
                  SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'PinPiece',
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                          color: kInk,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                _modeSwitch(),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: _showSettings,
                ),
              ],
            ),
      bottomNavigationBar: _appMode != AppMode.organize
          ? (wide ? null : _bottomIconBar())
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (reason != null && _photos.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(bottom: 6),
                        child: Text(
                          reason,
                          style: TextStyle(color: kMuted, fontSize: 13),
                        ),
                      ),
                    if (_organizing)
                      Row(
                        children: [
                          Expanded(
                            child: _gradientButton(
                              onPressed: null,
                              icon: Icons.auto_awesome,
                              label:
                                  '${_s.sorting} $_organizeDone/$_organizeTotal',
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: _organizeCancelRequested
                                ? null
                                : () => setState(
                                    () => _organizeCancelRequested = true,
                                  ),
                            icon: Icon(Icons.close),
                            label: Text(_s.cancel),
                            style: OutlinedButton.styleFrom(
                              minimumSize: Size(0, 54),
                              foregroundColor: kInk,
                              side: BorderSide(color: kBorder),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ],
                      )
                    else if (_organizeDoneForCurrentTargets)
                      // 정리 완료: 선택·미리보기가 바뀌기 전까지 비활성.
                      GradientActionButton(
                        onPressed: null,
                        icon: Icons.check_circle_outline,
                        label: '${_s.doneTitle} (${_targets.length})',
                      )
                    else
                      _gradientButton(
                        onPressed: (_busy || _targets.isEmpty) ? null : _organize,
                        icon: Icons.auto_awesome,
                        label:
                            '${_s.organize}${_targets.isNotEmpty ? ' (${_targets.length})' : ''}',
                      ),
                  ],
                ),
              ),
            ),
      body: Stack(
        children: [
          if (wide && _appMode == AppMode.organize)
            _wideOrganizeBody(grouped, countries, recommendCount)
          else if (wide && _appMode == AppMode.travel)
            _wideTravelBody()
          else
            ListView(
              padding: EdgeInsets.fromLTRB(
                wide ? 24 : 16,
                8,
                wide ? 24 : 16,
                32,
              ),
              children: switch (_appMode) {
                AppMode.view => _viewModeBody(
                  viewGrouped,
                  viewCountries,
                  visitedIso,
                  pins,
                  cityLabels,
                  countryLabels,
                ),
                AppMode.organize => _organizeModeBody(
                  grouped,
                  countries,
                  recommendCount,
                ),
                AppMode.travel => _travelModeBody(),
              },
            ),
          if (_busy)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 3, color: kTeal),
            ),
        ],
      ),
    );
  }

  String _flagForDisplay(String displayCountry) {
    for (final e in kCountryIso.entries) {
      if (countryNameIn(e.key, _folderLangCode) == displayCountry) {
        return flagEmoji(e.key);
      }
    }
    return '';
  }
}

/// 앨범 고르기: 표지 + 사진 수, 다중 선택, 핀치/슬라이더로 크기 조절
class AlbumPickerPage extends StatefulWidget {
  final List<Map<String, dynamic>> albums;
  final Set<String> initialSelected;
  final AppStrings strings;

  /// SAF 지정 폴더 트리 URI (정리된 앨범 판정용, R-5).
  final String? destTreeUri;
  const AlbumPickerPage({
    super.key,
    required this.albums,
    required this.initialSelected,
    required this.strings,
    this.destTreeUri,
  });

  @override
  State<AlbumPickerPage> createState() => _AlbumPickerPageState();
}

class _AlbumPickerPageState extends State<AlbumPickerPage> {
  late final Set<String> _selected = visibleAlbumSelection(
    widget.initialSelected,
    widget.albums,
  );
  int _columns = 3;

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final hasOrganized = widget.albums.any(
      (a) => isOrganizedAlbum(
        name: a['name']?.toString() ?? '',
        relativePath: a['relativePath']?.toString() ?? '',
        destTreeUri: widget.destTreeUri,
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.pickAlbums)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _selected.isEmpty
                ? null
                : () => Navigator.pop(context, _selected.toList()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: Text(s.albumsSelected(_selected.length)),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Row(
              children: [
                Icon(Icons.grid_view, size: 18, color: kMuted),
                Expanded(
                  child: Slider(
                    value: (6 - _columns).toDouble(),
                    min: 1,
                    max: 4,
                    divisions: 3,
                    onChanged: (v) => setState(() => _columns = 6 - v.round()),
                  ),
                ),
                Icon(Icons.grid_on, size: 18, color: kMuted),
              ],
            ),
          ),
          if (hasOrganized)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Row(
                children: [
                  Container(
                    key: const ValueKey('organized-album-legend-swatch'),
                    width: 18,
                    height: 14,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: kSkin.accentDeep, width: 2.5),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    s.organizedAlbumLegend,
                    style: TextStyle(color: kMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          Expanded(
            // 핀치 제스처가 탭/스크롤을 가로채 앨범 선택이 안 되던 문제 수정.
            // 크기 조절은 위 슬라이더로 한다.
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 셀 비율을 고정하면 열이 늘 때 고정 높이인 이름·개수 글자가
                // 표지 높이를 갉아먹어 표지가 납작해진다 (0.5.39).
                // 실제 셀 너비를 재서 표지는 정사각형, 글자는 고정 높이로 둔다.
                final textScale =
                    MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
                final nameHeight = 20.0 * textScale;
                final countHeight = 16.0 * textScale;
                final textHeight = 5 + nameHeight + countHeight;
                final cellWidth =
                    (constraints.maxWidth - 32 - 10 * (_columns - 1)) /
                    _columns;
                final badgeRadius = (cellWidth * 0.13).clamp(9.0, 13.0);
                return GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: _columns,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: cellWidth / (cellWidth + textHeight),
                  ),
                  itemCount: widget.albums.length,
                  itemBuilder: (_, i) {
                    final a = widget.albums[i];
                    final id = a['id'].toString();
                    final selected = _selected.contains(id);
                    final organized = isOrganizedAlbum(
                      name: a['name']?.toString() ?? '',
                      relativePath: a['relativePath']?.toString() ?? '',
                      destTreeUri: widget.destTreeUri,
                    );
                    return Semantics(
                      button: true,
                      selected: selected,
                      label:
                          '${a['name']?.toString() ?? ''}, ${a['count']}'
                          '${organized ? ', ${s.organizedAlbum}' : ''}',
                      child: GestureDetector(
                        onTap: () => setState(() {
                          selected ? _selected.remove(id) : _selected.add(id);
                        }),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: _AlbumCover(
                                    coverUri: a['coverUri']?.toString() ?? '',
                                  ),
                                ),
                                if (organized || selected)
                                  Container(
                                    key: organized
                                        ? ValueKey('organized-album-border-$id')
                                        : null,
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? kTeal.withValues(alpha: 0.25)
                                          : null,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: kSkin.accentDeep,
                                        width: selected ? 4 : 2.5,
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: CircleAvatar(
                                    radius: badgeRadius,
                                    backgroundColor: selected
                                        ? kTealDark
                                        : kMuted,
                                    child: Icon(
                                      Icons.check,
                                      size: badgeRadius * 1.2,
                                      color: selected
                                          ? Colors.white
                                          : Colors.white38,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),
                          SizedBox(
                            height: nameHeight,
                            child: Text(
                              a['name']?.toString() ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          SizedBox(
                            height: countHeight,
                            child: Text(
                              (a['videoCount'] as num? ?? 0) > 0
                                  ? '${a['count']} · ${s.videoCount((a['videoCount'] as num).toInt())}'
                                  : '${a['count']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: kMuted, fontSize: 12),
                            ),
                          ),
                        ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 해상도 단계별 사진 표시 위젯.
/// 원본 파일 경로가 있으면 그 파일을 목표 해상도로 디코딩하고,
/// SAF uri만 있으면 네이티브에서 목표 해상도 썸네일을 받아온다.
/// 고해상도가 도착하기 전에는 작은 썸네일을 먼저 보여준다.
class _PhotoImage extends StatefulWidget {
  final PhotoItem photo;
  final int targetPx;
  final BoxFit fit;
  const _PhotoImage({
    required this.photo,
    required this.targetPx,
    this.fit = BoxFit.cover,
  });

  @override
  State<_PhotoImage> createState() => _PhotoImageState();
}

class _PhotoImageState extends State<_PhotoImage> {
  int _retries = 0;

  @override
  void initState() {
    super.initState();
    _ensure();
  }

  @override
  void didUpdateWidget(_PhotoImage old) {
    super.didUpdateWidget(old);
    if (old.photo != widget.photo || old.targetPx != widget.targetPx) _ensure();
  }

  void _ensure() {
    final p = widget.photo;
    // 사진 원본 파일은 디코딩 단계에서 축소. 영상은 프레임 썸네일이 필요.
    if (p.path.isNotEmpty && !p.isVideo) return;
    if (widget.targetPx <= 480 && p.thumbPath != null) return;
    if (p.sizedThumbs.containsKey(widget.targetPx)) return;
    if (p.uri.isEmpty && p.path.isEmpty) return;
    _saf
        .invokeMethod<String>('thumbnail', {
          if (p.uri.isNotEmpty) 'uri': p.uri,
          if (p.uri.isEmpty && p.path.isNotEmpty) 'path': p.path,
          'size': widget.targetPx,
        })
        .then((path) {
          if (path != null) {
            p.sizedThumbs[widget.targetPx] = path;
            if (mounted) setState(() {});
          } else if (_retries < 2) {
            // 고해상도 생성이 실패하면 작은 썸네일이 늘어난 채로 남으므로
            // 잠시 뒤 다시 요청한다 (일시적 디코딩/IO 실패 대응).
            _retries++;
            Future<void>.delayed(const Duration(seconds: 2), () {
              if (mounted) _ensure();
            });
          }
        })
        .catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photo;
    // 목표 해상도 파일 > 그보다 큰 단계 > 기본 썸네일 > 원본 경로 순으로 선택
    String? file = p.sizedThumbs[widget.targetPx];
    if (file == null && p.sizedThumbs.isNotEmpty) {
      final bigger = p.sizedThumbs.keys.where((k) => k > widget.targetPx);
      if (bigger.isNotEmpty) file = p.sizedThumbs[bigger.first];
    }
    // 영상 원본 파일은 이미지로 못 그리므로 프레임 썸네일만 쓴다
    file ??= (p.path.isNotEmpty && !p.isVideo) ? p.path : p.thumbPath;
    if (file == null) {
      return Container(
        color: p.sampleColor,
        child: Icon(p.sampleIcon, size: 72, color: Colors.white),
      );
    }
    return Image.file(
      File(file),
      fit: widget.fit,
      cacheWidth: widget.targetPx,
      // 기본값(low)은 큰 사진을 카드 크기로 줄일 때 계단·흐림이 생긴다
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => Container(color: p.sampleColor),
    );
  }
}

class _AlbumCover extends StatefulWidget {
  final String coverUri;
  const _AlbumCover({required this.coverUri});

  @override
  State<_AlbumCover> createState() => _AlbumCoverState();
}

class _AlbumCoverState extends State<_AlbumCover> {
  String? _path;

  @override
  void initState() {
    super.initState();
    _saf
        .invokeMethod<String>('thumbnail', {
          'uri': widget.coverUri,
          'size': 900,
        })
        .then((p) {
          if (mounted) setState(() => _path = p);
        })
        .catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    if (_path == null) {
      return Container(
        color: kMint,
        child: Icon(Icons.photo_album_outlined, color: kTeal, size: 36),
      );
    }
    return Image.file(
      File(_path!),
      fit: BoxFit.cover,
      cacheWidth: 900,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, __, ___) => Container(color: kMint),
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
    final q = _query.toLowerCase();
    final filtered = _query.isEmpty
        ? kCities
        : kCities
              .where(
                (c) =>
                    c.city.toLowerCase().contains(q) ||
                    c.country.toLowerCase().contains(q) ||
                    cityNameIn(c.city, 'en').toLowerCase().contains(q) ||
                    cityNameIn(c.city, 'ja').toLowerCase().contains(q) ||
                    cityNameIn(c.city, s.lang).toLowerCase().contains(q) ||
                    countryNameIn(c.country, 'en').toLowerCase().contains(q) ||
                    countryNameIn(c.country, 'ja').toLowerCase().contains(q) ||
                    countryNameIn(c.country, s.lang).toLowerCase().contains(q),
              )
              .toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      builder: (ctx, controller) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              photo.name,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: 4),
            Text(
              photo.place != null
                  ? '${countryNameIn(photo.place!.country, s.lang)} ${cityNameIn(photo.place!.city, s.lang)}'
                  : s.noLocation,
              style: TextStyle(color: kMuted),
            ),
            if (photo.borderNeedsReview) ...[
              const SizedBox(height: 6),
              Text(
                '${s.needsReview}: ${photo.borderOtherPlace != null ? s.borderReviewNote('${countryNameIn(photo.borderOtherPlace!.country, s.lang)} ${cityNameIn(photo.borderOtherPlace!.city, s.lang)}') : s.farCityNote((photo.distanceKm ?? 0).round())}',
                style: TextStyle(color: kCoral, fontSize: 13),
              ),
            ],
            if (photo.recommended != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, photo.recommended),
                icon: const Icon(Icons.auto_awesome),
                label: Text(
                  '${s.applyRecommendation}: ${countryNameIn(photo.recommended!.country, s.lang)} ${cityNameIn(photo.recommended!.city, s.lang)}'
                  '${photo.recommendReason != null ? ' (${recommendReasonLabel(photo.recommendReason!, s)})' : ''}',
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              s.choosePlace,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            TextField(
              decoration: InputDecoration(
                hintText: s.searchCity,
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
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
                    leading: Text(flagEmoji(c.country)),
                    title: Text(
                      '${cityNameIn(c.city, s.lang)} · ${countryNameIn(c.country, s.lang)}',
                    ),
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
  final Widget thumb;
  const _PhotoTile({
    required this.photo,
    required this.strings,
    this.folderLangCode = 'ko',
    required this.onTap,
    this.onLongPress,
    this.isCover = false,
    required this.thumb,
  });

  @override
  Widget build(BuildContext context) {
    final label = photo.place != null
        ? '${photo.tripEdge != null ? '${photo.tripEdge == TripEdgeKind.departure ? strings.departureDay : strings.returnDay} · ' : ''}${photo.borderNeedsReview
              ? '${strings.needsReview} · '
              : photo.inferredPlace
              ? '${photo.inferenceConfidence == InferenceConfidence.low ? strings.inferredLow : strings.inferred} · '
              : ''}${flagEmoji(photo.place!.country)} ${cityNameIn(photo.place!.city, folderLangCode)}'
        : photo.recommended != null
        ? '${strings.recommended}: ${cityNameIn(photo.recommended!.city, folderLangCode)}'
        : strings.noLocation;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            thumb,
            if (isCover)
              const Positioned(
                top: 8,
                left: 8,
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: kAmber,
                  child: Icon(Icons.star, size: 16, color: Colors.white),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                color: Colors.black.withValues(alpha: 0.42),
                child: Text(
                  label,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 전체화면 사진 뷰어: 스와이프로 넘기고, 핀치로 확대.
/// 위치 변경·표지 지정은 상단 버튼으로.
class _PhotoViewerPage extends StatefulWidget {
  final List<PhotoItem> photos;
  final int initialIndex;
  final AppStrings strings;
  final String folderLangCode;
  final Widget Function(PhotoItem) thumbOf;
  final Future<void> Function(PhotoItem) onPlace;
  final Future<void> Function(PhotoItem) onCover;
  const _PhotoViewerPage({
    required this.photos,
    required this.initialIndex,
    required this.strings,
    required this.folderLangCode,
    required this.thumbOf,
    required this.onPlace,
    required this.onCover,
  });

  @override
  State<_PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<_PhotoViewerPage> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photos[_index];
    final place = photo.place == null
        ? widget.strings.noLocation
        : '${flagEmoji(photo.place!.country)} '
              '${countryNameIn(photo.place!.country, widget.folderLangCode)} · '
              '${cityNameIn(photo.place!.city, widget.folderLangCode)}';
    final date = photo.takenAt == null
        ? ''
        : '${photo.takenAt!.year}.${photo.takenAt!.month}.${photo.takenAt!.day}';
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.photos.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) {
              final p = widget.photos[i];
              return Stack(
                fit: StackFit.expand,
                children: [
                  InteractiveViewer(
                    minScale: 1,
                    maxScale: 5,
                    child: Center(
                      child: SizedBox.expand(
                        child: _PhotoImage(
                          photo: p,
                          targetPx: 2048,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                  if (p.isVideo)
                    Center(
                      child: GestureDetector(
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final ok = await _saf
                              .invokeMethod<bool>('openMedia', {
                                if (p.uri.isNotEmpty) 'uri': p.uri,
                                if (p.uri.isEmpty && p.path.isNotEmpty)
                                  'path': p.path,
                                'name': p.name,
                              });
                          if (ok != true && mounted) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(widget.strings.videoOpenFailed),
                              ),
                            );
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow,
                            color: Colors.white,
                            size: 44,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          SafeArea(
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text(
                    '${_index + 1} / ${widget.photos.length}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.place_outlined, color: Colors.white),
                  tooltip: widget.strings.choosePlace,
                  onPressed: () async {
                    await widget.onPlace(photo);
                    if (mounted) setState(() {});
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.star_outline, color: Colors.white),
                  tooltip: widget.strings.setCover,
                  onPressed: () async {
                    await widget.onCover(photo);
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Text(
                  date.isEmpty ? place : '$place · $date',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 개발자 모드: 원본 폴더 vs 정리된 폴더 비교, 누락 파일 원인 분석.
/// 설정 > 개발자 메뉴 안에 숨겨져 있다.
class _DevComparePage extends StatefulWidget {
  const _DevComparePage();

  @override
  State<_DevComparePage> createState() => _DevComparePageState();
}

class _DevComparePageState extends State<_DevComparePage> {
  Map<String, dynamic>? _source;
  Map<String, dynamic>? _dest;
  bool _busy = false;
  String _status = '';
  String _report = '';
  List<(String, String)> _missing = []; // (파일, 원인)

  Future<void> _pick(bool isSource) async {
    final picked = await _saf.invokeMapMethod<String, dynamic>('pickAnyFolder');
    if (picked == null) return;
    setState(() {
      if (isSource) {
        _source = picked;
      } else {
        _dest = picked;
      }
      _report = '';
      _missing = [];
    });
  }

  Future<List<Map<String, dynamic>>> _listAll(String treeUri) async {
    final raw = await _saf.invokeListMethod<dynamic>('listAllFiles', {
      'treeUri': treeUri,
    });
    return (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> _compare() async {
    if (_source == null || _dest == null) return;
    setState(() {
      _busy = true;
      _status = '폴더 읽는 중…';
      _report = '';
      _missing = [];
    });
    try {
      final sourceFiles = await _listAll(_source!['treeUri'] as String);
      final destFiles = await _listAll(_dest!['treeUri'] as String);
      // 정리 폴더: 이름+크기 멀티셋, 이름 멀티셋
      final destByNameSize = <String, int>{};
      final destByName = <String, int>{};
      for (final f in destFiles) {
        final name = (f['name'] as String).toLowerCase();
        final size = (f['size'] as num?)?.toInt() ?? -1;
        destByNameSize['$name|$size'] =
            (destByNameSize['$name|$size'] ?? 0) + 1;
        destByName[name] = (destByName[name] ?? 0) + 1;
      }
      // 원본 중복 파일명 카운트
      final sourceNameCount = <String, int>{};
      for (final f in sourceFiles) {
        final name = (f['name'] as String).toLowerCase();
        sourceNameCount[name] = (sourceNameCount[name] ?? 0) + 1;
      }
      final missingFiles = <Map<String, dynamic>>[];
      var matched = 0;
      for (final f in sourceFiles) {
        final name = (f['name'] as String).toLowerCase();
        final size = (f['size'] as num?)?.toInt() ?? -1;
        final key = '$name|$size';
        if ((destByNameSize[key] ?? 0) > 0) {
          destByNameSize[key] = destByNameSize[key]! - 1;
          destByName[name] = (destByName[name] ?? 1) - 1;
          matched++;
        } else if ((destByName[name] ?? 0) > 0) {
          // 이름은 있는데 크기가 다름 (이름 충돌로 (1) 붙었거나 다른 파일)
          destByName[name] = destByName[name]! - 1;
          matched++;
        } else {
          missingFiles.add(f);
        }
      }
      setState(() => _status = '누락 ${missingFiles.length}개 원인 분석 중…');
      final results = <(String, String)>[];
      final reasonCounts = <String, int>{};
      const imageExts = [
        '.jpg',
        '.jpeg',
        '.png',
        '.heic',
        '.heif',
        '.webp',
        '.gif',
        '.bmp',
        '.tif',
        '.tiff',
        '.dng',
        '.avif',
      ];
      final analyzeCap = 300;
      for (var i = 0; i < missingFiles.length; i++) {
        final f = missingFiles[i];
        final name = f['name'] as String;
        final rel = f['relPath'] as String? ?? name;
        final lower = name.toLowerCase();
        final isVideo = isVideoName(name);
        final isImage = imageExts.any(lower.endsWith);
        String reason;
        if (!isVideo && !isImage) {
          reason = '지원하지 않는 확장자';
        } else if ((sourceNameCount[lower] ?? 0) > 1) {
          reason = '중복 파일명 (원본에 ${sourceNameCount[lower]}개, 일부만 정리됨)';
        } else if (i >= analyzeCap) {
          reason = '분석 상한 초과 (개별 확인 필요)';
        } else {
          double? lat;
          double? lng;
          String? date;
          try {
            final meta = await _saf.invokeMapMethod<String, dynamic>(
              'readExif',
              {'uri': f['uri'] as String, 'isVideo': isVideo},
            );
            lat = (meta?['lat'] as num?)?.toDouble();
            lng = (meta?['lng'] as num?)?.toDouble();
            date = meta?['date'] as String?;
          } catch (_) {}
          final fileDate = _dateFromFilename(name);
          final dateLabel = date ?? fileDate?.toIso8601String();
          if (lat == null || lng == null) {
            reason =
                '위치 없음 (GPS 없음, 촬영시간 ${dateLabel ?? '없음'}) — 추정 분류 안 되면 제외됨';
          } else {
            final near = nearestCity(lat, lng);
            if (sameSovereignCountry(near.city.country, homeCountry)) {
              reason =
                  '국내 사진 제외 가능 (${near.city.city}, ${dateLabel ?? '날짜 없음'})';
            } else {
              reason =
                  'GPS 있음 (${near.city.country} ${near.city.city}, ${dateLabel ?? '날짜 없음'}) — 기간 제외 또는 복사 실패 추정';
            }
          }
        }
        final bucket = reason.split(' (').first.split(' —').first;
        reasonCounts[bucket] = (reasonCounts[bucket] ?? 0) + 1;
        results.add((rel, reason));
      }
      final buf = StringBuffer()
        ..writeln('[PinPiece 폴더 비교 분석]')
        ..writeln('원본 폴더: ${_source!['name']} (${sourceFiles.length}개)')
        ..writeln('정리 폴더: ${_dest!['name']} (${destFiles.length}개)')
        ..writeln('일치: $matched개 / 누락: ${missingFiles.length}개')
        ..writeln('')
        ..writeln('원인 요약:');
      reasonCounts.forEach((k, v) => buf.writeln('- $k: $v개'));
      buf.writeln('');
      buf.writeln('누락 파일 목록:');
      for (final r in results) {
        buf.writeln('- ${r.$1} | ${r.$2}');
      }
      if (!mounted) return;
      setState(() {
        _missing = results;
        _report = buf.toString();
        _status = '완료: 누락 ${results.length}개';
      });
    } catch (e) {
      if (mounted) setState(() => _status = '실패: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget folderRow(String label, Map<String, dynamic>? folder, bool src) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.folder_outlined),
        title: Text(label),
        subtitle: Text(folder?['name'] as String? ?? '지정 안 됨'),
        trailing: OutlinedButton(
          onPressed: _busy ? null : () => _pick(src),
          child: const Text('고르기'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('개발자 모드 · 폴더 비교')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            folderRow('원본 폴더', _source, true),
            folderRow('정리된 폴더', _dest, false),
            const SizedBox(height: 8),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: (_busy || _source == null || _dest == null)
                      ? null
                      : _compare,
                  icon: const Icon(Icons.compare_arrows),
                  label: const Text('비교·원인 분석'),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _report.isEmpty
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await Clipboard.setData(ClipboardData(text: _report));
                          if (mounted) {
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('분석 결과를 복사했어요. 채팅에 붙여넣어 주세요.'),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.copy),
                  label: const Text('결과 복사'),
                ),
              ],
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_status, style: TextStyle(color: kMuted)),
              ),
            Expanded(
              child: _missing.isEmpty
                  ? const Center(child: Text('누락 파일이 여기 표시돼요'))
                  : ListView.builder(
                      itemCount: _missing.length,
                      itemBuilder: (_, i) => ListTile(
                        dense: true,
                        title: Text(
                          _missing[i].$1,
                          style: const TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          _missing[i].$2,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 지도 사진 말풍선 꼬리
class _BubbleTailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
