String _normalizeCatalogLabel(String raw) {
  return raw
      .replaceAll(RegExp(r'[\u200d\u200e\u200f\ufeff]'), '')
      .replaceAll('\u200c', ' ')
      .replaceAll('ي', 'ی')
      .replaceAll('ى', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('ة', 'ه')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
}

const Map<String, String> _genreEnByNormalized = <String, String>{
  'کمدی': 'Comedy',
  'اکشن': 'Action',
  'عاشقانه': 'Romance',
  'ترسناک': 'Horror',
  'علمی تخیلی': 'Sci-Fi',
  'اخر الزمانی': 'Post-Apocalyptic',
  'اخرالزمانی': 'Post-Apocalyptic',
  'انیمیشن': 'Animation',
  'انیمه': 'Anime',
  'تاریخی': 'History',
  'درام': 'Drama',
  'مستند': 'Documentary',
  'قدیمی ایرانی': 'Classic Iranian',
  'برنامه تلوزیونی': 'TV Show',
  'برنامه تلویزیونی': 'TV Show',
  'وسترن': 'Western',
  'موزیک': 'Music',
  '250 برتر تاریخ': 'Top 250',
  'نوستالژی': 'Nostalgia',
  'اجتماعی': 'Social',
  'هندی': 'Indian',
  'کلاسیک': 'Classic',
  'جنایی': 'Crime',
  'جنگی': 'War',
  'خانوادگی': 'Family',
  'زندگی نامه': 'Biography',
  'زندگینامه': 'Biography',
  'ماجراجویی': 'Adventure',
  'معمایی': 'Mystery',
  'ورزشی': 'Sports',
  'فانتزی': 'Fantasy',
  'هیجان انگیز': 'Thriller',
  'مسابقات ورزشی': 'Sports Events',
  'کشتی کج': 'Wrestling',
};

const Map<String, String> _countryEnByNormalized = <String, String>{
  'کره جنوبی': 'South Korea',
  'هندوستان': 'India',
  'هند': 'India',
  'ترکیه': 'Turkey',
  'ایران': 'Iran',
  'چین': 'China',
  'تایلند': 'Thailand',
  'تایوان': 'Taiwan',
  'ژاپن': 'Japan',
  'المان': 'Germany',
  'اسپانیا': 'Spain',
  'استرالیا': 'Australia',
  'امریکا': 'USA',
  'انگلستان': 'UK',
  'ایتالیا': 'Italy',
  'برزیل': 'Brazil',
  'بلژیک': 'Belgium',
  'پاکستان': 'Pakistan',
  'دانمارک': 'Denmark',
  'روسیه': 'Russia',
  'سوئد': 'Sweden',
  'سوئیس': 'Switzerland',
  'فرانسه': 'France',
  'کانادا': 'Canada',
  'کلمبیا': 'Colombia',
  'لبنان': 'Lebanon',
  'مجارستان': 'Hungary',
  'مکزیک': 'Mexico',
  'نروژ': 'Norway',
  'نیوزیلند': 'New Zealand',
  'هنگ کنگ': 'Hong Kong',
  'سایر': 'Other',
};

/// Returns the English display label for a Delfan genre name when
/// [isPersian] is false; falls back to [rawName] for unknown values.
String localizeGenreName(String rawName, {required bool isPersian}) {
  if (isPersian || rawName.trim().isEmpty) {
    return rawName;
  }
  return _genreEnByNormalized[_normalizeCatalogLabel(rawName)] ?? rawName;
}

/// Returns the English display label for a Delfan country name when
/// [isPersian] is false; falls back to [rawName] for unknown values.
String localizeCountryName(String rawName, {required bool isPersian}) {
  if (isPersian || rawName.trim().isEmpty) {
    return rawName;
  }
  return _countryEnByNormalized[_normalizeCatalogLabel(rawName)] ?? rawName;
}
