/// 다국어 UI 문자열 (한국어/영어/일본어). 새 언어는 맵에 추가하면 됩니다.
class AppStrings {
  final String lang;
  const AppStrings(this.lang);

  static const supported = ['ko', 'en', 'ja'];

  String _t(Map<String, String> m) => m[lang] ?? m['ko']!;

  String get appTitle =>
      _t({'ko': 'PinPiece', 'en': 'PinPiece', 'ja': 'PinPiece'});
  String get headline => _t({
    'ko': '사진을 넣으면\n나라 · 도시로 자동 분류해요',
    'en': 'Drop in photos,\nsorted by country & city',
    'ja': '写真を入れると\n国・都市に自動分類',
  });
  String get privacyNote => _t({
    'ko': '사진 GPS는 기기 안에서만 읽어요. 사진은 외부로 전송되지 않아 안전해요.',
    'en': 'GPS is read on-device only. Photos never leave your device.',
    'ja': 'GPSは端末内でのみ読み取ります。写真は送信されません。',
  });
  String get pickPhotos =>
      _t({'ko': '사진 선택하기', 'en': 'Pick photos', 'ja': '写真を選ぶ'});
  String get pickFolder =>
      _t({'ko': '폴더 지정해서 불러오기', 'en': 'Pick a folder', 'ja': 'フォルダを指定'});
  String get sample => _t({'ko': '샘플 보기', 'en': 'Sample', 'ja': 'サンプル'});
  String get sorting => _t({'ko': '분류 중…', 'en': 'Sorting…', 'ja': '分類中…'});
  String get empty => _t({
    'ko': '아직 사진이 없어요.\n폴더나 사진을 선택하거나 샘플을 눌러보세요.',
    'en': 'No photos yet.\nPick a folder or photos, or try the sample.',
    'ja': 'まだ写真がありません。\nフォルダか写真を選ぶか、サンプルをどうぞ。',
  });
  String get emptyTitle =>
      _t({'ko': '아직 사진이 없어요.', 'en': 'No photos yet.', 'ja': 'まだ写真がありません。'});
  String get emptyHint => _t({
    'ko': '폴더나 사진을 선택하거나 샘플을 눌러보세요.',
    'en': 'Pick a folder or photos, or try the sample.',
    'ja': 'フォルダか写真を選ぶか、サンプルをどうぞ。',
  });
  String get all => _t({'ko': '전체', 'en': 'All', 'ja': 'すべて'});
  String get folderPreview =>
      _t({'ko': '폴더 미리보기', 'en': 'Folder preview', 'ja': 'フォルダプレビュー'});
  String get rootFolder =>
      _t({'ko': '여행사진', 'en': 'TravelPhotos', 'ja': '旅行写真'});
  String get noLocation =>
      _t({'ko': '위치 없음', 'en': 'No location', 'ja': '位置なし'});
  String get noGpsPhotos =>
      _t({'ko': 'GPS 없는 사진', 'en': 'Photos without GPS', 'ja': 'GPSのない写真'});
  String get copy => _t({'ko': '복사', 'en': 'Copy', 'ja': 'コピー'});
  String get move => _t({'ko': '이동', 'en': 'Move', 'ja': '移動'});
  String get organize =>
      _t({'ko': '이대로 정리 실행', 'en': 'Organize now', 'ja': 'このまま整理する'});
  String get tapToPlace => _t({
    'ko': '사진을 누르면 직접 위치를 바꿀 수 있어요',
    'en': 'Tap a photo to change its place manually',
    'ja': '写真をタップすると場所を手動で変更できます',
  });
  String get recommended => _t({'ko': '추천', 'en': 'Suggested', 'ja': 'おすすめ'});
  String get applyRecommendation =>
      _t({'ko': '추천 위치 적용', 'en': 'Apply suggestion', 'ja': 'おすすめを適用'});
  String get inferred => _t({'ko': '추정', 'en': 'Inferred', 'ja': '推定'});
  String get inferredLow =>
      _t({'ko': '추정 낮음', 'en': 'Inferred (low)', 'ja': '推定（低）'});
  String get inferredModeTitle => _t({
    'ko': 'GPS 없는 사진 추정 분류',
    'en': 'Infer place for photos without GPS',
    'ja': 'GPSなし写真の推定分類',
  });
  String get inferredAskEach =>
      _t({'ko': '매번 확인', 'en': 'Ask each time', 'ja': '毎回確認'});
  String get inferredAuto =>
      _t({'ko': '자동 적용', 'en': 'Apply automatically', 'ja': '自動で適用'});
  String inferredAskTitle(int n) => _t({
    'ko': 'GPS 없는 사진 $n장을 추정 분류할까요?',
    'en': 'Infer places for $n photos without GPS?',
    'ja': 'GPSのない写真$n枚を推定分類しますか？',
  });
  String get inferredAskBody => _t({
    'ko':
        '촬영시간 앞뒤 GPS 사진의 위치로 추정해 넣어요. 미리보기에서 "추정"으로 표시되고(간격이 크면 "추정 낮음"), 사진마다 바꿀 수 있어요.',
    'en':
        'Places are inferred from the nearest GPS photos by capture time. They are marked "Inferred" (or "Inferred (low)") in the preview and can be changed per photo.',
    'ja': '撮影時刻の前後のGPS写真の場所から推定します。プレビューで「推定」と表示され、写真ごとに変更できます。',
  });
  String get inferredApplyOnce =>
      _t({'ko': '이번만 적용', 'en': 'Apply this time', 'ja': '今回だけ適用'});
  String get inferredSkip => _t({'ko': '적용 안 함', 'en': 'Skip', 'ja': '適用しない'});
  String inferredApplied(int n) => _t({
    'ko': '추정 분류 $n장 적용했어요',
    'en': 'Applied inferred places to $n photos',
    'ja': '推定分類を$n枚に適用しました',
  });
  String get choosePlace =>
      _t({'ko': '위치 직접 선택', 'en': 'Choose place', 'ja': '場所を選ぶ'});
  String get mediaLocationTitle => _t({
    'ko': '사진 위치 정보 허용',
    'en': 'Allow photo location',
    'ja': '写真の位置情報を許可',
  });
  String get mediaLocationBody => _t({
    'ko':
        '사진에 찍힌 위치(GPS)로 나라·도시를 자동 분류하려면 위치 정보 접근을 허용해주세요. 위치는 기기 안에서만 읽고 밖으로 보내지 않아요.',
    'en':
        'To sort photos by country & city using their GPS, please allow location access. It is read on-device only.',
    'ja': '写真のGPSで国・都市に自動分類するため、位置情報へのアクセスを許可してください。端末内でのみ読み取ります。',
  });
  String get allow => _t({'ko': '허용하기', 'en': 'Allow', 'ja': '許可する'});
  String get later => _t({'ko': '나중에', 'en': 'Later', 'ja': 'あとで'});
  String get mediaLocationDenied => _t({
    'ko': '위치 정보가 허용되지 않아 GPS 없는 사진으로 분류될 수 있어요.',
    'en': 'Without location access, photos may be grouped as having no GPS.',
    'ja': '位置情報が許可されていないため、GPSなしとして分類される場合があります。',
  });
  String get searchCity =>
      _t({'ko': '도시 검색 (예: 퀸스타운)', 'en': 'Search city', 'ja': '都市を検索'});
  String get folderLang =>
      _t({'ko': '폴더명 언어', 'en': 'Folder name language', 'ja': 'フォルダ名の言語'});
  String get followUi =>
      _t({'ko': 'UI 언어 따름', 'en': 'Follow UI', 'ja': 'UI言語に従う'});
  String get depth =>
      _t({'ko': '분류 깊이', 'en': 'Grouping depth', 'ja': '分類の深さ'});
  String get countryOnly =>
      _t({'ko': '나라까지만', 'en': 'Country only', 'ja': '国まで'});
  String get countryCity =>
      _t({'ko': '나라 > 도시', 'en': 'Country > City', 'ja': '国 > 都市'});
  String get unknownDate =>
      _t({'ko': '날짜 미상', 'en': 'Unknown date', 'ja': '日付不明'});
  String get pickAlbums =>
      _t({'ko': '앨범 고르기', 'en': 'Pick albums', 'ja': 'アルバムを選ぶ'});
  String get closeSample =>
      _t({'ko': '샘플 닫기', 'en': 'Close sample', 'ja': 'サンプルを閉じる'});
  String get periodAll => _t({'ko': '전체 기간', 'en': 'All time', 'ja': '全期間'});
  String get period7 => _t({'ko': '지난 7일', 'en': 'Last 7 days', 'ja': '過去7日'});
  String get period30 => _t({'ko': '지난 1달', 'en': 'Last month', 'ja': '過去1か月'});
  String get periodCustom =>
      _t({'ko': '여행 기간 지정', 'en': 'Trip dates', 'ja': '旅行期間を指定'});
  String get pickPeriod =>
      _t({'ko': '여행 기간 선택', 'en': 'Pick trip dates', 'ja': '旅行期間を選択'});
  String get periodFolderAskTitle => _t({
    'ko': '이 기간 사진, 어떻게 폴더로 만들까요?',
    'en': 'How should photos from these dates be foldered?',
    'ja': 'この期間の写真、どうフォルダにしますか？',
  });
  String get periodFolderDateTitle =>
      _t({'ko': '촬영날짜로 만들기', 'en': 'By capture date', 'ja': '撮影日で作る'});
  String periodFolderDateBody(String folder) => _t({
    'ko': 'GPS 확인 없이 $folder 폴더 하나로 모아요. 위치 없는 사진과 국내 사진도 포함돼요.',
    'en':
        'One folder, $folder, with no GPS check. Photos without location and domestic photos are included.',
    'ja': 'GPS確認なしで $folder フォルダにまとめます。位置のない写真も含まれます。',
  });
  String get periodFolderGpsTitle => _t({
    'ko': 'GPS 일치·추정으로 만들기',
    'en': 'By GPS match & estimate',
    'ja': 'GPS一致・推定で作る',
  });
  String get periodFolderGpsBody => _t({
    'ko': '나라·도시로 나누고, GPS 없는 사진은 앞뒤 사진으로 위치를 추정해요.',
    'en':
        'Split by country and city; photos without GPS are placed by nearby photos.',
    'ja': '国・都市で分け、GPSのない写真は前後の写真から推定します。',
  });
  String get periodFolderCurrent =>
      _t({'ko': '폴더 방식', 'en': 'Folder style', 'ja': 'フォルダ方式'});
  String get periodFolderChange =>
      _t({'ko': '바꾸기', 'en': 'Change', 'ja': '変更'});
  String get classifyingTitle =>
      _t({'ko': '사진 분류 중이에요', 'en': 'Sorting your photos', 'ja': '写真を分類中です'});
  String get classifyingBody => _t({
    'ko': '촬영 날짜와 위치를 확인하고 있어요. 잠시만 기다려주세요.',
    'en': 'Checking capture dates and locations. One moment.',
    'ja': '撮影日と位置を確認しています。少々お待ちください。',
  });
  String get gpsAccuracyNotice => _t({
    'ko': 'GPS가 잘못 기록됐거나 없는 사진은 다른 곳으로 분류될 수 있어요. 정리 전에 미리보기에서 확인해주세요.',
    'en':
        'Photos with incorrect or missing GPS may be sorted into the wrong place. Please check the preview before organizing.',
    'ja': 'GPSが誤って記録された写真やGPSのない写真は、別の場所に分類されることがあります。整理前にプレビューで確認してください。',
  });
  String get countriesUnit => _t({'ko': '개 나라', 'en': 'countries', 'ja': 'か国'});
  String get showRoute => _t({'ko': '이동 경로', 'en': 'Route', 'ja': '移動ルート'});
  String get tapHint => _t({
    'ko': '눌러서 크게 보기 · 길게 눌러 표지',
    'en': 'Tap to view · hold for cover',
    'ja': 'タップで拡大 · 長押しで表紙',
  });
  String get folderNameTitle =>
      _t({'ko': '폴더 이름', 'en': 'Folder name', 'ja': 'フォルダ名'});
  String get folderNameHint => _t({
    'ko': '누른 순서대로 폴더 이름이 이어져요. 다시 누르면 빠져요.',
    'en': 'Tap parts in order to build the name. Tap again to remove.',
    'ja': '押した順にフォルダ名がつながります。もう一度押すと外れます。',
  });
  String get partDate => _t({'ko': '날짜', 'en': 'Date', 'ja': '日付'});
  String get partFlag => _t({'ko': '국기', 'en': 'Flag', 'ja': '国旗'});
  String get partCountry => _t({'ko': '나라', 'en': 'Country', 'ja': '国'});
  String get partCity => _t({'ko': '도시', 'en': 'City', 'ja': '都市'});
  String get resetDefault => _t({'ko': '기본으로', 'en': 'Reset', 'ja': 'デフォルト'});
  String countOnly(int n) => _t({'ko': '$n장', 'en': '$n photos', 'ja': '$n枚'});
  String get nestInCountry => _t({
    'ko': '나라 폴더 안에 넣기',
    'en': 'Put inside country folder',
    'ja': '国フォルダの中に入れる',
  });
  String get galleryPreview => _t({
    'ko': '갤러리에서 이렇게 보여요',
    'en': 'How it looks in your gallery',
    'ja': 'ギャラリーではこう見えます',
  });
  String get travelMode =>
      _t({'ko': '여행 모드', 'en': 'Trip mode', 'ja': '旅行モード'});
  String get travelModeHint => _t({
    'ko': '여행 기간과 폴더 이름을 정해두면, 그 기간 사진은 그 폴더로 모여요.',
    'en': 'Set a trip period and folder name; photos from then go there.',
    'ja': '旅行期間とフォルダ名を決めると、その期間の写真がそのフォルダに集まります。',
  });
  String get travelModeSet =>
      _t({'ko': '여행 모드 정하기', 'en': 'Set trip mode', 'ja': '旅行モードを設定'});
  String get edit => _t({'ko': '수정', 'en': 'Edit', 'ja': '編集'});
  String get turnOff => _t({'ko': '끄기', 'en': 'Turn off', 'ja': 'オフ'});
  String get travelFolderName =>
      _t({'ko': '폴더 이름', 'en': 'Folder name', 'ja': 'フォルダ名'});
  String get travelFolderHint => _t({
    'ko': '예: 26.12_🇳🇿_뉴질랜드 가족여행',
    'en': 'e.g. 26.12_New Zealand trip',
    'ja': '例: 26.12_🇳🇿_ニュージーランド家族旅行',
  });
  String get travelModeSaved =>
      _t({'ko': '여행 모드를 정했어요', 'en': 'Trip mode saved', 'ja': '旅行モードを設定しました'});
  String travelModeCount(int n) =>
      _t({'ko': '해당 사진 $n장', 'en': '$n photos match', 'ja': '該当写真$n枚'});
  String get settings => _t({'ko': '설정', 'en': 'Settings', 'ja': '設定'});
  String get uiLang => _t({'ko': '앱 언어', 'en': 'App language', 'ja': 'アプリの言語'});
  String get includeDomestic => _t({
    'ko': '국내 사진도 정리하기',
    'en': 'Include home-country photos',
    'ja': '国内写真も整理する',
  });
  String get tripEdgeTitle => _t({
    'ko': '출국·귀국 공항 사진 포함',
    'en': 'Include departure/arrival airport photos',
    'ja': '出発・帰国の空港写真を含める',
  });
  String get tripEdgeHint => _t({
    'ko': '해외 여행 시작 전·종료 후 시간 범위 안의 공항 사진을 여행 폴더에 포함해요. 공항 밖 국내 사진은 제외돼요.',
    'en':
        'Airport photos within the window before/after a trip go into the '
        'trip folder. Other home-country photos stay excluded.',
    'ja': '旅行の開始前・終了後の時間範囲内の空港写真を旅行フォルダに含めます。空港以外の国内写真は除きます。',
  });
  String tripEdgeRadiusLabel(double km) => _t({
    'ko': '공항 반경 ${km.toStringAsFixed(0)}km',
    'en': 'Airport radius ${km.toStringAsFixed(0)}km',
    'ja': '空港半径 ${km.toStringAsFixed(0)}km',
  });
  String tripEdgeWindowLabel(int hours) => _t({
    'ko': '시간 범위 $hours시간',
    'en': 'Time window ${hours}h',
    'ja': '時間範囲$hours時間',
  });
  String get homeCountry =>
      _t({'ko': '거주 국가 (국내 기준)', 'en': 'Home country', 'ja': '居住国（国内の基準）'});
  String get homeCountryHint => _t({
    'ko': '이 나라 사진은 국내로 보고 기본 제외해요.',
    'en':
        'Photos from this country count as domestic and are skipped by default.',
    'ja': 'この国の写真は国内として基本的に除きます。',
  });
  String get homeCountryConfirmTitle => _t({
    'ko': '거주 국가를 확인해 주세요',
    'en': 'Confirm your home country',
    'ja': '居住国を確認してください',
  });
  String homeCountryConfirmBody(String country) => _t({
    'ko':
        '기기 지역을 보고 거주 국가를 $country(으)로 잡았어요. '
        '이 나라 사진은 국내로 보고 기본 제외해요. 다르면 바꿔 주세요. '
        '나중에 설정에서도 바꿀 수 있어요.',
    'en':
        'Based on your device region, your home country is set to $country. '
        'Photos from there count as domestic and are skipped by default. '
        'Change it if that is wrong; you can also change it later in Settings.',
    'ja':
        '端末の地域から居住国を$countryに設定しました。'
        'この国の写真は国内として基本的に除きます。違う場合は変更してください。'
        'あとで設定からも変更できます。',
  });
  // 0.5.19가 기기 언어로 저장했을 수 있는 거주 국가 1회 재확인 (R-8).
  String homeCountryReconfirmBody(String country) => _t({
    'ko':
        '거주 국가가 $country(으)로 저장돼 있어요. '
        '이 나라 사진은 국내로 보고 기본 제외해요. 맞는지 한 번만 확인해 주세요. '
        '나중에 설정에서도 바꿀 수 있어요.',
    'en':
        'Your home country is saved as $country. '
        'Photos from there count as domestic and are skipped by default. '
        'Please confirm once; you can also change it later in Settings.',
    'ja':
        '居住国が$countryとして保存されています。'
        'この国の写真は国内として基本的に除きます。一度だけ確認してください。'
        'あとで設定からも変更できます。',
  });
  String get organizedAlbum =>
      _t({'ko': '정리된 앨범', 'en': 'Organized album', 'ja': '整理済みアルバム'});
  String get organizedAlbumLegend => _t({
    'ko': '테두리 표시 = 정리된 앨범',
    'en': 'Outlined = organized album',
    'ja': '枠付き = 整理済みアルバム',
  });
  String get needsReview =>
      _t({'ko': '확인이 필요한 사진', 'en': 'Needs review', 'ja': '確認が必要な写真'});
  String borderReviewNote(String other) => _t({
    'ko': '국경 근처라 $other 쪽일 수도 있어요. 사진을 눌러 확인할 수 있어요.',
    'en': 'Near a border — it might be $other instead. Tap the photo to check.',
    'ja': '国境付近のため$other側の可能性もあります。写真をタップして確認できます。',
  });
  String farCityNote(int km) => _t({
    'ko':
        '가장 가까운 도시에서 약 ${km}km 떨어져 있어 분류가 정확하지 않을 수 있어요. '
        '사진을 눌러 확인할 수 있어요.',
    'en':
        'About ${km}km from the nearest city, so the sorting may be off. '
        'Tap the photo to check.',
    'ja': '最も近い都市から約${km}km離れているため、分類が正確でない場合があります。写真をタップして確認できます。',
  });
  String get organizeWithinFreeQuota => _t({
    'ko': '남은 장수로 정리할 수 있는 여행만 정리',
    'en': 'Organize only the trips that fit my free photos',
    'ja': '無料残りで整理できる旅行だけ整理',
  });
  // 부분 정리 뒤 남은 여행 안내 (R-3): "다음으로 미뤘어요"는 다음에
  // 무료로 정리할 수 있다는 뜻으로 읽혀, 평생 이용권이 필요하다고
  // 분명히 말한다. photos는 새로 차감될 장수 합이다.
  String deferredTripsNote(int trips, int photos) => _t({
    'ko': '남은 여행 $trips개($photos장)는 평생 이용권으로 정리할 수 있어요.',
    'en':
        'The remaining $trips trip(s) ($photos photos) can be organized '
        'with the lifetime pass.',
    'ja': '残りの旅行$trips件（$photos枚）は生涯パスで整理できます。',
  });
  String partialTripsPreviewNote(int trips, int photos) => _t({
    'ko':
        '무료 한도 안에서 정리할 수 있는 여행만 정리해요. '
        '남은 여행 $trips개($photos장)는 평생 이용권으로 정리할 수 있어요.',
    'en':
        'Only the trips that fit the free limit will be organized. '
        'The remaining $trips trip(s) ($photos photos) can be organized '
        'with the lifetime pass.',
    'ja':
        '無料上限に収まる旅行だけ整理します。'
        '残りの旅行$trips件（$photos枚）は生涯パスで整理できます。',
  });
  String coverReplaceFailedNote(int n) => _t({
    'ko': '표지 $n개를 바꾸지 못했어요. 갤러리에 이전 표지가 남아 있을 수 있어요.',
    'en':
        'Could not replace $n cover photo(s). The old cover may still be '
        'in your gallery.',
    'ja': '表紙$n枚を変更できませんでした。ギャラリーに前の表紙が残っている場合があります。',
  });
  String get farDomesticTrip => _t({
    'ko': '먼 국내 여행도 정리하기',
    'en': 'Include far home-country trips',
    'ja': '遠い国内旅行も整理する',
  });
  String get farDomesticTripHint => _t({
    'ko':
        '거주지에서 300km 넘게 떨어진 국내 여행(하와이·오키나와·제주 등)은 여행 폴더로 정리해요. 일상 국내 사진은 제외돼요.',
    'en':
        'Home-country trips over 300km from where you live (Hawaii, Okinawa, Jeju...) go into trip folders. Everyday home photos stay excluded.',
    'ja': '居住地から300km以上離れた国内旅行（ハワイ・沖縄・済州など）は旅行フォルダに整理します。日常の国内写真は除きます。',
  });
  String get includeDomesticHint => _t({
    'ko': '끄면 국내 사진은 빼고 정리해요. 직접 고른 사진은 항상 정리해요.',
    'en': 'Off skips home photos. Hand-picked photos are always included.',
    'ja': 'オフにすると国内写真を除きます。直接選んだ写真は常に整理します。',
  });
  String get developerMenu => _t({'ko': '앱 정보', 'en': 'About', 'ja': 'アプリ情報'});
  String get lifetimeTitle => _t({
    'ko': '평생 이용권 (한 번 결제)',
    'en': 'Lifetime pass (one payment)',
    'ja': '生涯パス（1回払い）',
  });
  String get lifetimeBody => _t({
    'ko': '광고 없이, 장수 제한 없이 평생 쓸 수 있어요.',
    'en': 'No ads, no photo limit, forever.',
    'ja': '広告なし、枚数制限なしで一生使えます。',
  });
  String get lifetimeOwned =>
      _t({'ko': '평생 이용권 사용 중', 'en': 'Lifetime pass active', 'ja': '生涯パス使用中'});
  String freeRemaining(int n) => _t({
    'ko': '무료로 ${n < 0 ? 0 : n}장 더 정리할 수 있어요',
    'en': '${n < 0 ? 0 : n} free photos left',
    'ja': '無料であと${n < 0 ? 0 : n}枚整理できます',
  });
  String get buyLifetime =>
      _t({'ko': '평생 이용권 구매', 'en': 'Buy lifetime pass', 'ja': '生涯パスを購入'});
  String buyLifetimePrice(String price) => _t({
    'ko': '평생 이용권 구매 · $price',
    'en': 'Buy lifetime pass · $price',
    'ja': '生涯パスを購入 · $price',
  });
  String get restorePurchase =>
      _t({'ko': '구매 복원', 'en': 'Restore purchase', 'ja': '購入を復元'});
  String get storeComingSoon => _t({
    'ko': '스토어 결제는 출시 준비 중이에요.',
    'en': 'Store payment is coming with the release.',
    'ja': 'ストア決済はリリース準備中です。',
  });
  String get purchasePending => _t({
    'ko': '결제 승인을 기다리고 있어요. 승인되면 이용권이 자동으로 켜져요.',
    'en': 'Payment is pending approval. The pass turns on automatically.',
    'ja': '決済の承認待ちです。承認されると自動で有効になります。',
  });
  String get purchaseCanceled => _t({
    'ko': '결제를 취소했어요.',
    'en': 'Purchase canceled.',
    'ja': '購入をキャンセルしました。',
  });
  String get purchaseFailed => _t({
    'ko': '결제에 실패했어요. 잠시 뒤 다시 시도해주세요.',
    'en': 'Purchase failed. Please try again in a moment.',
    'ja': '購入に失敗しました。しばらくしてから再試行してください。',
  });
  String get purchaseSuccess => _t({
    'ko': '평생 이용권이 켜졌어요. 이제 장수 제한 없이 정리할 수 있어요.',
    'en': 'Lifetime pass is on. Organize without limits.',
    'ja': '生涯パスが有効になりました。枚数制限なく整理できます。',
  });
  String get restoreSuccess => _t({
    'ko': '구매를 복원했어요. 평생 이용권이 켜졌어요.',
    'en': 'Purchase restored. Lifetime pass is on.',
    'ja': '購入を復元しました。生涯パスが有効です。',
  });
  String get restoreNone => _t({
    'ko': '복원할 구매 내역이 없어요.',
    'en': 'No purchase to restore.',
    'ja': '復元できる購入がありません。',
  });
  String get storeUnavailable => _t({
    'ko': '지금은 스토어에 연결할 수 없어요. 인터넷 연결을 확인해주세요.',
    'en': 'Cannot reach the store right now. Check your connection.',
    'ja': 'ストアに接続できません。接続を確認してください。',
  });
  String get productNotReady => _t({
    'ko': '아직 스토어에 상품이 준비되지 않았어요.',
    'en': 'This item is not available in the store yet.',
    'ja': 'この商品はまだストアで利用できません。',
  });
  String freeRemainingWithLifetime(int n, String? price) => _t({
    'ko': '남은 무료 ${n < 0 ? 0 : n}장 · 평생 이용권${price != null ? ' $price' : ''}',
    'en':
        '${n < 0 ? 0 : n} free photos left · Lifetime pass${price != null ? ' $price' : ''}',
    'ja': '無料残り${n < 0 ? 0 : n}枚 · 生涯パス${price != null ? ' $price' : ''}',
  });
  String get previewTitle => _t({
    'ko': '이대로 정리할까요?',
    'en': 'Organize like this?',
    'ja': 'このまま整理しますか？',
  });
  String get organizeConfirm =>
      _t({'ko': '이대로 정리', 'en': 'Organize', 'ja': 'このまま整理'});
  String get appFolder =>
      _t({'ko': '갤러리 폴더', 'en': 'Gallery folder', 'ja': 'ギャラリーフォルダ'});
  String get pickedFolder =>
      _t({'ko': '지정 폴더', 'en': 'Chosen folder', 'ja': '指定フォルダ'});
  String get storageLocation =>
      _t({'ko': '사진 저장 위치', 'en': 'Photo storage location', 'ja': '写真の保存場所'});
  String get pickFolderAgain =>
      _t({'ko': '폴더 다시 고르기', 'en': 'Choose folder again', 'ja': 'フォルダを選び直す'});
  String get useAppFolder => _t({
    'ko': '갤러리 폴더로 되돌리기',
    'en': 'Use gallery folder',
    'ja': 'ギャラリーフォルダに戻す',
  });
  String get galleryFolderHint => _t({
    'ko': '갤러리 앱 › 앨범 › PinPiece에서 보여요. 앱을 지워도 정리한 폴더는 남아요.',
    'en':
        'Find them in Gallery › Albums › PinPiece. '
        'Organized folders stay even if you delete the app.',
    'ja': 'ギャラリーアプリ › アルバム › PinPieceで見られます。アプリを消しても整理したフォルダは残ります。',
  });
  String alreadyOrganizedNote(int n) => _t({
    'ko': '이미 정리돼 있어 건너뛴 사진 $n장',
    'en': '$n photo(s) already organized, skipped',
    'ja': 'すでに整理済みでスキップした写真$n枚',
  });
  String deleteRefusedNote(int n) => _t({
    'ko': '원본 $n장이 그대로 있어요. 복사본은 정리 폴더에 있어요.',
    'en': '$n original(s) are still there. Copies are in the organized folder.',
    'ja': '原本$n枚がそのまま残っています。コピーは整理フォルダにあります。',
  });
  String get retryDelete => _t({
    'ko': '원본 다시 지우기',
    'en': 'Delete originals again',
    'ja': '原本をもう一度消す',
  });
  String oldAppFolderNote(int n) => _t({
    'ko':
        '이전 버전에서 정리한 사진 $n장이 앱 전용 폴더에 있어요. '
        '이전 폴더의 사진은 앱을 지우면 함께 사라져요. '
        '지우기 전에 꼭 다른 곳에 옮겨 주세요. '
        '아래 버튼을 누르면 갤러리 폴더(Pictures/PinPiece)로 '
        '안전하게 옮겨 드려요. 복사본이 확인된 사진만 이전 폴더에서 지워요.',
    'en':
        '$n photo(s) organized by an older version are in the app-only folder. '
        'Photos in that folder are deleted with the app, so move them '
        'somewhere safe before uninstalling. Use the button below to move '
        'them to Pictures/PinPiece; originals are removed only after the '
        'copy is verified.',
    'ja':
        '旧バージョンで整理した写真$n枚がアプリ専用フォルダにあります。'
        'このフォルダの写真はアプリを消すと一緒に消えます。'
        '消す前に必ず別の場所へ移してください。'
        '下のボタンでPictures/PinPieceへ安全に移せます。'
        'コピーが確認できた写真だけ元のフォルダから消します。',
  });
  String get oldFolderEmpty => _t({
    'ko': '이전 폴더에 남은 사진이 없어요.',
    'en': 'No photos left in the old folder.',
    'ja': '元のフォルダに残っている写真はありません。',
  });
  String get moveOldFolder => _t({
    'ko': '갤러리 폴더로 옮기기',
    'en': 'Move to gallery folder',
    'ja': 'ギャラリーフォルダへ移す',
  });
  String oldFolderMoved(int moved, int failed) => _t({
    'ko':
        '갤러리 폴더(Pictures/PinPiece)로 $moved장을 옮겼어요.'
        '${failed > 0 ? ' $failed장은 옮기지 못해 이전 폴더에 그대로 있어요.' : ''}',
    'en':
        'Moved $moved photo(s) to Pictures/PinPiece.'
        '${failed > 0 ? ' $failed could not be moved and stay in the old folder.' : ''}',
    'ja':
        'Pictures/PinPieceへ$moved枚移しました。'
        '${failed > 0 ? '$failed枚は移せず元のフォルダに残っています。' : ''}',
  });
  String get partialPhotoAccessTitle => _t({
    'ko': '일부 사진만 허용돼 있어요',
    'en': 'Only some photos are allowed',
    'ja': '一部の写真だけ許可されています',
  });
  String get partialPhotoAccessBody => _t({
    'ko':
        '지금은 고른 사진만 PinPiece에서 보여요. 앨범에 안 보이는 사진이 '
        '있으면 사진을 더 고르거나, 설정에서 사진 접근을 전체 허용으로 '
        '바꿔 주세요.',
    'en':
        'PinPiece can only see the photos you selected. If some photos are '
        'missing from albums, select more photos or allow full photo access '
        'in Settings.',
    'ja':
        '今は選んだ写真だけPinPieceで見られます。アルバムに見えない写真が'
        'あれば、写真を追加するか設定で写真アクセスをすべて許可に'
        '変えてください。',
  });
  String get selectMorePhotos =>
      _t({'ko': '사진 더 고르기', 'en': 'Select more photos', 'ja': '写真を追加する'});
  String freeCapNote(int remaining, int newCount) => _t({
    'ko':
        '남은 무료 $remaining장으로는 이번 정리 $newCount장을 한 번에 '
        '할 수 없어요. 여행을 중간에서 자르지 않기 위해 실행을 막았어요. '
        '평생 이용권을 쓰면 장수 제한 없이 정리할 수 있어요.',
    'en':
        'Your $remaining free photo(s) cannot cover this run of $newCount '
        'photos. To avoid splitting a trip, organizing was paused. '
        'The lifetime pass removes the limit.',
    'ja':
        '無料残り$remaining枚では今回の$newCount枚を一度に整理できません。'
        '旅行を途中で切らないため実行を止めました。'
        '生涯パスなら枚数制限なく整理できます。',
  });
  String get pinPieceAlbumMoveNote => _t({
    'ko':
        'PinPiece 앨범 사진이 포함돼 있어요. 이미 정리 폴더에 있는 사진은 '
        '이동 모드에서도 지우지 않으니 안심하세요.',
    'en':
        'Photos from the PinPiece album are included. Photos already in the '
        'organized folder are never deleted, even in move mode.',
    'ja':
        'PinPieceアルバムの写真が含まれています。整理フォルダにある写真は'
        '移動モードでも消しません。',
  });
  String sameFileKeptNote(int n) => _t({
    'ko': '이미 정리 폴더에 있어 지우지 않은 사진 $n장',
    'en': '$n photo(s) already in the organized folder, kept as-is',
    'ja': 'すでに整理フォルダにあるため消さなかった写真$n枚',
  });
  String get writeAccessDenied => _t({
    'ko':
        '갤러리 폴더에 쓰려면 저장소 권한이 필요해요. 권한을 허용한 뒤 '
        '다시 정리해 주세요. 원본은 그대로 있어요.',
    'en':
        'Storage permission is needed to write to the gallery folder. '
        'Allow it and try again. Your originals are untouched.',
    'ja':
        'ギャラリーフォルダへ書き込むにはストレージ権限が必要です。'
        '許可してからもう一度お試しください。原本はそのままです。',
  });
  String get originalsDeleted => _t({
    'ko': '원본을 모두 지웠어요.',
    'en': 'All originals deleted.',
    'ja': '原本をすべて消しました。',
  });
  String get keepOriginals =>
      _t({'ko': '그대로 두기', 'en': 'Keep them', 'ja': 'そのままにする'});
  String get doneTitle => _t({'ko': '정리 완료', 'en': 'Done', 'ja': '整理完了'});
  // 출국·귀국일 국내(공항) 사진 포함 안내 (미리보기).
  String tripEdgeIncludedNote(int departure, int arrival) {
    final parts = <String>[
      if (departure > 0)
        _t({
          'ko': '출국일 공항 사진 $departure장',
          'en': '$departure departure-day airport photo(s)',
          'ja': '出発日の空港写真$departure枚',
        }),
      if (arrival > 0)
        _t({
          'ko': '귀국일 공항 사진 $arrival장',
          'en': '$arrival arrival-day airport photo(s)',
          'ja': '帰国日の空港写真$arrival枚',
        }),
    ];
    return _t({
      'ko': '${parts.join(' · ')}을 여행 폴더에 포함해요.',
      'en': 'Includes ${parts.join(' and ')} in the trip folder.',
      'ja': '${parts.join('・')}を旅行フォルダに含めます。',
    });
  }

