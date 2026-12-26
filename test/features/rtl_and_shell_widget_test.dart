import 'package:delfan_linux/app.dart';
import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/search_query.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/l10n/app_strings.dart';
import 'package:delfan_linux/features/settings/settings_screen.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart';

class VitrinStubApi extends StubApi {
  VitrinStubApi()
    : super(
        initialSession: const UserSession(
          loggedIn: true,
          userName: '09120000000',
          name: 'Test User',
          steteAccount: 'T',
          tosal: '1406/01/01',
        ),
      );

  SearchQuery? lastSearchQuery;
  final List<String> requestedDetails = <String>[];
  final List<String> requestedCollections = <String>[];

  @override
  Future<VitrinData> getVitrin() async {
    return const VitrinData(
      genres: [
        GenreOption(id: '7', name: 'Sci-Fi'),
      ],
      vige: [
        MediaItem(
          videoId: '100',
          title: 'Featured Cinema',
          year: '2026',
          imdb: '8.7',
        ),
      ],
      collections: [
        CollectionItem(id: 'col-1', title: 'Sci-Fi Classics'),
      ],
    );
  }

  @override
  Future<MediaPage> getCollectionMovies(
    String collectionId, {
    int page = 1,
  }) async {
    requestedCollections.add(collectionId);
    return const MediaPage(
      items: [
        MediaItem(
          videoId: '300',
          title: 'Collection Film',
          year: '2020',
          imdb: '8.2',
        ),
      ],
      isEnd: true,
    );
  }

  @override
  Future<MediaPage> search(SearchQuery query) async {
    lastSearchQuery = query;
    return const MediaPage(
      items: [
        MediaItem(
          videoId: '200',
          title: 'Sci-Fi Result',
          year: '2026',
          imdb: '8.5',
        ),
      ],
      isEnd: true,
    );
  }

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    requestedDetails.add(videoId);
    return VideoDetails(
      videoId: videoId,
      title: 'Featured Cinema',
      isMovie: true,
      cdn: const CdnRewriteParts(),
      movieLinks: const [
        MediaLink(
          id: 'l100',
          name: '1080p',
          link: 'https://cdn.test/100.mp4',
          btnPlayOnline: 'TFF',
        ),
      ],
    );
  }
}

