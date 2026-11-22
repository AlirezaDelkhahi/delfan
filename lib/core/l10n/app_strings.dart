class AppStrings {
  const AppStrings(this.locale);

  final String locale;

  bool get isFa => locale.toLowerCase() == 'fa';

  String tr(String en, String fa) => isFa ? fa : en;

  String get appTitle => tr('Delfan Linux', 'دلفان لینوکس');
  String get navHome => tr('Home', 'ویترین');
  String get navMovies => tr('Movies', 'فیلم‌ها');
  String get navSeries => tr('Series', 'سریال‌ها');
  String get navSearch => tr('Search', 'جستجو');
  String get navFavorites => tr('Favorites', 'علاقه‌مندی‌ها');
  String get navSettings => tr('Settings', 'تنظیمات');

  String get searchPlaceholder =>
      tr('Search movies, series, actors...', 'جستجوی فیلم، سریال، بازیگر...');
  String get login => tr('Sign In', 'ورود به حساب');
  String get logout => tr('Sign Out', 'خروج از حساب');
  String get vipBadge => tr('VIP', 'اشتراک ویژه');
  String get guestBadge => tr('Guest', 'مهمان');
  String get freeAccountBadge => tr('Free Account', 'حساب عادی');

  String get vpnBlockedTitle => tr(
    'Access blocked by server (VPN / Proxy detected)',
    'دسترسی توسط سرور مسدود شده است (فیلترشکن یا پروکسی فعال است)',
  );
  String get vpnBlockedSubtitle => tr(
    'Disable your VPN or proxy and click Retry.',
    'لطفاً فیلترشکن یا پروکسی خود را خاموش کرده و دوباره تلاش کنید.',
  );
  String get retry => tr('Retry', 'تلاش مجدد');

  String get continueWatching => tr('Continue Watching', 'ادامه تماشا');
  String get featuredSection => tr('Featured & Special', 'ویژه دلفان');
  String get updatedSeriesSection =>
      tr('Updated Series', 'سریال‌های بروزشده');
  String get newMoviesSection => tr('New Movies', 'جدیدترین فیلم‌ها');
  String get newSeriesSection => tr('New Series', 'جدیدترین سریال‌ها');
  String get nostalgySection => tr('Nostalgia & Classics', 'نوستالژی و خاطره');
  String get collectionsSection => tr('Collections', 'کالکشن‌ها');

  String get originFilterLabel => tr('Origin', 'کشور سازنده');
  String get audioFilterLabel => tr('Audio / Sub', 'صدا / زیرنویس');
  String get originAll => tr('All Origins', 'همه');
  String get originForeign => tr('Foreign', 'خارجی');
  String get originIranian => tr('Iranian', 'ایرانی');

  String get dubAll => tr('All Audio', 'همه');
  String get dubDubbed => tr('Dubbed', 'دوبله فارسی');
  String get dubSubbed => tr('Subtitled', 'زیرنویس');
  String get dubNoSub => tr('Original', 'زبان اصلی');

  String get loadMore => tr('Load More', 'نمایش بیشتر');
  String get noResults => tr('No items found.', 'موردی یافت نشد.');

  String get advancedFilters => tr('Advanced Filters', 'فیلترهای پیشرفته');
  String get resetFilters => tr('Reset Filters', 'پاکسازی فیلترها');
  String get applySearch => tr('Search', 'جستجو');
  String get exactMatch => tr('Exact Title Match', 'جستجوی دقیق عنوان');
  String get minImdb => tr('Min IMDb', 'حداقل امتیاز IMDb');
  String get yearFrom => tr('Year From', 'از سال');
  String get yearTo => tr('Year To', 'تا سال');
  String get genreLabel => tr('Genre', 'ژانر');
  String get countryLabel => tr('Country', 'کشور');

  String get sortByLabel => tr('Sort By', 'مرتب‌سازی');
  String get defaultSort => tr('Default Order', 'پیش‌فرض');
  String get sortYearNew => tr('Year (Newest)', 'سال (جدیدترین)');
  String get sortYearOld => tr('Year (Oldest)', 'سال (قدیمی‌ترین)');
  String get sortImdbHigh => tr('IMDb (Highest)', 'امتیاز IMDb (بیشترین)');
  String get sortImdbLow => tr('IMDb (Lowest)', 'امتیاز IMDb (کمترین)');
  String get sortNewest => tr('Recently Added', 'جدیدترین‌ها');
  String get sortOldest => tr('Oldest Added', 'قدیمی‌ترین‌ها');

  String get seriesStatusLabel => tr('Series Status', 'وضعیت سریال');
  String get statusAll => tr('Any Status', 'همه وضعیت‌ها');
  String get statusOngoing => tr('Ongoing', 'در حال پخش');
  String get statusEnded => tr('Ended', 'پایان یافته');
  String get statusCanceled => tr('Canceled', 'کنسل شده');

  String get viewDetails => tr('View Details', 'مشاهده جزئیات');
  String get playBuiltin => tr('Play (Built-in)', 'پخش در برنامه');
  String get openInVlc => tr('Open in VLC', 'پخش در VLC');
  String get openInMpv => tr('Open in mpv', 'پخش در mpv');
  String get openInCustom => tr('Open in Custom Player', 'پخش در پلیر دلخواه');
  String get watchTrailer => tr('Watch Trailer', 'تماشای تیزر');
  String get seasonsLabel => tr('Seasons', 'فصل‌ها');
  String get qualitiesEpisodesLabel =>
      tr('Episodes & Qualities', 'قسمت‌ها و کیفیت‌ها');
  String get subtitleLabel => tr('Subtitle', 'زیرنویس');
  String get noSubtitle => tr('No Subtitle', 'بدون زیرنویس');
  String get subtitleOff => tr('Off', 'غیرفعال');
  String get noSubtitlesAvailable =>
      tr('No subtitles available', 'زیرنویسی موجود نیست');
  String get externalSubtitleTag => tr('External', 'خارجی');
  String get relatedTitles => tr('Related Titles', 'عناوین مشابه');
  String get castLabel => tr('Cast & Crew', 'بازیگران و عوامل');
  String get watchedTag => tr('Watched', 'دیده‌شده');
  String get disabledTag => tr('Disabled', 'غیرفعال');
  String get back => tr('Back', 'بازگشت');
  String get save => tr('Save', 'ذخیره');

  String playDefaultLabel(String player) {
    switch (player) {
      case 'vlc':
        return openInVlc;
      case 'mpv':
        return openInMpv;
      case 'custom':
        return openInCustom;
      default:
        return playBuiltin;
    }
  }

  String get playbackErrorTitle =>
      tr('Playback Error', 'خطا در پخش ویدیو');

  String get externalPlayerResumeNotice => tr(
    'Launched in external player. Note: live resume timestamps only update in the built-in player.',
    'در پلیر خارجی اجرا شد. توجه: ذخیره لحظه‌ای زمان پخش فقط در پلیر داخلی برنامه انجام می‌شود.',
  );

  String get phoneLabel =>
      tr('Phone Number (11 digits)', 'شماره موبایل (۱۱ رقم)');
  String get passwordLabel => tr('Password', 'رمز عبور');
  String get cancel => tr('Cancel', 'انصراف');

  String get accountSection =>
      tr('Account & Subscription', 'حساب کاربری و اشتراک');
  String get refreshAccount =>
      tr('Refresh Subscription', 'بروزرسانی وضعیت اشتراک');
  String get subscriptionExpiry => tr('Subscription Expiry', 'انقضای اشتراک');
  String get preferencesSection =>
      tr('Preferences & Player', 'تنظیمات زبان و پلیر');
  String get uiLanguage => tr('Interface Language', 'زبان رابط کاربری');
  String get catalogTitleLanguage =>
      tr('Catalog Title Language', 'زبان عناوین فیلم و سریال');
  String get defaultPlayerLabel => tr('Default Player', 'پلیر پیش‌فرض');
  String get customPlayerPathLabel =>
      tr('Custom Player Executable Path', 'مسیر فایل اجرایی پلیر دلخواه');
  String get customPlayerFound =>
      tr('Executable found on system.', 'فایل اجرایی روی سیستم یافت شد.');
  String get customPlayerNotFound => tr(
    'Executable not found or not executable.',
    'فایل اجرایی یافت نشد یا مجوز اجرا ندارد.',
  );
  String get clearHistory => tr('Clear Watch History', 'پاکسازی تاریخچه تماشا');
  String get confirmClearHistoryTitle =>
      tr('Clear Watch History?', 'پاکسازی تاریخچه تماشا؟');
  String get confirmClearHistoryBody => tr(
    'This will remove all Continue Watching items and watched episode badges.',
    'تمام موارد ادامه تماشا و نشانگرهای قسمت‌های دیده‌شده حذف خواهند شد.',
  );
  String get diagnosticsSection =>
      tr('Mirror & Diagnostics', 'وضعیت سرور و اتصال');
  String get activeMirror => tr('Active Mirror', 'آدرس سرور فعال');
  String get deviceId => tr('Device ID', 'شناسه دستگاه');
}