  String get resultTitle => _t({'ko': '정리 결과', 'en': 'Result', 'ja': '整理結果'});
  String doneBody(int done, int failed) => _t({
    'ko': '$done장 정리했어요${failed > 0 ? ', $failed장은 못 했어요' : ''}',
    'en': 'Organized $done photos${failed > 0 ? ', $failed failed' : ''}',
    'ja': '$done枚整理しました${failed > 0 ? '、$failed枚はできませんでした' : ''}',
  });
  String get storageFullNote => _t({
    'ko':
        '저장 공간이 부족해서 안전하게 멈췄어요. 이미 정리한 사진은 그대로 있고, '
        '아직 못 한 사진의 원본도 그대로예요. 공간을 비우고 다시 정리해주세요.',
    'en':
        'Stopped safely: not enough storage space. Photos already organized '
        'stay as they are, and originals not yet organized are untouched. '
        'Free up space and try again.',
    'ja':
        '保存容量が不足したため安全に停止しました。整理済みの写真と、'
        'まだの写真の原本はそのままです。容量を空けてから再度お試しください。',
  });
  String deleteFailedNote(int n) => _t({
    'ko': '$n장은 원본을 지우지 못해 복사만 됐어요.',
    'en': '$n originals could not be deleted, so they were copied.',
    'ja': '$n枚は原本を消せずコピーだけになりました。',
  });
  String get ok => _t({'ko': '확인', 'en': 'OK', 'ja': '確認'});
  String get cancel => _t({'ko': '취소', 'en': 'Cancel', 'ja': 'キャンセル'});
  String get save => _t({'ko': '저장', 'en': 'Save', 'ja': '保存'});
  String get reasonNoPhotos => _t({
    'ko': '앨범이나 사진을 먼저 골라주세요',
    'en': 'Pick albums or photos first',
    'ja': 'アルバムか写真を先に選んでください',
  });
  String get reasonSample => _t({
    'ko': '샘플은 정리할 수 없어요. 내 사진을 골라보세요',
    'en': 'Samples cannot be organized. Pick your photos',
    'ja': 'サンプルは整理できません。自分の写真を選んでください',
  });
  String get reasonDomestic => _t({
    'ko': '국내 사진만 있어서 정리할 게 없어요. 설정에서 국내 사진도 켤 수 있어요',
    'en': 'Only home-country photos here. You can include them in settings',
    'ja': '国内写真だけなので整理するものがありません。設定で国内写真もオンにできます',
  });
  String get reasonPeriod => _t({
    'ko': '이 기간에는 사진이 없어요',
    'en': 'No photos in this period',
    'ja': 'この期間には写真がありません',
  });
  String get reasonNoPlace => _t({
    'ko': '위치를 아는 사진이 없어요. 사진을 눌러 직접 정해주세요',
    'en': 'No photos with a known place. Tap one to set it',
    'ja': '場所が分かる写真がありません。写真をタップして決めてください',
  });
  String get photoAccessDenied => _t({
    'ko': '사진 접근을 허용해야 앨범을 볼 수 있어요.',
    'en': 'Photo access is needed to see albums.',
    'ja': '写真へのアクセスを許可するとアルバムが見られます。',
  });
  String get noAlbums => _t({
    'ko': '앨범을 찾지 못했어요.',
    'en': 'No albums found.',
    'ja': 'アルバムが見つかりませんでした。',
  });
  String get noPhotosInAlbums => _t({
    'ko': '고른 앨범에 사진이 없어요.',
    'en': 'No photos in those albums.',
    'ja': '選んだアルバムに写真がありません。',
  });
  String get loadFailed => _t({
    'ko': '불러오지 못했어요. 다시 시도해주세요.',
    'en': 'Could not load. Try again.',
    'ja': '読み込めませんでした。もう一度お試しください。',
  });
  String videoCount(int n) =>
      _t({'ko': '영상 $n개', 'en': '$n videos', 'ja': '動画$n本'});
  String loadedCount(int n, [int videos = 0]) => videos > 0
      ? _t({
          'ko': '$n개 불러왔어요 (영상 $videos개 포함)',
          'en': 'Loaded $n items (incl. $videos videos)',
          'ja': '$n件読み込みました（動画$videos本含む）',
        })
      : _t({'ko': '$n장 불러왔어요', 'en': 'Loaded $n photos', 'ja': '$n枚読み込みました'});
  String albumsSelected(int n) =>
      _t({'ko': '앨범 $n개로 정리하기', 'en': 'Use $n albums', 'ja': 'アルバム$n件で整理する'});
  String domesticExcluded(int n) =>
      _t({'ko': '국내 $n장 제외', 'en': '$n home photos skipped', 'ja': '国内$n枚を除外'});
  String get coverNeedsPlace => _t({
    'ko': '위치가 정해진 사진만 표지로 쓸 수 있어요.',
    'en': 'Only placed photos can be a cover.',
    'ja': '場所が決まった写真だけ表紙に使えます。',
  });
  String get setCover =>
      _t({'ko': '⭐ 표지로 지정', 'en': '⭐ Set as cover', 'ja': '⭐ 表紙に設定'});
  String get stampCover =>
      _t({'ko': '나라 스탬프 대표 사진', 'en': 'Stamp cover photo', 'ja': 'スタンプの代表写真'});
  String get stampCoverHint => _t({
    'ko': '이 나라 사진 중 스탬프에 보일 대표 사진을 골라주세요.',
    'en': 'Pick the photo shown on this country stamp.',
    'ja': 'この国のスタンプに表示する写真を選んでください。',
  });
  String get photoMemo => _t({
    'ko': '이 사진에 마음 남기기',
    'en': 'Leave a note on this photo',
    'ja': 'この写真に気持ちを残す',
  });
  String get memoHint => _t({
    'ko': '그때의 마음을 적어보세요',
    'en': 'Write how it felt',
    'ja': 'その時の気持ちを書いてみてください',
  });
  String get tripMemo =>
      _t({'ko': '여행 마음 메모', 'en': 'Trip note', 'ja': '旅行の気持ちメモ'});
  String get cityMemo =>
      _t({'ko': '도시 마음 메모', 'en': 'City note', 'ja': '都市の気持ちメモ'});

