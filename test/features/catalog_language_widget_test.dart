import 'package:delfan_linux/app.dart';
import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/core/storage/history_store_interface.dart';
import 'package:delfan_linux/core/storage/library_store_interface.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart'
    show InMemoryConfigStore, InMemoryHistoryStore, StubApi, StubExternalPlayer;

class _BilingualCatalogApi extends StubApi {
  _BilingualCatalogApi(this.cfgStore);
  final InMemoryConfigStore cfgStore;
  int vitrinCalls = 0;

  @override
  Future<VitrinData> getVitrin() async {
    vitrinCalls++;
    final isEn = cfgStore.load().effectiveApiTitleLanguage == 'EN';
    return VitrinData(
      vige: [
        MediaItem(
          videoId: 'm1',
          title: isEn ? 'Avengers : Doomsday' : 'انتقام جویان روز قیامت',
          year: '2026',
          imdb: '7.1',
          isMovie: true,
        ),
      ],
      genres: const [
        GenreOption(id: '2', name: 'اکشن'),
        GenreOption(id: '13', name: 'کمدی'),
      ],
      countries: const [
        CountryOption(id: '1', name: 'امریکا'),
      ],
    );
  }

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    final isEn = cfgStore.load().effectiveApiTitleLanguage == 'EN';
    return VideoDetails(
      videoId: videoId,
      title: isEn ? 'Avengers : Doomsday' : 'انتقام جویان روز قیامت',
      isMovie: true,
      genre: 'اکشن، کمدی',
      country: 'امریکا',
      cdn: const CdnRewriteParts(),
      movieLinks: const [
        MediaLink(
          id: 'l1',
          name: '1080p',
          link: 'https://cdn.test/m1.mkv',
          btnPlayOnline: 'TFF',
        ),
      ],
    );
  }
}

void main() {
  testWidgets(
    'switching to English reloads catalog titles, localizes genres/countries, updates Continue Watching, and fits 360x740',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cfg = InMemoryConfigStore()
        ..current = const DelfanConfig(
          androidId: '0123456789abcdef',
          uiLocale: 'fa',
          titleLanguage: 'auto',
        );
      final history = InMemoryHistoryStore();
      history.saveProgress(
        WatchProgressEntry(
          mediaId: 'm1',
          title: 'انتقام جویان روز قیامت',
          isMovie: true,
          linkId: 'l1',
          positionSeconds: 30,
          durationSeconds: 300,
          updatedAt: DateTime.utc(2026, 12, 25),
        ),
      );
      final api = _BilingualCatalogApi(cfg);
      final controller = AppStateController(
        api: api,
        configStore: cfg,
        historyStore: history,
        libraryStore: InMemoryLibraryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      await controller.initialize();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateController>.value(
          value: controller,
          child: const DelfanApp(enableNativePlayerEngine: false),
        ),
      );
      await tester.pumpAndSettle();

      // Initially Farsi.
      expect(find.text('انتقام جویان روز قیامت'), findsWidgets);
      expect(find.text('اکشن'), findsWidgets);

      // Toggle UI locale to English -> reloads Vitrin with EN titles & localized genre chips.
      controller.toggleUiLocale();
      await tester.pumpAndSettle();
      expect(api.vitrinCalls, greaterThanOrEqualTo(2));
      expect(find.text('Avengers : Doomsday'), findsWidgets);
      expect(find.text('Action'), findsWidgets);
      expect(find.text('Comedy'), findsWidgets);
      expect(find.text('انتقام جویان روز قیامت'), findsNothing);

      // Details shows localized genre/country pills in EN.
      await controller.openDetails('m1');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('details_genre_pill_0')), findsOneWidget);
      expect(find.text('Action'), findsWidgets);
      expect(find.text('USA'), findsOneWidget);

      // Explicit Title Language selector in Settings switches back to Fa even while UI stays EN.
      controller.selectSection(AppSection.settings);
      await tester.pumpAndSettle();
      final selector = find.byKey(const ValueKey('settings_title_language_selector'));
      expect(selector, findsOneWidget);
      await tester.tap(find.descendant(of: selector, matching: find.text('فارسی')));
      await tester.pumpAndSettle();
      expect(controller.config.titleLanguage, 'fa');
      expect(controller.vitrin?.vige.first.title, 'انتقام جویان روز قیامت');

      // Compact 360x740 Settings renders cleanly with zero overflow in both EN and FA.
      await tester.binding.setSurfaceSize(const Size(360, 740));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      controller.toggleUiLocale();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