void main() {
  testWidgets(
    'switches live between Persian RTL and English LTR, opens Collection via collection_show, preserves Search input across filter toggles, and validates custom player via interface',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final api = VitrinStubApi();
      final controller = AppStateController(
        api: api,
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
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

      // Default locale is Persian ('fa') -> RTL
      expect(controller.isPersian, isTrue);
      expect(find.text('Featured Cinema'), findsWidgets);

      // Scroll Home vertical ListView so Collections section is visible
      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pumpAndSettle();

      // Tapping Home collection opens CollectionScreen via collection_show (NOT openDetails)
      final colFinder = find.byKey(const ValueKey('home_collection_col-1'));
      await tester.tap(colFinder);
      await tester.pumpAndSettle();
      expect(api.requestedCollections, ['col-1']);
      expect(api.requestedDetails, isEmpty);
      expect(find.byKey(const ValueKey('collection_back_btn')), findsOneWidget);
      expect(find.text('Collection Film'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('collection_back_btn')));
      await tester.pumpAndSettle();
      expect(controller.activeCollection, isNull);

      // Scroll Home back up before tapping card and genre chip
      await tester.drag(find.byType(ListView).first, const Offset(0, 350));
      await tester.pumpAndSettle();

      // Open Details via card tap, verify Offstage details works and Back closes it
      final cardFinder = find.byKey(const ValueKey('card_open_100'));
      await tester.ensureVisible(cardFinder);
      await tester.tap(cardFinder);
      await tester.pumpAndSettle();
      expect(controller.activeDetails?.videoId, '100');
      expect(find.byKey(const ValueKey('details_back_btn')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('details_back_btn')));
      await tester.pumpAndSettle();
      expect(controller.activeDetails, isNull);

      // Tap Home genre chip -> sends genre_id '7' (not 'Sci-Fi') to filter_search
      final chipFinder = find.byKey(const ValueKey('home_genre_chip_7'));
      await tester.ensureVisible(chipFinder);
      await tester.tap(chipFinder);
      await tester.pumpAndSettle();
      expect(controller.currentSection, AppSection.search);
      expect(api.lastSearchQuery?.genre, '7');
      expect(find.text('Sci-Fi Result'), findsWidgets);

      // Typing in Search input is preserved when toggling filters before submitting
      final searchField = find.byKey(const ValueKey('search_input_field'));
      await tester.enterText(searchField, 'Inception');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('search_exact_chip')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(searchField).controller?.text,
        'Inception',
      );

      // External TopBar quick search syncs into Search input
      final topSearch = find.byKey(const ValueKey('topbar_quick_search'));
      await tester.enterText(topSearch, 'Matrix');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(searchField).controller?.text,
        'Matrix',
      );

      // Click TopBar locale switch button to flip to English ('en') -> LTR
      await tester.tap(find.byKey(const ValueKey('topbar_locale_switch_btn')));
      await tester.pumpAndSettle();
      expect(controller.isPersian, isFalse);

      // Navigate to Settings via desktop top-bar gear button and verify no account UI is shown and custom executable validation works
      await tester.tap(find.byKey(const ValueKey('desktop_settings_btn')));
      await tester.pumpAndSettle();

      expect(controller.currentSection, AppSection.settings);
      expect(find.text('Optional VIP Account'), findsNothing);
      expect(find.byKey(const ValueKey('topbar_account_btn')), findsNothing);
      expect(find.text('Preferences & Player'), findsOneWidget);
      final settingsScrollable = find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.textContaining('••••••••cdef'),
        300,
        scrollable: settingsScrollable,
      );
      expect(find.textContaining('••••••••cdef'), findsOneWidget);

      controller.setDefaultPlayer('custom');
      await tester.pumpAndSettle();
      final customField = find.byKey(
        const ValueKey('settings_custom_player_field'),
      );
      await tester.ensureVisible(customField);
      await tester.enterText(customField, '/stub/bin/celluloid');
      await tester.pumpAndSettle();
      expect(
        find.text(const AppStrings('en').customPlayerFound),
        findsOneWidget,
      );
    },
  );

  testWidgets('Concept E desktop top bar fits 760..1120px in FA/EN and opens Search filters, tablet 680px clears floating dock', (
    WidgetTester tester,
  ) async {
    final api = VitrinStubApi();
    final cfgStore = InMemoryConfigStore();
    final controller = AppStateController(
      api: api,
      configStore: cfgStore,
      historyStore: InMemoryHistoryStore(),
      externalPlayer: StubExternalPlayer(),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateController>.value(
        value: controller,
        child: const DelfanApp(),
      ),
    );
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final width in const [760.0, 840.0, 900.0, 980.0, 1120.0]) {
      tester.view.physicalSize = Size(width, 760);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'FA width=$width');
      expect(find.byKey(const ValueKey('desktop_top_nav_pill')), findsOneWidget);
    }

    // Open SearchScreen directly via the top-bar Filters tune button.
    await tester.tap(find.byKey(const ValueKey('topbar_open_search_filters_btn')));
    await tester.pumpAndSettle();
    expect(controller.currentSection, AppSection.search);

    // Switch to EN and re-verify widths.
    await tester.tap(find.byKey(const ValueKey('topbar_locale_switch_btn')));
    await tester.pumpAndSettle();
    for (final width in const [760.0, 840.0, 900.0, 980.0, 1120.0]) {
      tester.view.physicalSize = Size(width, 760);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'EN width=$width');
    }

    // Tablet 680px uses compact floating bottom nav with bottom clearance.
    tester.view.physicalSize = const Size(680, 800);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile_bottom_nav')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