  String get modeView => _t({'ko': '뷰모드', 'en': 'View', 'ja': '表示'});
  String get modeOrganize => _t({'ko': '정리모드', 'en': 'Organize', 'ja': '整理'});
  String get modeTravel => _t({'ko': '여행모드', 'en': 'Trip', 'ja': '旅行'});
  String get mapAlbum => _t({'ko': '지도 앨범', 'en': 'Map album', 'ja': '地図アルバム'});
  String get stampDelete =>
      _t({'ko': '스탬프 지우기', 'en': 'Delete stamp', 'ja': 'スタンプを削除'});
  String get stampDeleteTitle => _t({
    'ko': '스탬프를 지울까요?',
    'en': 'Delete this stamp?',
    'ja': 'スタンプを削除しますか？',
  });
  String stampDeleteBody(String name) => _t({
    'ko': '$name 스탬프가 지도와 스탬프 화면에서 사라져요. 정리된 폴더와 사진 파일은 그대로 유지돼요. 설정 > 스탬프 관리에서 다시 추가할 수 있어요.',
    'en': 'The $name stamp will disappear from the map and stamps. Organized folders and photo files stay as they are. You can add it back in Settings > Stamp manager.',
    'ja': '$name のスタンプが地図とスタンプ画面から消えます。整理済みフォルダと写真ファイルはそのまま残ります。設定 > スタンプ管理から再度追加できます。',
  });
  String stampDeleteManyBody(int n) => _t({
    'ko': '스탬프 $n개가 지도와 스탬프 화면에서 사라져요. 정리된 폴더와 사진 파일은 그대로 유지돼요. 설정 > 스탬프 관리에서 다시 추가할 수 있어요.',
    'en': '$n stamps will disappear from the map and stamps. Organized folders and photo files stay as they are. You can add them back in Settings > Stamp manager.',
    'ja': 'スタンプ $n 件が地図とスタンプ画面から消えます。整理済みフォルダと写真ファイルはそのまま残ります。設定 > スタンプ管理から再度追加できます。',
  });
  String get stampManager =>
      _t({'ko': '스탬프 관리', 'en': 'Stamp manager', 'ja': 'スタンプ管理'});
  String get stampManagerHint => _t({
    'ko': '지우거나 다시 추가해요. 정리된 폴더는 유지돼요',
    'en': 'Delete or add back stamps. Organized folders stay',
    'ja': '削除や再追加ができます。整理済みフォルダは残ります',
  });
  String get stampDeleteAll =>
      _t({'ko': '전체 지우기', 'en': 'Delete all', 'ja': 'すべて削除'});
  String get stampDeleteSelected =>
      _t({'ko': '선택 지우기', 'en': 'Delete selected', 'ja': '選択を削除'});
  String get stampRestoreAll => _t({
    'ko': '지운 스탬프 모두 다시 추가',
    'en': 'Add back all deleted stamps',
    'ja': '削除したスタンプをすべて再追加',
  });
  String get stampRestore =>
      _t({'ko': '다시 추가', 'en': 'Add back', 'ja': '再追加'});
  String get stampVisible =>
      _t({'ko': '표시 중', 'en': 'Shown', 'ja': '表示中'});
  String get stampHidden => _t({'ko': '지움', 'en': 'Deleted', 'ja': '削除済み'});
  String get stampNone => _t({
    'ko': '아직 스탬프가 없어요. 사진을 정리하면 나라 스탬프가 생겨요.',
    'en': 'No stamps yet. Organize photos to create country stamps.',
    'ja': 'まだスタンプがありません。写真を整理すると国スタンプができます。',
  });
  String get stampAllHidden => _t({
    'ko': '표시 중인 스탬프가 없어요. 설정 > 스탬프 관리에서 다시 추가할 수 있어요. 정리된 폴더와 사진은 그대로 있어요.',
    'en': 'No stamps are shown. Add them back in Settings > Stamp manager. Organized folders and photos stay as they are.',
    'ja': '表示中のスタンプがありません。設定 > スタンプ管理から再追加できます。整理済みフォルダと写真はそのままあります。',
  });
  String get countryStamps =>
      _t({'ko': '나라 스탬프', 'en': 'Country stamps', 'ja': '国のスタンプ'});
  String get cityList => _t({'ko': '도시', 'en': 'Cities', 'ja': '都市'});
  String get photoList => _t({'ko': '사진 목록', 'en': 'Photos', 'ja': '写真一覧'});
  String get tripsUnit => _t({'ko': '여행', 'en': 'trips', 'ja': '旅行'});
  String get citiesUnit => _t({'ko': '도시·지역', 'en': 'cities', 'ja': '都市・地域'});
  String get photosUnit => _t({'ko': '사진', 'en': 'photos', 'ja': '写真'});
  String get goOrganize => _t({
    'ko': '정리모드에서 사진 고르기',
    'en': 'Pick photos in Organize mode',
    'ja': '整理モードで写真を選ぶ',
  });
  String get viewEmpty => _t({
    'ko': '아직 보여줄 여행이 없어요.\n정리모드에서 앨범을 골라보세요.',
    'en': 'No trips to show yet.\nPick albums in Organize mode.',
    'ja': 'まだ旅行がありません。\n整理モードでアルバムを選んでください。',
  });
  String get folderComposition =>
      _t({'ko': '폴더 구성', 'en': 'Folder layout', 'ja': 'フォルダ構成'});
  String get resultPreview => _t({
    'ko': '이렇게 정리돼요',
    'en': 'Your trips will look like this',
    'ja': 'こんなふうに整理されます',
  });
  String get travelTemplate =>
      _t({'ko': '폴더 이름 틀', 'en': 'Folder name template', 'ja': 'フォルダ名の型'});
  String get travelCustomName =>
      _t({'ko': '직접 입력한 이름', 'en': 'Custom name', 'ja': '直接入力した名前'});
  String get travelModePageHint => _t({
    'ko':
        '여행 기간을 정해두면 그 기간에 찍은 사진은 아래 폴더로 모여요. 이름은 직접 쓰거나 틀을 골라 자동으로 만들 수 있어요.',
    'en':
        'Set a trip period and photos from then collect into this folder. Type a name or pick a template.',
    'ja': '旅行期間を決めると、その期間の写真がこのフォルダに集まります。名前は直接入力か型を選べます。',
  });
  String nightsDays(int n, int d) =>
      _t({'ko': '$n박 $d일', 'en': '$n nights · $d days', 'ja': '$n泊$d日'});
  String cityCountChip(int n) =>
      _t({'ko': '도시 $n곳', 'en': '$n cities', 'ja': '都市$nか所'});
  String get sortByDate =>
      _t({'ko': '촬영 날짜순', 'en': 'By date taken', 'ja': '撮影日順'});
  String get sortByCountry => _t({'ko': '나라순', 'en': 'By country', 'ja': '国順'});
  String get sortByCity => _t({'ko': '도시순', 'en': 'By city', 'ja': '都市順'});
  String get mapHint => _t({
    'ko':
        '지도를 핀치하거나 + / - 버튼으로 확대·축소하고, 드래그해서 이동할 수 있어요. 확대할수록 나라명과 주요 도시명이 자세히 나타나요. 위 나라 칩을 누르면 그 나라로 바로 확대돼요.',
    'en':
        'Pinch or use + / - to zoom, drag to move. Country chips zoom straight to that country.',
    'ja': 'ピンチや + / - で拡大・縮小、ドラッグで移動できます。国のチップを押すとその国へ拡大します。',
  });
  String get mapOffline => _t({
    'ko': '지도를 불러오지 못했어요. 인터넷 연결을 확인해주세요.',
    'en': 'Could not load the map. Check your connection.',
    'ja': '地図を読み込めませんでした。接続を確認してください。',
  });
  String get gpsOk => _t({'ko': 'GPS 확인', 'en': 'GPS ok', 'ja': 'GPS確認'});
  String collectedCount(int n, [int videos = 0]) => videos > 0
      ? _t({
          'ko': '$n개 수집 · 영상 $videos개',
          'en': '$n collected · $videos videos',
          'ja': '$n件収集 · 動画$videos本',
        })
      : _t({'ko': '$n장 수집', 'en': '$n collected', 'ja': '$n枚収集'});
  String tripTitle(String countries) => _t({
    'ko': '$countries 여행',
    'en': '$countries trip',
    'ja': '$countries旅行',
  });
  String photoCountChip(int n, [int videos = 0]) => videos > 0
      ? _t({
          'ko': '$n개 · 영상 $videos개',
          'en': '$n items · $videos videos',
          'ja': '$n件 · 動画$videos本',
        })
      : _t({'ko': '사진 $n장', 'en': '$n photos', 'ja': '写真$n枚'});
  // 0.5.22 해외 사용자 점검 (#27~#32)
  String get homeCountryNone => _t({
    'ko': '목록에 없음 (모든 나라를 해외로)',
    'en': 'Not listed (treat every country as abroad)',
    'ja': 'リストにない（すべての国を海外として扱う）',
  });
  String get homeCountrySearch =>
      _t({'ko': '나라 검색', 'en': 'Search country', 'ja': '国を検索'});
  String get homeCountryChooseBody => _t({
    'ko':
        '거주 국가를 골라 주세요. 이 나라 사진은 국내로 보고 기본 제외해요. 목록에 없으면 모든 나라를 해외로 볼 수 있어요. 나중에 설정에서도 바꿀 수 있어요.',
    'en':
        'Choose your home country. Photos from there count as domestic and are skipped by default. If it is not listed, every country can be treated as abroad. You can change this later in Settings.',
    'ja':
        '居住国を選んでください。この国の写真は国内として基本的に除きます。リストにない場合は、すべての国を海外として扱えます。あとで設定からも変更できます。',
  });
  String get departureDay =>
      _t({'ko': '출국일', 'en': 'Departure day', 'ja': '出国日'});
  String get returnDay => _t({'ko': '귀국일', 'en': 'Return day', 'ja': '帰国日'});
  String get classifyCancelled =>
      _t({'ko': '분류를 취소했어요', 'en': 'Sorting cancelled', 'ja': '分類をキャンセルしました'});
  String excludedTitle(int n) => _t({
    'ko': '정리에서 빠지는 $n개',
    'en': '$n item(s) will be skipped',
    'ja': '整理から外れる$n件',
  });
  String excludedReasonsLink(int n) => _t({
    'ko': '빠지는 $n개 이유 보기 ›',
    'en': 'See why $n item(s) are skipped ›',
    'ja': '外れる$n件の理由を見る ›',
  });
  String duplicateNamesNote(int n) => _t({
    'ko': '중복 파일명 $n종은 뒤에 (1) 붙여 저장돼요',
    'en': '$n duplicate file name(s) will be saved with (1) added',
    'ja': '重複するファイル名$n種類は末尾に(1)を付けて保存します',
  });
  String get organizeCancelledTitle => _t({
    'ko': '정리를 취소했어요',
    'en': 'Organizing cancelled',
    'ja': '整理をキャンセルしました',
  });
  String organizeCancelledNote(int done, int remaining) => _t({
    'ko': '이미 옮긴 $done장은 그대로 있고, 나머지 $remaining장은 옮기지 않았어요.',
    'en':
        '$done photo(s) already moved stay as they are. $remaining photo(s) were not moved.',
    'ja': 'すでに移動した$done枚はそのままです。残り$remaining枚は移動していません。',
  });
  String failedItemsTitle(int n) =>
      _t({'ko': '실패한 $n개', 'en': '$n failed item(s)', 'ja': '失敗した$n件'});
  String copiedOriginalsLeftTitle(int n) => _t({
    'ko': '복사는 됐지만 원본이 남은 $n개',
    'en': '$n copied item(s) whose originals remain',
    'ja': 'コピーできたが原本が残った$n件',
  });
  String get originalStillThere => _t({
    'ko': '원본이 그대로 있어요',
    'en': 'The original is still there',
    'ja': '原本がそのまま残っています',
  });
  String excludedItemsTitle(int n) =>
      _t({'ko': '정리에서 빠진 $n개', 'en': '$n skipped item(s)', 'ja': '整理から外れた$n件'});
  String moreItems(int n) =>
      _t({'ko': '… 외 $n개', 'en': '… and $n more', 'ja': '…ほか$n件'});
  String get retryFailedOnly => _t({
    'ko': '실패한 것만 다시 시도',
    'en': 'Retry failed items only',
    'ja': '失敗したものだけ再試行',
  });
  String copyFailedReason(Object error) => _t({
    'ko': '복사 실패: $error',
    'en': 'Copy failed: $error',
    'ja': 'コピー失敗: $error',
  });
  String get styleTitle => _t({'ko': '스타일', 'en': 'Style', 'ja': 'スタイル'});
  String get styleHint => _t({
    'ko': '바탕과 카드 모양이 바뀌어요. 로고는 그대로예요.',
    'en': 'Changes the background and card shapes. The logo stays the same.',
    'ja': '背景とカードの形が変わります。ロゴはそのままです。',
  });
  String get styleStamp =>
      _t({'ko': '종이 우표', 'en': 'Paper stamp', 'ja': '紙の切手'});
  String get styleClean =>
      _t({'ko': '깔끔한 스타일', 'en': 'Clean style', 'ja': 'シンプルなスタイル'});
  String get skinColorTitle =>
      _t({'ko': '스킨 색', 'en': 'Skin color', 'ja': 'スキンの色'});
  String get skinColorHint => _t({
    'ko': '버튼·칩·스위치 색이 함께 바뀌어요.',
    'en': 'Buttons, chips, and switches change color together.',
    'ja': 'ボタン・チップ・スイッチの色が一緒に変わります。',
  });
  String skinName(String id) => switch (id) {
    'deepPurple' =>
      _t({'ko': '짙은 보라', 'en': 'Deep purple', 'ja': '濃い紫'}),
    'charcoal' => _t({'ko': '차콜', 'en': 'Charcoal', 'ja': 'チャコール'}),
    'pink' => _t({'ko': '파스텔 핑크', 'en': 'Pastel pink', 'ja': 'パステルピンク'}),
    'green' => _t({'ko': '그린', 'en': 'Green', 'ja': 'グリーン'}),
    'blue' => _t({'ko': '블루', 'en': 'Blue', 'ja': 'ブルー'}),
    'purple' => _t({'ko': '라벤더', 'en': 'Lavender', 'ja': 'ラベンダー'}),
    'peach' => _t({'ko': '피치', 'en': 'Peach', 'ja': 'ピーチ'}),
    'vividBlue' => _t({'ko': '선명한 파랑', 'en': 'Vivid blue', 'ja': '鮮やかな青'}),
    'mono' => _t({'ko': '무채색', 'en': 'Monochrome', 'ja': 'モノクロ'}),
    'photo' => _t({'ko': '사진색', 'en': 'Photo tones', 'ja': '写真の色'}),
    _ => id,
  };
  String get navHome => _t({'ko': '홈', 'en': 'Home', 'ja': 'ホーム'});
  String get navMap => _t({'ko': '지도', 'en': 'Map', 'ja': '地図'});
  String get navFolders => _t({'ko': '폴더', 'en': 'Folders', 'ja': 'フォルダ'});
  String get navStamps => _t({'ko': '스탬프', 'en': 'Stamps', 'ja': 'スタンプ'});
  String countriesCount(int n) =>
      _t({'ko': '나라 $n', 'en': '$n countries', 'ja': '$nか国'});
  String get albumsOnMap =>
      _t({'ko': '지도에 기록된 앨범', 'en': 'Albums on the map', 'ja': '地図に記録されたアルバム'});
  String get noPhotosSelectedYet => _t({
    'ko': '아직 분류할 사진이 선택되지 않았어요.',
    'en': 'No photos selected yet.',
    'ja': 'まだ分類する写真が選ばれていません。',
  });
  String get videoOpenFailed => _t({
    'ko': '영상을 열 수 없어요.',
    'en': 'Could not open the video.',
    'ja': '動画を開けませんでした。',
  });
  String tripDateRange(DateTime a, DateTime b, int days) {
    final range = switch (lang) {
      'ko' => '${a.year}년 ${a.month}월 ${a.day}일 – ${b.month}월 ${b.day}일',
      'ja' => '${a.year}年${a.month}月${a.day}日 – ${b.month}月${b.day}日',
      _ => '${a.year}.${a.month}.${a.day} – ${b.year}.${b.month}.${b.day}',
    };
    return days > 0 ? '$range · ${nightsDays(days, days + 1)}' : range;
  }

