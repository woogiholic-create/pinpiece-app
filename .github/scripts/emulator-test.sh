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
# 미디어 스캔이 반영될 시간을 준다.
sleep 5
flutter test integration_test/app_test.dart \
  --dart-define=EXPECT_ALBUMS=true --reporter expanded 2>&1 | tee integration-log.txt
