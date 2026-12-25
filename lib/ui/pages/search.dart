import 'package:lexstream/core/commons/platform_info.dart';

import 'dart:async';

import 'package:hive/hive.dart';
import 'package:lexstream/core/app/runtimeDatas.dart';
import 'package:lexstream/core/commons/enums.dart';
import 'package:lexstream/core/commons/enums/hiveEnums.dart';
import 'package:lexstream/core/data/onboarding.dart';
import 'package:lexstream/core/data/preferences.dart';
import 'package:lexstream/core/data/models.dart';
import 'package:lexstream/core/database/anilist/anilist.dart';
import 'package:lexstream/core/database/anilist/queries.dart';
import 'package:lexstream/core/database/anilist/types.dart';
import 'package:lexstream/core/database/handler/handler.dart';
import 'package:lexstream/core/database/types.dart';
import 'package:lexstream/ui/models/snackBar.dart';
import 'package:lexstream/ui/models/widgets/cards.dart';
import 'package:lexstream/ui/models/widgets/cards/animeCardExtended.dart';
import 'package:lexstream/ui/models/widgets/header.dart';
import 'package:lexstream/ui/pages/settingPages/common.dart';
import 'package:flutter/material.dart';

class Search extends StatefulWidget {
  const Search({super.key});

  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  List<DatabaseSearchResult> results = [];
  List<DatabaseSearchResult> exactMatches = [];
  List<String> _recentSearches = [];
  List<AnimeCardData> _suggestedAnimes = [];
  bool _loadingSuggestions = false;

  static const String _historyKey = 'search_history';
  static const int _maxHistory = 12;

  TextEditingController textEditingController = TextEditingController();

  bool _searching = false;

  Timer? debounce;

  final db = DatabaseHandler();