  String get excludedOutsidePeriod => _t({
    'ko': '기간 밖이라 제외',
    'en': 'Skipped: outside the selected period',
    'ja': '期間外のため除外',
  });
  String get excludedSample => _t({
    'ko': '샘플이라 실제 파일 없음',
    'en': 'Skipped: sample with no real file',
    'ja': 'サンプルのため実ファイルがありません',
  });
  String get excludedNoTakenDate => _t({
    'ko': '촬영날짜 없음 (날짜 폴더에 넣을 수 없음)',
    'en': 'No capture date (cannot put it in a date folder)',
    'ja': '撮影日がありません（日付フォルダに入れられません）',
  });
  String get excludedDomestic => _t({
    'ko': '국내 사진이라 제외 (설정에서 포함 가능)',
    'en': 'Skipped: home-country photo (can include in Settings)',
    'ja': '国内写真のため除外（設定で含められます）',
  });
  String get excludedDomesticFarCity => _t({
    'ko': '국내 사진이라 제외 · 확인 필요 (가장 가까운 도시가 멀어요)',
    'en':
        'Skipped: home-country photo · needs review '
        '(nearest city is far away)',
    'ja': '国内写真のため除外・確認が必要（最も近い都市が遠いです）',
  });
  String farCityExcludedGroup(int n) => _t({
    'ko': '확인이 필요한 사진 $n장 — 여행 사진이면 포함해 주세요',
    'en': '$n photos need review — include them if they are trip photos',
    'ja': '確認が必要な写真$n枚 — 旅行写真なら含めてください',
  });
  String get includeAsTripPhoto => _t({
    'ko': '여행 사진으로 포함',
    'en': 'Include as trip photo',
    'ja': '旅行写真として含める',
  });
  String get includeAllAsTripPhotos =>
      _t({'ko': '모두 포함', 'en': 'Include all', 'ja': 'すべて含める'});
  String get excludedNoLocation => _t({
    'ko': '위치 없음 (GPS 없음, 추정도 안 됨)',
    'en': 'No location (no GPS and no suggestion)',
    'ja': '場所がありません（GPSなし、推定もなし）',
  });
  String excludedNoLocationInferred(String city, bool lowConfidence) => _t({
    'ko': '위치 없음 (추정: $city${lowConfidence ? ', 신뢰도 낮음' : ''}, 적용 안 됨)',
    'en':
        'No location (suggested: $city${lowConfidence ? ', low confidence' : ''}, not applied)',
    'ja': '場所がありません（推定: $city${lowConfidence ? '、信頼度低' : ''}、未適用）',
  });

