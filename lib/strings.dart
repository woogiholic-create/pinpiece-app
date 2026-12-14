/// 다국어 UI 문자열 (한국어/영어/일본어). 새 언어는 맵에 추가하면 됩니다.
class AppStrings {
  final String lang;
  const AppStrings(this.lang);

  static const supported = ['ko', 'en', 'ja'];

  String _t(Map<String, String> m) => m[lang] ?? m['ko']!;

  String get appTitle => _t({'ko': 'PinPiece', 'en': 'PinPiece', 'ja': 'PinPiece'});
  String get headline => _t({
        'ko': '사진을 넣으면\n나라 · 도시로 자동 분류해요',
        'en': 'Drop in photos,\nsorted by country & city',
        'ja': '写真を入れると\n国・都市に自動分類',
      });
  String get privacyNote => _t({
        'ko': '사진 GPS를 기기 안에서만 읽어요. 사진은 밖으로 전송되지 않아요.',
        'en': 'GPS is read on-device only. Photos never leave your device.',
        'ja': 'GPSは端末内でのみ読み取ります。写真は送信されません。',
      });
  String get pickPhotos => _t({'ko': '사진 선택하기', 'en': 'Pick photos', 'ja': '写真を選ぶ'});
  String get pickFolder => _t({'ko': '폴더 지정해서 불러오기', 'en': 'Pick a folder', 'ja': 'フォルダを指定'});
  String get sample => _t({'ko': '샘플 보기', 'en': 'Sample', 'ja': 'サンプル'});
  String get sorting => _t({'ko': '분류 중…', 'en': 'Sorting…', 'ja': '分類中…'});
  String get empty => _t({
        'ko': '아직 사진이 없어요.\n폴더나 사진을 선택하거나 샘플을 눌러보세요.',
        'en': 'No photos yet.\nPick a folder or photos, or try the sample.',
        'ja': 'まだ写真がありません。\nフォルダか写真を選ぶか、サンプルをどうぞ。',
      });
  String get all => _t({'ko': '전체', 'en': 'All', 'ja': 'すべて'});
  String get folderPreview => _t({'ko': '폴더 미리보기', 'en': 'Folder preview', 'ja': 'フォルダプレビュー'});
  String get rootFolder => _t({'ko': '여행사진', 'en': 'TravelPhotos', 'ja': '旅行写真'});
  String get noLocation => _t({'ko': '위치 없음', 'en': 'No location', 'ja': '位置なし'});
  String get noGpsPhotos => _t({'ko': 'GPS 없는 사진', 'en': 'Photos without GPS', 'ja': 'GPSのない写真'});
  String get copy => _t({'ko': '복사', 'en': 'Copy', 'ja': 'コピー'});
  String get move => _t({'ko': '이동', 'en': 'Move', 'ja': '移動'});
  String get organize => _t({'ko': '이대로 정리 실행', 'en': 'Organize now', 'ja': 'このまま整理する'});
  String get tapToPlace => _t({
        'ko': '사진을 누르면 직접 위치를 바꿀 수 있어요',
        'en': 'Tap a photo to change its place manually',
        'ja': '写真をタップすると場所を手動で変更できます',
      });
  String get recommended => _t({'ko': '추천', 'en': 'Suggested', 'ja': 'おすすめ'});
  String get applyRecommendation =>
      _t({'ko': '추천 위치 적용', 'en': 'Apply suggestion', 'ja': 'おすすめを適用'});
  String get choosePlace => _t({'ko': '위치 직접 선택', 'en': 'Choose place', 'ja': '場所を選ぶ'});
  String get mediaLocationTitle => _t({
        'ko': '사진 위치 정보 허용',
        'en': 'Allow photo location',
        'ja': '写真の位置情報を許可',
      });
  String get mediaLocationBody => _t({
        'ko': '사진에 찍힌 위치(GPS)로 나라·도시를 자동 분류하려면 위치 정보 접근을 허용해주세요. 위치는 기기 안에서만 읽고 밖으로 보내지 않아요.',
        'en': 'To sort photos by country & city using their GPS, please allow location access. It is read on-device only.',
        'ja': '写真のGPSで国・都市に自動分類するため、位置情報へのアクセスを許可してください。端末内でのみ読み取ります。',
      });
  String get allow => _t({'ko': '허용하기', 'en': 'Allow', 'ja': '許可する'});
  String get later => _t({'ko': '나중에', 'en': 'Later', 'ja': 'あとで'});
  String get mediaLocationDenied => _t({
        'ko': '위치 정보가 허용되지 않아 GPS 없는 사진으로 분류될 수 있어요.',
        'en': 'Without location access, photos may be grouped as having no GPS.',
        'ja': '位置情報が許可されていないため、GPSなしとして分類される場合があります。',
      });
  String get searchCity => _t({'ko': '도시 검색 (예: 퀸스타운)', 'en': 'Search city', 'ja': '都市を検索'});
  String get folderLang => _t({'ko': '폴더명 언어', 'en': 'Folder name language', 'ja': 'フォルダ名の言語'});
  String get followUi => _t({'ko': 'UI 언어 따름', 'en': 'Follow UI', 'ja': 'UI言語に従う'});
  String get depth => _t({'ko': '분류 깊이', 'en': 'Grouping depth', 'ja': '分類の深さ'});
  String get countryOnly => _t({'ko': '나라까지만', 'en': 'Country only', 'ja': '国まで'});
  String get countryCity => _t({'ko': '나라 > 도시', 'en': 'Country > City', 'ja': '国 > 都市'});
  String get unknownDate => _t({'ko': '날짜 미상', 'en': 'Unknown date', 'ja': '日付不明'});
}