  Future<void> _loadSearchHistory() async {
    try {
      final box = await Hive.openBox(HiveBox.lexstream.boxName);
      final raw = box.get(_historyKey);
      await box.close();
      if (raw is List && mounted) {
        setState(() {
          _recentSearches = raw.map((e) => e.toString()).toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _saveSearchTerm(String query) async {
    final trimmed = query.trim();
    if (trimmed.length <= 2) return;
    final updated = [
      trimmed,
      ..._recentSearches.where((e) => e.toLowerCase() != trimmed.toLowerCase()),
    ].take(_maxHistory).toList();
    if (mounted) {
      setState(() {
        _recentSearches = updated;
      });
    }
    try {
      final box = await Hive.openBox(HiveBox.lexstream.boxName);
      await box.put(_historyKey, updated);
      await box.close();
    } catch (_) {}
  }

  Future<void> _removeSearchTerm(String term) async {
    final updated = _recentSearches.where((e) => e != term).toList();
    setState(() {
      _recentSearches = updated;
    });
    try {
      final box = await Hive.openBox(HiveBox.lexstream.boxName);
      await box.put(_historyKey, updated);
      await box.close();
    } catch (_) {}
  }

  Future<void> _clearSearchHistory() async {
    setState(() {
      _recentSearches = [];
    });
    try {
      final box = await Hive.openBox(HiveBox.lexstream.boxName);
      await box.delete(_historyKey);
      await box.close();
    } catch (_) {}
  }

  Future<void> _loadSuggestions() async {
    if (mounted) setState(() => _loadingSuggestions = true);
    try {
      final profile =
          currentOnboardingProfile ?? await OnboardingStore.getProfile();
      List<AnimeCardData> items = [];
      if (profile != null && profile.favoriteGenres.isNotEmpty) {
        items = await AnilistQueries().advancedSearch(
          genres: profile.favoriteGenres.take(3).toList(),
          sort: AnilistSortType.trendingDesc,
        );
      }
      if (items.isEmpty) {
        final trending = await Anilist().getTrending();
        items = trending
            .map(
              (e) => AnimeCardData(
                id: e.id,
                cover: e.cover,
                title: e.title,
                status: '',
                rating: e.rating != null ? e.rating! / 10 : null,
              ),
            )
            .toList();
      }
      if (mounted) {
        setState(() {
          _suggestedAnimes = items.take(15).toList();
          _loadingSuggestions = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSuggestions = false);
    }
  }

  Future addCards(String query) async {
    results = []; //for cleaning the UI
    exactMatches = [];
    _saveSearchTerm(query);
    try {
      final searchResults = await db.search(query);
      results = []; //for removing the data from previous search invokation due to debouncing
      exactMatches = [];
      if (searchResults.isEmpty) {
        if (mounted) {
          setState(() {
            _searching = false;
          });
        }
        return;
      }
      for (final ele in searchResults) {
        final String title = ele.title['english'] ?? ele.title['romaji'] ?? '';
        results.add(ele);
        if (query.toLowerCase() == title.toLowerCase()) {
          exactMatches.add(ele);
        }
      }
      if (mounted) {
        setState(() {
          _searching = false;
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() {
          _searching = false;
        });
        floatingSnackBar("Search failed. Please try again.");
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _loadSearchHistory();
    _loadSuggestions();
  }

  bool exactMatch = false;
  bool verticalCards = userPreferences?.searchPageListMode ?? false;
  final nativeTitle = currentUserSettings?.nativeTitle ?? false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: appTheme.backgroundColor,
      body: GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: Padding(
          padding: pagePadding(context).copyWith(left: 0),
          child: Column(
            children: [
              buildHeader(
                "Search",
                context,
                afterNavigation: () => setState(() {}),
              ),
              Container(
                padding: EdgeInsets.only(
                  top: 15,
                  left: 25,
                  right: 25,
                  bottom: 10,
                ),
                child: Column(children: [_searchBar(), _searchOptions()]),
              ),
              Expanded(
                child: _searching
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(
                            color: appTheme.accentColor,
                          ),
                          Padding(
                            padding: const EdgeInsets.all(10.0),
                            child: Text(
                              "searching...",
                              style: TextStyle(
                                color: appTheme.accentColor,
                                fontFamily: "NotoSans",
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      )
                    : _searchResults(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  SizedBox footSpace() {
    return SizedBox(height: MediaQuery.of(context).padding.bottom + 60);
  }

  Container _searchOptions() {
    return Container(
      padding: EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Checkbox(
            value: exactMatch,
            onChanged: (val) => setState(() {
              exactMatch = val!;
            }),
            activeColor: appTheme.accentColor,
            checkColor: Colors.black,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          Text(
            "exact match",
            style: TextStyle(
              color: appTheme.textMainColor,
              fontFamily: "NotoSans",
              fontWeight: FontWeight.bold,
            ),
          ),
          Checkbox(
            value: verticalCards,
            onChanged: (val) => setState(() {
              verticalCards = val!;
              UserPreferences.saveUserPreferences(
                UserPreferencesModel(searchPageListMode: val),
              );
            }),
            activeColor: appTheme.accentColor,
            checkColor: Colors.black,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          Text(
            "list view",
            style: TextStyle(
              color: appTheme.textMainColor,
              fontFamily: "NotoSans",
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchResults() {
    if (textEditingController.text.trim().isEmpty && results.isEmpty) {
      return _emptySearchDiscovery();
    }
    return Container(
      padding: EdgeInsets.only(left: 15, right: 15),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GridView.builder(
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: verticalCards ? 450 : 180,
                mainAxisExtent: verticalCards
                    ? 150
                    : PlatformInfo.isMobileLayout(context)
                    ? 220
                    : 265,
                crossAxisSpacing: verticalCards ? 10 : 0,
                // crossAxisCount: MediaQuery.of(context).orientation == Orientation.portrait ? 3 : 6,
                // childAspectRatio: 1 / 1.88,
                // childAspectRatio: 120 / 220, //set as width and height of each child container
                mainAxisSpacing: 15,
              ),
              shrinkWrap: true,
              physics: NeverScrollableScrollPhysics(),
              itemCount: exactMatch ? exactMatches.length : results.length,
              itemBuilder: (context, index) {
                if (verticalCards) {
                  final it = results[index];
                  final image = it.cover;
                  final String title =
                      it.title['english'] ?? it.title['romaji'] ?? '';
                  final id = it.id;
                  return AnimeCardExtended(
                    id: id,
                    title: nativeTitle ? it.title['native'] ?? title : title,
                    imageUrl: image,
                    rating: it.rating ?? 0,
                    customWidth: 450,
                    totalEpisodes: it.totalEpisodes,
                    surfaceColor: appTheme.backgroundSubColor.withAlpha(100),
                  );
                } else {
                  final it = exactMatch ? exactMatches[index] : results[index];
                  final image = it.cover;
                  final String title =
                      it.title['english'] ?? it.title['romaji'] ?? '';
                  final id = it.id;
                  return Container(
                    child: Cards.animeCard(
                      id,
                      nativeTitle ? it.title['native'] ?? title : title,
                      image,
                      rating: it.rating,
                      isAnime: true,
                      isMobile: PlatformInfo.isMobileLayout(context),
                    ),
                  );
                }
              },
            ),
            footSpace(),
          ],
        ),
      ),
    );
  }

  TextField _searchBar() {
    return TextField(
      controller: textEditingController,
      onChanged: (val) {
        if (debounce?.isActive ?? false) debounce?.cancel();
        debounce = Timer(const Duration(milliseconds: 400), () async {
          if (val.trim().length <= 2) {
            return;
          }
          setState(() {
            _searching = true;
          });
          await addCards(val);
        });
      },
      onSubmitted: (val) async {
        if (debounce?.isActive ?? false) debounce?.cancel();
        if (val.trim().length <= 2) {
          return;
        }
        setState(() {
          _searching = true;
        });
        await addCards(val);
      },
      autocorrect: false,
      cursorColor: appTheme.accentColor,
      decoration: InputDecoration(
        labelText: "search",
        labelStyle: TextStyle(
          color: appTheme.textMainColor,
          fontFamily: "Rubik",
          fontWeight: FontWeight.bold,
          fontSize: 17,
        ),
        suffixIcon: Padding(
          padding: EdgeInsets.only(right: 10),
          child: textEditingController.text.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    Icons.clear_rounded,
                    color: appTheme.textMainColor,
                  ),
                  onPressed: () {
                    debounce?.cancel();
                    textEditingController.clear();
                    setState(() {
                      results = [];
                      exactMatches = [];
                      _searching = false;
                    });
                  },
                )
              : Image.asset(
                  'lib/assets/images/search.png',
                  color: appTheme.textMainColor,
                  scale: 1.75,
                ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(50.0),
          borderSide: BorderSide(width: 1.5, color: appTheme.textMainColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(50.0),
          borderSide: BorderSide(color: appTheme.accentColor),
        ),
        hintText: "Search...",
        hintStyle: TextStyle(
          fontFamily: "Poppins",
          color: Color.fromARGB(255, 168, 168, 168),
        ),
        contentPadding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 15,
          bottom: 15,
        ),
      ),
      style: TextStyle(color: appTheme.textMainColor, fontFamily: "Poppins"),
    );
  }

  Widget _emptySearchDiscovery() {
    final isMobile = PlatformInfo.isMobileLayout(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_recentSearches.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Recent Searches",
                  style: TextStyle(
                    color: appTheme.textMainColor,
                    fontFamily: "Rubik",
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton(
                  onPressed: _clearSearchHistory,
                  child: Text(
                    "Clear",
                    style: TextStyle(
                      color: appTheme.accentColor,
                      fontFamily: "Poppins",
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _recentSearches.map((term) {
                return InputChip(
                  label: Text(
                    term,
                    style: TextStyle(
                      color: appTheme.textMainColor,
                      fontFamily: "Poppins",
                      fontSize: 13,
                    ),
                  ),
                  backgroundColor: appTheme.backgroundSubColor,
                  deleteIconColor: appTheme.textSubColor,
                  onPressed: () {
                    textEditingController.text = term;
                    textEditingController.selection =
                        TextSelection.fromPosition(
                          TextPosition(offset: term.length),
                        );
                    setState(() => _searching = true);
                    addCards(term);
                  },
                  onDeleted: () => _removeSearchTerm(term),
                );
              }).toList(),
            ),
            const SizedBox(height: 22),
          ],
          Text(
            "Suggested Anime",
            style: TextStyle(
              color: appTheme.textMainColor,
              fontFamily: "Rubik",
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (_loadingSuggestions)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: CircularProgressIndicator(color: appTheme.accentColor),
              ),
            )
          else
            GridView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: isMobile ? 140 : 180,
                mainAxisExtent: isMobile ? 220 : 265,
                mainAxisSpacing: 14,
              ),
              itemCount: _suggestedAnimes.length,
              itemBuilder: (context, index) {
                final item = _suggestedAnimes[index];
                final rawTitle =
                    item.title['english'] ?? item.title['romaji'] ?? '';
                final title = nativeTitle
                    ? (item.title['native'] ?? rawTitle)
                    : rawTitle;
                return Center(
                  child: Cards.animeCard(
                    item.id,
                    title,
                    item.cover,
                    rating: item.rating,
                    isAnime: true,
                    isMobile: isMobile,
                  ),
                );
              },
            ),
          footSpace(),
        ],
      ),
    );
  }

  @override
  void dispose() {
    textEditingController.dispose();
    debounce?.cancel();
    super.dispose();
  }
}