  String gapLabel(Duration d) {
    if (d.inMinutes < 60) {
      return _t({
        'ko': '${d.inMinutes}분',
        'en': '${d.inMinutes} min',
        'ja': '${d.inMinutes}分',
      });
    }
    if (d.inHours < 48) {
      return _t({
        'ko': '${d.inHours}시간',
        'en': '${d.inHours} h',
        'ja': '${d.inHours}時間',
      });
    }
    final days = (d.inHours / 24).toStringAsFixed(d.inHours % 24 == 0 ? 0 : 1);
    return _t({'ko': '$days일', 'en': '$days days', 'ja': '$days日'});
  }

  String recommendSameAlbum(String inner) => _t({
    'ko': '같은 앨범 · $inner',
    'en': 'Same album · $inner',
    'ja': '同じアルバム · $inner',
  });
  String get recommendSameAlbumTrip => _t({
    'ko': '같은 앨범의 GPS 사진과 같은 여행으로 추정',
    'en': 'Inferred as the same trip as GPS photos in this album',
    'ja': '同じアルバムのGPS写真と同じ旅行として推定',
  });
  String recommendTimeNeighbors(String city, Duration gap) => _t({
    'ko': '앞뒤 GPS 사진이 모두 $city (가까운 사진과 ${gapLabel(gap)} 차이)',
    'en':
        'GPS photos before and after are both $city (${gapLabel(gap)} from the nearest)',
    'ja': '前後のGPS写真がどちらも$cityです（近い写真と${gapLabel(gap)}差）',
  });
  String recommendTimeMoving(
    String from,
    String to,
    String chosen,
    Duration gap,
  ) => _t({
    'ko': '$from→$to 이동 중, 촬영시간이 가까운 $chosen로 추정 (${gapLabel(gap)} 차이)',
    'en':
        'Moving from $from to $to; inferred as $chosen, closer in time (${gapLabel(gap)} away)',
    'ja': '$from→$toへ移動中、撮影時刻が近い$chosenとして推定（${gapLabel(gap)}差）',
  });
  String recommendTimeNearest(String city, Duration gap) => _t({
    'ko': '촬영시간이 가장 가까운 GPS 사진이 $city (${gapLabel(gap)} 차이)',
    'en': 'The nearest GPS photo in time is $city (${gapLabel(gap)} away)',
    'ja': '撮影時刻が最も近いGPS写真が$cityです（${gapLabel(gap)}差）',
  });
  String recommendFilenameCity(String city) => _t({
    'ko': '파일명에 "$city"',
    'en': 'File name contains "$city"',
    'ja': 'ファイル名に「$city」',
  });

