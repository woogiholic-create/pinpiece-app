#!/usr/bin/env bash
# 에뮬레이터 통합 테스트 (N-5): 앨범 조회 실경로를 타도록 앱을 먼저
# 설치해 사진 권한을 부여한 뒤 통합 테스트를 돌린다.
# flutter test가 같은 디버그 키로 재설치하므로 부여한 권한이 유지된다.
set -o pipefail
flutter build apk --debug || exit 1
adb install -r build/app/outputs/flutter-apk/app-debug.apk || exit 1
for perm in READ_MEDIA_IMAGES READ_MEDIA_VIDEO READ_EXTERNAL_STORAGE ACCESS_MEDIA_LOCATION; do
  adb shell pm grant com.park.travel_photo "android.permission.$perm" || true
done
flutter test integration_test/app_test.dart \
  --dart-define=EXPECT_ALBUMS=true --reporter expanded 2>&1 | tee integration-log.txt
