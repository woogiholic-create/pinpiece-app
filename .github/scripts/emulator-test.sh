#!/usr/bin/env bash
# 에뮬레이터 통합 테스트 (N-5): 앨범 조회 실경로를 타도록 앱을 먼저
# 설치해 사진 권한을 부여한 뒤 통합 테스트를 돌린다.
# flutter test가 같은 디버그 키로 재설치하므로 부여한 권한이 유지된다.
set -o pipefail
flutter build apk --debug || exit 1
adb install -r build/app/outputs/flutter-apk/app-debug.apk || exit 1
for perm in READ_MEDIA_IMAGES READ_MEDIA_VIDEO READ_EXTERNAL_STORAGE WRITE_EXTERNAL_STORAGE ACCESS_MEDIA_LOCATION; do
  adb shell pm grant app.travel.pinpiece "android.permission.$perm" || true
done
# K-3: 다른 앱(adb) 소유 사진을 넣어 Android 10 직접 삭제를 검증한다.
# 앱이 넣은 사진은 앱 소유라 동의 없이 지워져 검증이 안 된다.
TINY_JPEG='/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////2wBDAf//////////////////////////////////////////////////////////////////////////////////////wAARCAABAAEDASIAAhEBAxEB/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/xAAUAQEAAAAAAAAAAAAAAAAAAAAA/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/aAAwDAQACEQMRAD8AvwH/2Q=='
mkdir -p /tmp/ci-other
echo "$TINY_JPEG" | base64 -d > /tmp/ci-other/ci_other_1.jpg
cp /tmp/ci-other/ci_other_1.jpg /tmp/ci-other/ci_other_2.jpg
adb shell mkdir -p /sdcard/Pictures/ci-other || true
adb push /tmp/ci-other/ci_other_1.jpg /sdcard/Pictures/ci-other/ci_other_1.jpg || true
adb push /tmp/ci-other/ci_other_2.jpg /sdcard/Pictures/ci-other/ci_other_2.jpg || true
for f in ci_other_1.jpg ci_other_2.jpg; do
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
    -d "file:///sdcard/Pictures/ci-other/$f" || true
done
# K-1: EXIF 촬영일이 2년에 걸쳐 분산된 사진 40장을 adb로 넣어 스캔한다.
# 앱이 MediaStore로 넣은 사진은 DATE_TAKEN이 EXIF에서 채워지지 않아
# 기간 쿼리 검증이 안 된다. 카메라 사진처럼 스캔 경로로 넣는다.
python3 - <<'PYEOF'
import base64, struct, os
from datetime import datetime, timedelta
tiny = base64.b64decode('/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////2wBDAf//////////////////////////////////////////////////////////////////////////////////////wAARCAABAAEDASIAAhEBAxEB/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/xAAUAQEAAAAAAAAAAAAAAAAAAAAA/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/aAAwDAQACEQMRAD8AvwH/2Q==')
def jpeg_with_date(dt):
    stamp = dt.strftime('%Y:%m:%d %H:%M:%S').encode() + b'\x00'
    tiff = b'II' + struct.pack('<H', 42) + struct.pack('<I', 8)
    tiff += struct.pack('<H', 2)
    tiff += struct.pack('<HHII', 0x0132, 2, 20, 56)
    tiff += struct.pack('<HHII', 0x8769, 4, 1, 38)
    tiff += struct.pack('<I', 0)
    tiff += struct.pack('<H', 1)
    tiff += struct.pack('<HHII', 0x9003, 2, 20, 76)
    tiff += struct.pack('<I', 0)
    tiff += stamp + stamp
    app1 = b'\xff\xe1' + struct.pack('>H', 2 + 6 + len(tiff)) + b'Exif\x00\x00' + tiff
    return tiny[:2] + app1 + tiny[2:]
os.makedirs('/tmp/ci-k1', exist_ok=True)
base = datetime(2024, 1, 5, 12)
for i in range(40):
    dt = base + timedelta(days=i * 18)
    path = f'/tmp/ci-k1/ci_k1_{i}.jpg'
    with open(path, 'wb') as f:
        f.write(jpeg_with_date(dt))
    # 에뮬레이터 스캔이 DATE_TAKEN을 채우지 않는 경우가 있어,
    # 수정시각도 촬영일로 맞춰 기간 쿼리의 폴백 경로까지 검증한다.
    os.utime(path, (dt.timestamp(), dt.timestamp()))
PYEOF
adb shell mkdir -p /sdcard/Pictures/ci-k1 || true
adb push /tmp/ci-k1/. /sdcard/Pictures/ci-k1/ || true
for i in $(seq 0 39); do
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
    -d "file:///sdcard/Pictures/ci-k1/ci_k1_$i.jpg" >/dev/null || true
done
timeout 20 adb shell content call --uri content://media \
  --method scan_volume --arg external_primary >/dev/null 2>&1 || true
# 미디어 스캔이 반영될 시간을 준다.
sleep 8
flutter test integration_test/app_test.dart \
  --dart-define=EXPECT_ALBUMS=true --reporter expanded 2>&1 | tee integration-log.txt