  // --- 0.5.26 출시 점검 (#37 K-1~K-6, #38 S-1 자리) ---
  /// 앨범 전체가 상한보다 많아 최근 것만 불러왔을 때 (K-1).
  String albumTruncatedAll(int total, int loaded) => _t({
    'ko':
        '사진이 $total장이라 최근 $loaded장만 불러왔어요. '
        '오래된 여행은 기간을 골라 주세요.',
    'en':
        'There are $total photos, so only the latest $loaded were loaded. '
        'Pick a period for older trips.',
    'ja': '写真が$total枚あるため、最近の$loaded枚だけ読み込みました。'
        '古い旅行は期間を選んでください。',
  });

  /// 고른 기간 안에서도 상한을 넘었을 때 (K-1).
  String albumTruncatedPeriod(int total, int loaded) => _t({
    'ko':
        '이 기간에 사진이 $total장이라 최근 $loaded장만 불러왔어요. '
        '기간을 더 좁혀 주세요.',
    'en':
        'This period has $total photos, so only the latest $loaded were '
        'loaded. Please narrow the period.',
    'ja': 'この期間に写真が$total枚あるため、最近の$loaded枚だけ読み込みました。'
        '期間をさらに狭めてください。',
  });

  /// 기간을 골랐는데 그 기간에 사진이 없을 때 (K-1).
  String get noPhotosInPeriod => _t({
    'ko': '고른 기간에는 사진이 없어요. 기간을 바꿔 보세요.',
    'en': 'No photos in the selected period. Try another period.',
    'ja': '選んだ期間には写真がありません。期間を変えてみてください。',
  });

