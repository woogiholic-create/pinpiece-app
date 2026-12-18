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
  String get pickAlbums => _t({'ko': '앨범 고르기', 'en': 'Pick albums'});
  String get closeSample => _t({'ko': '샘플 닫기', 'en': 'Close sample'});
  String get periodAll => _t({'ko': '전체 기간', 'en': 'All time'});
  String get period7 => _t({'ko': '지난 7일', 'en': 'Last 7 days'});
  String get period30 => _t({'ko': '지난 1달', 'en': 'Last month'});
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
  String get countriesUnit => _t({'ko': '개 나라', 'en': 'countries'});
  String get showRoute => _t({'ko': '이동 경로', 'en': 'Route'});
  String get tapHint =>
      _t({'ko': '눌러서 크게 보기 · 길게 눌러 표지', 'en': 'Tap to view · hold for cover'});
  String get folderNameTitle => _t({'ko': '폴더 이름', 'en': 'Folder name'});
  String get folderNameHint => _t({
    'ko': '누른 순서대로 폴더 이름이 이어져요. 다시 누르면 빠져요.',
    'en': 'Tap parts in order to build the name. Tap again to remove.',
  });
  String get partDate => _t({'ko': '날짜', 'en': 'Date'});
  String get partFlag => _t({'ko': '국기', 'en': 'Flag'});
  String get partCountry => _t({'ko': '나라', 'en': 'Country'});
  String get partCity => _t({'ko': '도시', 'en': 'City'});
  String get resetDefault => _t({'ko': '기본으로', 'en': 'Reset', 'ja': 'デフォルト'});
  String countOnly(int n) => _t({'ko': '$n장', 'en': '$n photos', 'ja': '$n枚'});
  String get nestInCountry =>
      _t({'ko': '나라 폴더 안에 넣기', 'en': 'Put inside country folder'});
  String get galleryPreview =>
      _t({'ko': '갤러리에서 이렇게 보여요', 'en': 'How it looks in your gallery'});
  String get travelMode => _t({'ko': '여행 모드', 'en': 'Trip mode'});
  String get travelModeHint => _t({
    'ko': '여행 기간과 폴더 이름을 정해두면, 그 기간 사진은 그 폴더로 모여요.',
    'en': 'Set a trip period and folder name; photos from then go there.',
  });
  String get travelModeSet => _t({'ko': '여행 모드 정하기', 'en': 'Set trip mode'});
  String get edit => _t({'ko': '수정', 'en': 'Edit'});
  String get turnOff => _t({'ko': '끄기', 'en': 'Turn off'});
  String get travelFolderName => _t({'ko': '폴더 이름', 'en': 'Folder name'});
  String get travelFolderHint => _t({
    'ko': '예: 26.12_🇳🇿_뉴질랜드 가족여행',
    'en': 'e.g. 26.12_New Zealand trip',
  });
  String get travelModeSaved =>
      _t({'ko': '여행 모드를 정했어요', 'en': 'Trip mode saved'});
  String travelModeCount(int n) =>
      _t({'ko': '해당 사진 $n장', 'en': '$n photos match'});
  String get settings => _t({'ko': '설정', 'en': 'Settings'});
  String get uiLang => _t({'ko': '앱 언어', 'en': 'App language'});
  String get includeDomestic =>
      _t({'ko': '국내 사진도 정리하기', 'en': 'Include home-country photos'});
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
  String get includeDomesticHint => _t({
    'ko': '끄면 국내 사진은 빼고 정리해요. 직접 고른 사진은 항상 정리해요.',
    'en': 'Off skips home photos. Hand-picked photos are always included.',
  });
  String get developerMenu => _t({'ko': '앱 정보', 'en': 'About', 'ja': 'アプリ情報'});
  String get lifetimeTitle =>
      _t({'ko': '평생 이용권 (한 번 결제)', 'en': 'Lifetime pass (one payment)'});
  String get lifetimeBody => _t({
    'ko': '광고 없이, 장수 제한 없이 평생 쓸 수 있어요.',
    'en': 'No ads, no photo limit, forever.',
  });
  String get lifetimeOwned =>
      _t({'ko': '평생 이용권 사용 중', 'en': 'Lifetime pass active'});
  String freeRemaining(int n) => _t({
    'ko': '무료로 ${n < 0 ? 0 : n}장 더 정리할 수 있어요',
    'en': '${n < 0 ? 0 : n} free photos left',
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
  String get previewTitle =>
      _t({'ko': '이대로 정리할까요?', 'en': 'Organize like this?'});
  String get organizeConfirm => _t({'ko': '이대로 정리', 'en': 'Organize'});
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

  String get resultTitle => _t({'ko': '정리 결과', 'en': 'Result'});
  String doneBody(int done, int failed) => _t({
    'ko': '$done장 정리했어요${failed > 0 ? ', $failed장은 못 했어요' : ''}',
    'en': 'Organized $done photos${failed > 0 ? ', $failed failed' : ''}',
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
  });
  String get ok => _t({'ko': '확인', 'en': 'OK'});
  String get cancel => _t({'ko': '취소', 'en': 'Cancel'});
  String get save => _t({'ko': '저장', 'en': 'Save'});
  String get reasonNoPhotos =>
      _t({'ko': '앨범이나 사진을 먼저 골라주세요', 'en': 'Pick albums or photos first'});
  String get reasonSample => _t({
    'ko': '샘플은 정리할 수 없어요. 내 사진을 골라보세요',
    'en': 'Samples cannot be organized. Pick your photos',
  });
  String get reasonDomestic => _t({
    'ko': '국내 사진만 있어서 정리할 게 없어요. 설정에서 국내 사진도 켤 수 있어요',
    'en': 'Only home-country photos here. You can include them in settings',
  });
  String get reasonPeriod =>
      _t({'ko': '이 기간에는 사진이 없어요', 'en': 'No photos in this period'});
  String get reasonNoPlace => _t({
    'ko': '위치를 아는 사진이 없어요. 사진을 눌러 직접 정해주세요',
    'en': 'No photos with a known place. Tap one to set it',
  });
  String get photoAccessDenied => _t({
    'ko': '사진 접근을 허용해야 앨범을 볼 수 있어요.',
    'en': 'Photo access is needed to see albums.',
  });
  String get noAlbums => _t({'ko': '앨범을 찾지 못했어요.', 'en': 'No albums found.'});
  String get noPhotosInAlbums =>
      _t({'ko': '고른 앨범에 사진이 없어요.', 'en': 'No photos in those albums.'});
  String get loadFailed =>
      _t({'ko': '불러오지 못했어요. 다시 시도해주세요.', 'en': 'Could not load. Try again.'});
  String videoCount(int n) =>
      _t({'ko': '영상 $n개', 'en': '$n videos', 'ja': '動画$n本'});
  String loadedCount(int n, [int videos = 0]) => videos > 0
      ? _t({
          'ko': '$n개 불러왔어요 (영상 $videos개 포함)',
          'en': 'Loaded $n items (incl. $videos videos)',
          'ja': '$n件読み込みました（動画$videos本含む）',
        })
      : _t({'ko': '$n장 불러왔어요', 'en': 'Loaded $n photos'});
  String albumsSelected(int n) =>
      _t({'ko': '앨범 $n개로 정리하기', 'en': 'Use $n albums'});
  String domesticExcluded(int n) =>
      _t({'ko': '국내 $n장 제외', 'en': '$n home photos skipped'});
  String get coverNeedsPlace => _t({
    'ko': '위치가 정해진 사진만 표지로 쓸 수 있어요.',
    'en': 'Only placed photos can be a cover.',
  });
  String get setCover => _t({'ko': '⭐ 표지로 지정', 'en': '⭐ Set as cover'});
  String get stampCover =>
      _t({'ko': '나라 스탬프 대표 사진', 'en': 'Stamp cover photo', 'ja': 'スタンプの代表写真'});
  String get stampCoverHint => _t({
    'ko': '이 나라 사진 중 스탬프에 보일 대표 사진을 골라주세요.',
    'en': 'Pick the photo shown on this country stamp.',
    'ja': 'この国のスタンプに表示する写真を選んでください。',
  });
  String get photoMemo =>
      _t({'ko': '이 사진에 마음 남기기', 'en': 'Leave a note on this photo'});
  String get memoHint => _t({'ko': '그때의 마음을 적어보세요', 'en': 'Write how it felt'});
  String get tripMemo => _t({'ko': '여행 마음 메모', 'en': 'Trip note'});
  String get cityMemo => _t({'ko': '도시 마음 메모', 'en': 'City note'});

  String get modeView => _t({'ko': '뷰모드', 'en': 'View', 'ja': '表示'});
  String get modeOrganize => _t({'ko': '정리모드', 'en': 'Organize', 'ja': '整理'});
  String get modeTravel => _t({'ko': '여행모드', 'en': 'Trip', 'ja': '旅行'});
  String get mapAlbum => _t({'ko': '지도 앨범', 'en': 'Map album', 'ja': '地図アルバム'});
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
}
