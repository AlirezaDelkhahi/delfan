class AppStrings {
  const AppStrings(this.locale);

  final String locale;

  bool get isFa => locale.toLowerCase() == 'fa';

  String tr(String en, String fa) => isFa ? fa : en;

  String get appTitle => tr('Delfan', 'دلفان');
  String get navHome => tr('Home', 'ویترین');
  String get navMovies => tr('Movies', 'فیلم‌ها');
  String get navSeries => tr('Series', 'سریال‌ها');
  String get navSearch => tr('Search', 'جستجو');
  String get navFavorites => tr('My Library', 'کتابخانه من');
  String get navSettings => tr('Settings', 'تنظیمات');

  String get watchlistTab => tr('Watchlist', 'لیست تماشا');
  String get likedTab => tr('Liked', 'پسندیده‌ها');
  String get allTypes => tr('All', 'همه');
  String get addToLibrary => tr('Save to Library', 'ذخیره در کتابخانه');
  String get inLibrary => tr('In Library', 'در کتابخانه');
  String get likeTitle => tr('Like', 'پسندیدن');
  String get likedTitle => tr('Liked', 'پسندیده شده');
  String get emptyLibraryHint => tr(
    'Save or like any movie or series — no account needed.',
    'هر فیلم یا سریالی را ذخیره یا لایک کنید — بدون نیاز به حساب کاربری.',
  );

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
  String get seeAll => tr('See All', 'مشاهده همه');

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
      tr('Optional VIP Account', 'حساب ویژه (اختیاری)');
  String get accountOptionalHint => tr(
    'No account is needed to watch free links, like titles, or save your Watchlist. Sign in only if you have a Delfan VIP subscription for locked links or want optional server sync.',
    'برای تماشای لینک‌های رایگان، پسندیدن عناوین و ذخیره در کتابخانه نیازی به حساب کاربری نیست. فقط در صورت داشتن اشتراک ویژه دلفان یا برای همگام‌سازی اختیاری وارد شوید.',
  );
  String get loginDialogHint => tr(
    'Optional: for existing Delfan VIP accounts only.',
    'اختیاری: فقط برای کاربران دارای اشتراک ویژه دلفان.',
  );
  String get refreshAccount =>
      tr('Refresh Subscription', 'بروزرسانی وضعیت اشتراک');
  String get subscriptionExpiry => tr('Subscription Expiry', 'انقضای اشتراک');
  String get preferencesSection =>
      tr('Preferences & Player', 'تنظیمات زبان و پلیر');
  String get uiLanguage => tr('Interface Language', 'زبان رابط کاربری');
  String get catalogTitleLanguageLabel =>
      tr('Movie & Series Titles', 'زبان عناوین فیلم و سریال');
  String get titleLangAuto => tr('Auto', 'خودکار');
  String get titleLangFa => 'فارسی';
  String get titleLangEn => 'English';
  String get catalogTitleLanguage =>
      tr('Catalog Title Language', 'زبان عناوین فیلم و سریال');
  String get excludeAsianAndAnimeLabel => tr(
    'Hide Korean, Japanese, Chinese, Indian & Anime',
    'مخفی‌کردن کره، ژاپن، چین، هند و انیمه',
  );
  String get excludeAsianAndAnimeHint => tr(
    'Hidden from Home, Movies, Series & Browse. Still available via Search.',
    'از صفحه اصلی، فیلم‌ها، سریال‌ها و دسته‌بندی‌ها مخفی می‌شوند و فقط از طریق جستجو در دسترس هستند.',
  );
  String get defaultPlayerLabel => tr('Default Player', 'پلیر پیش‌فرض');
  String get preferredQualityLabel =>
      tr('Preferred Quality', 'کیفیت پیش‌فرض');
  String get preferredTrackLabel =>
      tr('Preferred Audio / Sub', 'صدا / زیرنویس پیش‌فرض');
  String get prefAuto => tr('Auto', 'خودکار');
  String get prefSubbed => tr('Subtitled', 'زیرنویس');
  String get prefDubbed => tr('Dubbed', 'دوبله فارسی');
  String get subtitleSizeLabel => tr('Subtitle Size', 'اندازه زیرنویس');
  String get subSizeSmall => tr('Small', 'کوچک');
  String get subSizeMedium => tr('Medium', 'متوسط');
  String get subSizeLarge => tr('Large', 'بزرگ');
  String get subtitleSyncLabel => tr('Subtitle Delay', 'تنظیم زمان زیرنویس');
  String get subtitleSettingsTitle =>
      tr('Timing & Size', 'زمان‌بندی و اندازه');
  String get resetLabel => tr('Reset', 'بازنشانی');
  String get commentsSection => tr('User Comments', 'نظرات کاربران');
  String get spoilerWarning => tr(
    'Contains spoiler — Tap to reveal',
    'حاوی اسپویل — برای نمایش ضربه بزنید',
  );
  String get adminReplyLabel => tr('Admin Reply', 'پاسخ ادمین');
  String get showMoreComments =>
      tr('Show more comments', 'نمایش نظرات بیشتر');
  String get markWatched => tr('Mark Watched', 'علامت دیده‌شده');
  String get markUnwatched => tr('Mark Unwatched', 'حذف علامت دیده‌شده');
  String get markSeasonWatched =>
      tr('Mark Season Watched', 'علامت کل فصل دیده‌شده');
  String get markSeasonUnwatched =>
      tr('Mark Season Unwatched', 'حذف علامت کل فصل');
  String get removeContinueWatching =>
      tr('Remove from Continue Watching', 'حذف از ادامه تماشا');
  String get upNextLabel => tr('Up Next', 'قسمت بعدی');
  String get playNowLabel => tr('Play Now', 'پخش الان');
  String get recentSearchesLabel => tr('Recent Searches', 'جستجوهای اخیر');
  String get clearRecentSearches => tr('Clear', 'پاک کردن');
  String get backupSection => tr('Backup & Transfer', 'پشتیبان‌گیری و انتقال');
  String get backupHint => tr(
    'Export or import your Watchlist, Likes, Watched badges, Continue Watching, and preferences across Linux, Windows, and Android. Account tokens and device IDs are never included.',
    'لیست تماشا، پسندیده‌ها، تاریخچه تماشا و تنظیمات خود را بدون نیاز به حساب بین لینوکس، ویندوز و اندروید منتقل کنید. اطلاعات حساب و توکن‌ها هرگز در فایل پشتیبان قرار نمی‌گیرند.',
  );
  String get exportBackup => tr('Export Backup', 'خروجی پشتیبان');
  String get importBackup => tr('Import Backup', 'بازیابی پشتیبان');
  String get copyJson => tr('Copy JSON', 'کپی JSON');
  String get pasteBackupJson =>
      tr('Paste backup JSON here...', 'متن JSON پشتیبان را اینجا بچسبانید...');
  String get loadBackupFile =>
      tr('Load delfan-backup.json', 'بارگذاری فایل پشتیبان محلی');
  String get backupFileNotFound =>
      tr('delfan-backup.json not found.', 'فایل delfan-backup.json یافت نشد.');
  String get mergeMode => tr('Merge', 'ادغام');
  String get replaceMode => tr('Replace', 'جایگزینی');
  String get backupExportedNotice => tr(
    'Backup created. Copy the JSON or use the saved file.',
    'فایل پشتیبان ساخته شد. می‌توانید JSON را کپی کنید یا از فایل ذخیره‌شده استفاده کنید.',
  );
  String get backupImportedNotice =>
      tr('Backup imported successfully.', 'پشتیبان با موفقیت بازیابی شد.');
  String get updatesSection => tr('App Updates', 'بروزرسانی برنامه');
  String get currentVersionLabel => tr('Current Version', 'نسخه فعلی');
  String get checkForUpdates => tr('Check for Updates', 'بررسی بروزرسانی');
  String get checkingUpdates => tr('Checking...', 'در حال بررسی...');
  String updateAvailableBanner(String version) =>
      tr('Update v$version available', 'نسخه جدید v$version در دسترس است');
  String get downloadUpdate => tr('Download', 'دانلود');
  String get updateNow => tr('Update Now', 'بروزرسانی');
  String get retryUpdate => tr('Retry Update', 'تلاش مجدد');
  String get downloadingUpdate =>
      tr('Downloading update...', 'در حال دانلود بروزرسانی...');
  String downloadingUpdateProgress(String downloadedMb, String? totalMb) =>
      totalMb != null
          ? tr(
              'Downloading $downloadedMb / $totalMb MB...',
              'در حال دانلود $downloadedMb از $totalMb مگابایت...',
            )
          : tr(
              'Downloading $downloadedMb MB...',
              'در حال دانلود $downloadedMb مگابایت...',
            );
  String get verifyingUpdate =>
      tr('Verifying checksum...', 'در حال بررسی صحت فایل...');
  String get installingUpdate =>
      tr('Installing & restarting...', 'در حال نصب و راه‌اندازی مجدد...');
  String get updateInstallerOpened => tr(
    'Installer opened to finish updating.',
    'نصاب سیستم برای تکمیل بروزرسانی باز شد.',
  );
  String updateFailedNotice(String detail) =>
      tr('Update failed: $detail', 'بروزرسانی ناموفق بود: $detail');
  String get openReleasePage => tr('Release Page', 'صفحه انتشار');
  String get copyLink => tr('Copy Link', 'کپی لینک');
  String get upToDateMessage =>
      tr('You are on the latest version.', 'شما از آخرین نسخه استفاده می‌کنید.');
  String get updateCheckFailed => tr(
    'Could not check for updates right now.',
    'امکان بررسی بروزرسانی در این لحظه وجود ندارد.',
  );
  String get linkCopiedNotice =>
      tr('Link copied to clipboard.', 'لینک در کلیپ‌بورد کپی شد.');
  String get newEpisodesInLibrary => tr(
    'New Episodes in Your Library',
    'قسمت‌های جدید در کتابخانه شما',
  );
  String get newEpisodeBadge => tr('New Ep', 'قسمت جدید');
  String get dismissLabel => tr('Dismiss', 'بستن');
  String get pickForMe => tr('Pick for Me', 'پیشنهاد تصادفی');
  String playNextUnwatched(String epName) =>
      tr('Next Unwatched: $epName', 'قسمت بعدی ندیده: $epName');
  String seriesProgressText(int watched, int total) =>
      tr('$watched / $total watched', '$watched از $total دیده‌شده');
  String watchedCountShort(int watched) =>
      tr('$watched watched', '$watched دیده‌شده');
  String get downloadLinkAction =>
      tr('Download / Copy Link', 'دانلود / کپی لینک');
  String get resolvingDownloadLink =>
      tr('Resolving direct link...', 'در حال دریافت لینک مستقیم...');
  String get openInDownloader => tr(
    'Open in Downloader / Browser',
    'باز کردن در دانلود منیجر / مرورگر',
  );
  String get copyDirectLink => tr('Copy Direct Link', 'کپی لینک مستقیم');
  String get copyAria2Cmd => tr('Copy aria2c', 'کپی دستور aria2c');
  String get copyCurlCmd => tr('Copy curl', 'کپی دستور curl');
  String get downloadDialogHint => tr(
    'Use a download manager (1DM / ADM on Android, aria2c / browser on desktop) to save for offline viewing.',
    'برای تماشای آفلاین از دانلود منیجر (مثل 1DM/ADM در اندروید یا aria2c و مرورگر در دسکتاپ) استفاده کنید.',
  );
  String get openOnImdb => tr('Open on IMDb', 'مشاهده در IMDb');
  String searchByTagTooltip(String tag) => tr('Search "$tag"', 'جستجوی «$tag»');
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