  /// 이동 모드 미리보기: 원본은 휴지통으로 (K-6, Android 11+).
  String get moveToTrashNote => _t({
    'ko': '원본은 영구 삭제가 아니라 휴지통으로 이동해요. 30일 안에 갤러리 휴지통에서 되살릴 수 있어요.',
    'en':
        'Originals go to the trash, not permanent deletion. '
        'You can restore them from the gallery trash within 30 days.',
    'ja': '原本は完全削除ではなくゴミ箱へ移動します。30日以内ならギャラリーのゴミ箱から戻せます。',
  });

  /// Android 10에서 원본 일괄 삭제가 안 돼 남았을 때 (K-3 대안 안내).
  String android10DeleteLeftNote(int n) => _t({
    'ko':
        'Android 10에서는 원본 $n장을 한 번에 지울 수 없어 그대로 남았어요. '
        '갤러리에서 직접 지워 주세요. 정리된 복사본은 안전해요.',
    'en':
        'On Android 10, $n originals could not be deleted in bulk and '
        'were left as-is. Please delete them in the gallery. '
        'The organized copies are safe.',
    'ja':
        'Android 10では原本$n枚をまとめて消せなかったため、そのまま残っています。'
        'ギャラリーで直接消してください。整理済みコピーは安全です。',
  });

  /// 사진 선택기로 고른 사진에서 위치를 못 읽었을 때 (K-5).
  String get pickerNoGpsTitle => _t({
    'ko': '고른 사진에서 위치를 읽을 수 없어요',
    'en': 'Could not read locations from the picked photos',
    'ja': '選んだ写真から位置を読み取れませんでした',
  });
  String get pickerNoGpsBody => _t({
    'ko':
        '사진 선택기로 고른 사진은 위치 정보가 지워진 사본일 수 있어요. '
        '사진 접근을 허용하고 앨범으로 불러오면 위치를 읽을 수 있어요.',
    'en':
        'Photos picked this way may be copies with location removed. '
        'Allow photo access and load by album to read locations.',
    'ja':
        'この方法で選んだ写真は、位置情報が消えたコピーの場合があります。'
        '写真へのアクセスを許可してアルバムから読み込むと位置を読めます。',
  });
  String get allowPhotoAccess => _t({
    'ko': '사진 접근 허용하기',
    'en': 'Allow photo access',
    'ja': '写真へのアクセスを許可',
  });
  String get pickerGrantedPickAlbum => _t({
    'ko': '허용됐어요. 이제 앨범으로 불러와 주세요.',
    'en': 'Allowed. Now load by album.',
    'ja': '許可されました。アルバムから読み込んでください。',
  });

  /// 개인정보처리방침 (S-1: URL 확정 전 자리).
  String get privacyPolicy => _t({
    'ko': '개인정보처리방침',
    'en': 'Privacy Policy',
    'ja': 'プライバシーポリシー',
  });
  String get privacyPolicyHint => _t({
    'ko': '사진·위치는 기기 안에서만 읽어요',
    'en': 'Photos and location are read on-device only',
    'ja': '写真・位置は端末内でのみ読み取ります',
  });
  String get logCopy => _t({
    'ko': '로그 복사 (문의용)',
    'en': 'Copy log (for support)',
    'ja': 'ログをコピー（問い合わせ用）',
  });
  String get logCopyHint => _t({
    'ko': '파일 이름과 위치는 가려서 복사해요',
    'en': 'File names and locations are masked',
    'ja': 'ファイル名と位置は伏せてコピーします',
  });
  String get logCopied => _t({
    'ko': '로그를 복사했어요',
    'en': 'Log copied',
    'ja': 'ログをコピーしました',
  });

  String get privacyPolicyComingSoon => _t({
    'ko': '개인정보처리방침 페이지를 준비 중이에요.',
    'en': 'The privacy policy page is being prepared.',
    'ja': 'プライバシーポリシーのページを準備中です。',
  });

