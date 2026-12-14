/// 한국어 나라명 -> ISO 3166-1 alpha-2 코드.
const Map<String, String> kCountryIso = {
  '괌': 'GU',
  '그리스': 'GR',
  '남아프리카공화국': 'ZA',
  '네덜란드': 'NL',
  '네팔': 'NP',
  '노르웨이': 'NO',
  '뉴질랜드': 'NZ',
  '대만': 'TW',
  '덴마크': 'DK',
  '독일': 'DE',
  '라오스': 'LA',
  '라트비아': 'LV',
  '루마니아': 'RO',
  '룩셈부르크': 'LU',
  '리투아니아': 'LT',
  '마카오': 'MO',
  '말레이시아': 'MY',
  '멕시코': 'MX',
  '모나코': 'MC',
  '모로코': 'MA',
  '몰디브': 'MV',
  '몰타': 'MT',
  '몽골': 'MN',
  '미국': 'US',
  '미얀마': 'MM',
  '베트남': 'VN',
  '벨기에': 'BE',
  '볼리비아': 'BO',
  '북마리아나제도': 'MP',
  '불가리아': 'BG',
  '브라질': 'BR',
  '스리랑카': 'LK',
  '스웨덴': 'SE',
  '스위스': 'CH',
  '스페인': 'ES',
  '슬로바키아': 'SK',
  '슬로베니아': 'SI',
  '싱가포르': 'SG',
  '아랍에미리트': 'AE',
  '아르헨티나': 'AR',
  '아이슬란드': 'IS',
  '아일랜드': 'IE',
  '에스토니아': 'EE',
  '영국': 'GB',
  '오스트리아': 'AT',
  '우즈베키스탄': 'UZ',
  '이스라엘': 'IL',
  '이집트': 'EG',
  '이탈리아': 'IT',
  '인도': 'IN',
  '인도네시아': 'ID',
  '일본': 'JP',
  '조지아': 'GE',
  '중국': 'CN',
  '짐바브웨': 'ZW',
  '체코': 'CZ',
  '칠레': 'CL',
  '카자흐스탄': 'KZ',
  '카타르': 'QA',
  '캄보디아': 'KH',
  '캐나다': 'CA',
  '케냐': 'KE',
  '콜롬비아': 'CO',
  '쿠바': 'CU',
  '크로아티아': 'HR',
  '탄자니아': 'TZ',
  '태국': 'TH',
  '튀니지': 'TN',
  '튀르키예': 'TR',
  '페루': 'PE',
  '포르투갈': 'PT',
  '폴란드': 'PL',
  '프랑스': 'FR',
  '피지': 'FJ',
  '핀란드': 'FI',
  '필리핀': 'PH',
  '한국': 'KR',
  '헝가리': 'HU',
  '호주': 'AU',
  '홍콩': 'HK',
};

/// 한국어 나라명에 대한 국기 이모지.
///
/// [kCountryIso]에 없는 나라면 빈 문자열을 반환한다.
/// 폴더명에 붙여 쓰는 용도라, 모르는 나라에 임의의 깃발을 붙이지 않는다.
String flagEmoji(String koreanCountry) {
  final iso = kCountryIso[koreanCountry];
  if (iso == null || iso.length != 2) return '';
  const regionalA = 0x1F1E6; // 🇦
  final first = iso.codeUnitAt(0);
  final second = iso.codeUnitAt(1);
  if (first < 0x41 || first > 0x5A || second < 0x41 || second > 0x5A) {
    return '';
  }
  return String.fromCharCodes([
    regionalA + (first - 0x41),
    regionalA + (second - 0x41),
  ]);
}