  // --- 되돌리기 (#40) ---
  String get undoLast => _t({
    'ko': '마지막 정리 되돌리기',
    'en': 'Undo last organize',
    'ja': '最後の整理を取り消す',
  });
  String undoLastHint(String when, int n, bool move) => _t({
    'ko': '$when · ${move ? '이동' : '복사'} $n장',
    'en': '$when · ${move ? 'move' : 'copy'} $n photos',
    'ja': '$when · ${move ? '移動' : 'コピー'}$n枚',
  });
  String get undoNone => _t({
    'ko': '되돌릴 정리가 없어요',
    'en': 'Nothing to undo',
    'ja': '取り消せる整理がありません',
  });
  String get undoConfirmTitle => _t({
    'ko': '마지막 정리를 되돌릴까요?',
    'en': 'Undo the last organize?',
    'ja': '最後の整理を取り消しますか？',
  });
  String undoConfirmBody(int copies, int restore, bool move) => move
      ? _t({
          'ko':
              '원본 $restore장을 원래 위치로 복원하고, 정리 복사본 $copies장을 지워요. '
              '편집했거나 옮긴 복사본은 건너뛰어요.',
          'en':
              'Restore $restore originals to their original place and '
              'remove $copies organized copies. Edited or moved copies '
              'are skipped.',
          'ja':
              '原本$restore枚を元の場所に戻し、整理コピー$copies枚を消します。'
              '編集・移動したコピーはスキップします。',
        })
      : _t({
          'ko': '정리 복사본 $copies장만 지워요. 원본은 그대로예요. 편집했거나 옮긴 복사본은 건너뛰어요.',
          'en':
              'Remove only the $copies organized copies. Originals stay '
              'as they are. Edited or moved copies are skipped.',
          'ja': '整理コピー$copies枚だけ消します。原本はそのままです。編集・移動したコピーはスキップします。',
        });
  String get undoFreeNote => _t({
    'ko': '되돌린 사진은 다시 정리해도 무료 장수가 줄지 않아요.',
    'en': 'Re-organizing undone photos will not use your free count again.',
    'ja': '取り消した写真を再度整理しても無料枚数は減りません。',
  });
  String get undoing => _t({
    'ko': '되돌리는 중…',
    'en': 'Undoing…',
    'ja': '取り消し中…',
  });
  String undoResultBody({
    required int removed,
    required int restored,
    required int restoredNew,
    required int edited,
    required int missing,
    required int failed,
    int keptNoOriginal = 0,
    int keptNoCreator = 0,
    int keptUnknown = 0,
    int cleanedFolders = 0,
  }) {
    final parts = <String>[
      _t({
        'ko': '복사본 $removed장 지움',
        'en': 'Removed $removed copies',
        'ja': 'コピー$removed枚を削除',
      }),
      if (restored > 0)
        _t({
          'ko': '원본 $restored장 복원',
          'en': 'Restored $restored originals',
          'ja': '原本$restored枚を復元',
        }),
      if (restoredNew > 0)
        _t({
          'ko': '휴지통 기간이 지나 새 파일로 복원 $restoredNew장',
          'en': '$restoredNew restored as new files (trash period passed)',
          'ja': 'ゴミ箱期間を過ぎて新規ファイルで復元$restoredNew枚',
        }),
      if (edited > 0)
        _t({
          'ko': '편집돼 남긴 복사본 $edited장',
          'en': '$edited edited copies kept',
          'ja': '編集済みのため残したコピー$edited枚',
        }),
      if (missing > 0)
        _t({
          'ko': '이미 없어 건너뜀 $missing장',
          'en': '$missing already gone, skipped',
          'ja': 'すでに無いためスキップ$missing枚',
        }),
      if (keptNoOriginal > 0)
        _t({
          'ko': '원본이 없어 남긴 복사본 $keptNoOriginal장',
          'en': '$keptNoOriginal copies kept (original not found)',
          'ja': '原本が無いため残したコピー$keptNoOriginal枚',
        }),
      if (keptNoCreator > 0)
        _t({
          'ko': '기록이 지난 사진이라 남김 $keptNoCreator장',
          'en': '$keptNoCreator kept (organize record expired)',
          'ja': '履歴期間を過ぎたため残した$keptNoCreator枚',
        }),
      if (keptUnknown > 0)
        _t({
          'ko': '사진 접근 권한이 부족해 확인 못 하고 남긴 복사본 $keptUnknown장. '
              '설정에서 모든 사진 접근을 허용한 뒤 다시 복구해 주세요.',
          'en': '$keptUnknown copies kept because photo access was not '
              'enough to check them. Allow access to all photos, then '
              'restore again.',
          'ja': '写真へのアクセス権限が不足し確認できず残したコピー$keptUnknown枚。'
              'すべての写真へのアクセスを許可してから再度復元してください。',
        }),
      if (cleanedFolders > 0)
        _t({
          'ko': '빈 폴더 $cleanedFolders곳 정리',
          'en': 'Cleaned up $cleanedFolders empty folders',
          'ja': '空のフォルダ$cleanedFolders件を整理',
        }),
      if (failed > 0)
        _t({
          'ko': '실패 $failed장 (다시 눌러 재시도할 수 있어요)',
          'en': '$failed failed (tap again to retry)',
          'ja': '失敗$failed枚（もう一度押すと再試行できます）',
        }),
    ];
    return parts.join('\n');
  }

  String get undoRefusedNote => _t({
    'ko': '복원 동의를 취소해서 복사본은 그대로 뒀어요. 사진은 사라지지 않았어요.',
    'en':
        'Restore was cancelled, so copies were kept. No photos were lost.',
    'ja': '復元をキャンセルしたためコピーはそのままです。写真は消えていません。',
  });
  String get undoFolderPermissionNote => _t({
    'ko': '지정 폴더 권한이 없어 되돌릴 수 없어요. 설정에서 폴더를 다시 지정해 주세요.',
    'en':
        'Folder permission is missing, so undo is not possible. '
        'Please pick the folder again in settings.',
    'ja': 'フォルダ権限が無いため取り消せません。設定でフォルダを選び直してください。',
  });
  String get undoPhotoAccessNote => _t({
    'ko': '사진 접근이 일부만 허용돼 있어 원본과 정리 복사본을 확인할 수 없어요. '
        '이 상태로 복구하면 폴더가 그대로 남을 수 있어 중단했어요. '
        '휴대폰 설정 > 앱 > PinPiece > 권한에서 모든 사진 접근을 허용한 뒤 '
        '다시 복구해 주세요.',
    'en': 'Only some photos are accessible, so originals and organized '
        'copies cannot be checked. Restoring now could leave folders '
        'behind, so it was stopped. Allow access to all photos in '
        'Settings > Apps > PinPiece > Permissions, then restore again.',
    'ja': '一部の写真にしかアクセスできないため、原本と整理コピーを確認できません。'
        'このまま復元するとフォルダが残ることがあるため中止しました。'
        '設定 > アプリ > PinPiece > 権限ですべての写真へのアクセスを許可してから'
        '再度復元してください。',
  });
  String get undoStorageFullNote => _t({
    'ko': '저장 공간이 부족해 원본을 다시 복사할 수 없어요. 공간을 비우고 다시 시도해 주세요.',
    'en':
        'Not enough storage to copy originals back. '
        'Free up space and try again.',
    'ja': '容量不足で原本をコピーし直せません。空き容量を作って再試行してください。',
  });
  String get undoHistory => _t({
    'ko': '정리 기록 · 폴더 골라 복구',
    'en': 'Organize history · restore by folder',
    'ja': '整理履歴・フォルダを選んで復元',
  });
  String get undoHistoryHint => _t({
    'ko': '앱을 껐다 켜도 최근 5회·30일 기록이 남아요',
    'en': 'History stays after restarting the app (last 5 runs, 30 days)',
    'ja': 'アプリを再起動しても直近5回・30日の履歴が残ります',
  });
  String get undoPickFolders => _t({
    'ko': '복구할 폴더 고르기',
    'en': 'Choose folders to restore',
    'ja': '復元するフォルダを選ぶ',
  });
  String get undoRestore => _t({
    'ko': '복구하기',
    'en': 'Restore',
    'ja': '復元する',
  });
  String get undoLatestOnlyNote => _t({
    'ko': '최신 정리부터 차례로 복구할 수 있어요. 위 기록을 먼저 복구해 주세요.',
    'en': 'Restore the newest organize first, then this one becomes available.',
    'ja': '最新の整理から順に復元できます。上の履歴を先に復元してください。',
  });
  String get undoDoneLabel => _t({
    'ko': '복구 완료',
    'en': 'Restored',
    'ja': '復元済み',
  });
  String undoRecordSummary(String when, int n, bool move) => _t({
    'ko': '$when · ${move ? '이동' : '복사'} · 복구할 사진 $n장',
    'en': '$when · ${move ? 'move' : 'copy'} · $n photos to restore',
    'ja': '$when・${move ? '移動' : 'コピー'}・復元対象$n枚',
  });
  String undoSelectedFolders(String names) => _t({
    'ko': '선택한 폴더: $names',
    'en': 'Selected folders: $names',
    'ja': '選択したフォルダ: $names',
  });
  /// [trash30]: 지운 복사본이 휴지통에 30일 보관되는 경우
  /// (Android 11 이상 + 기본 사진 폴더)인지. 아니면 바로 지워지므로
  /// 되살릴 수 없다고 안내한다 (N-2).
  String undoFolderConfirmBody(
    String folderNames,
    int files,
    int restore, {
    required bool trash30,
  }) => _t({
    'ko':
        '$folderNames 폴더에서 PinPiece가 만든 사진 $files장을 지우고, '
        '이동했던 원본 $restore장을 원래 앨범으로 돌려놓아요. '
        '원본이 없거나 편집한 사진은 지우지 않고 남겨요. '
        '${trash30 ? '지운 사진은 휴지통에 30일 보관돼요.' : '지운 사진은 되살릴 수 없어요. 원본이 있는 것만 지워요.'}',
    'en':
        'Remove $files photos PinPiece created in $folderNames and '
        'return $restore moved originals to their albums. Photos whose '
        'original is missing or that were edited are kept. '
        '${trash30 ? 'Removed photos stay in the trash for 30 days.' : 'Removed photos cannot be brought back. Only photos whose original exists are removed.'}',
    'ja':
        '$folderNames フォルダでPinPieceが作った写真$files枚を消し、'
        '移動した原本$restore枚を元のアルバムに戻します。'
        '原本が無い写真や編集した写真は消さずに残します。'
        '${trash30 ? '消した写真はゴミ箱に30日保管されます。' : '消した写真は戻せません。原本があるものだけ消します。'}',
  });
  String get undoAllFolders => _t({
    'ko': '전체 폴더 복구',
    'en': 'Restore all folders',
    'ja': '全フォルダを復元',
  });
  String undoFolderSummary(int files, int restore) => _t({
    'ko': '복구할 사진 $files장 · 원래 앨범으로 돌릴 원본 $restore장',
    'en': '$files photos · $restore originals to return',
    'ja': '復元対象$files枚・元のアルバムに戻す原本$restore枚',
  });
  String get interruptedOrganizeNote => _t({
    'ko': '중단된 정리가 있어요. 설정에서 되돌릴 수 있어요.',
    'en': 'An organize run was interrupted. You can undo it in settings.',
    'ja': '中断された整理があります。設定から取り消せます。',
  });
}
