import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:lexstream/core/app/runtimeDatas.dart';
import 'package:lexstream/core/commons/genresAndTags.dart';
import 'package:lexstream/core/commons/platform_info.dart';
import 'package:lexstream/core/data/onboarding.dart';
import 'package:lexstream/core/database/anilist/anilist.dart';
import 'package:lexstream/ui/models/providers/mainNavProvider.dart';
import 'package:lexstream/ui/models/widgets/appWrapper.dart';
import 'package:lexstream/ui/pages/mainNav.dart';
import 'package:provider/provider.dart';

class OnboardingPage extends StatefulWidget {
  final bool isEditing;

  const OnboardingPage({super.key, this.isEditing = false});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _pageController = PageController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  int _step = 0;
  bool _saving = false;
  bool _loadingAnime = false;
  Timer? _debounce;

  final Set<String> _selectedGenres = {};
  final List<OnboardingAnime> _selectedAnimes = [];
  List<OnboardingAnime> _catalogAnimes = [];

  static const int _minGenres = 2;
  static const int _minAnimes = 5;
  static const int _maxAnimes = 10;

  @override
  void initState() {
    super.initState();
    final existing = currentOnboardingProfile;
    if (existing != null) {
      _usernameController.text = existing.username;
      _selectedGenres.addAll(existing.favoriteGenres);
      _selectedAnimes.addAll(existing.topAnimes);
    }
    _loadInitialAnimes();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _pageController.dispose();
    _usernameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialAnimes() async {
    setState(() => _loadingAnime = true);
    try {
      final trending = await Anilist().getTrending();
      if (!mounted) return;
      setState(() {
        _catalogAnimes = trending
            .map(
              (e) => OnboardingAnime(
                id: e.id,
                title: e.title,
                cover: e.cover,
                rating: e.rating != null ? e.rating! / 10 : null,
              ),
            )
            .toList();
      });
    } catch (_) {
      // Keep empty list; user can retry via search
    } finally {
      if (mounted) setState(() => _loadingAnime = false);
    }
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      final trimmed = query.trim();
      if (trimmed.isEmpty) {
        await _loadInitialAnimes();
        return;
      }
      if (!mounted) return;
      setState(() => _loadingAnime = true);
      try {
        final res = await Anilist().search(trimmed);
        if (!mounted) return;
        setState(() {
          _catalogAnimes = res
              .map(
                (e) => OnboardingAnime(
                  id: e.id,
                  title: e.title,
                  cover: e.cover,
                  rating: e.rating,
                ),
              )
              .toList();
        });
      } catch (_) {
        // Ignore transient search errors
      } finally {
        if (mounted) setState(() => _loadingAnime = false);
      }
    });
  }

  bool get _canProceed {
    switch (_step) {
      case 0:
        return _usernameController.text.trim().length >= 2;
      case 1:
        return _selectedGenres.length >= _minGenres;
      case 2:
        return _selectedAnimes.length >= _minAnimes &&
            _selectedAnimes.length <= _maxAnimes;
      default:
        return false;
    }
  }

  void _nextStep() {
    if (!_canProceed) return;
    if (_step < 2) {
      setState(() => _step++);
      _pageController.animateToPage(
        _step,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      _completeOnboarding();
    }
  }

  void _prevStep() {
    if (_step > 0) {
      setState(() => _step--);
      _pageController.animateToPage(
        _step,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _completeOnboarding() async {
    if (_saving || !_canProceed) return;
    setState(() => _saving = true);

    final profile = OnboardingProfile(
      completed: true,
      username: _usernameController.text.trim(),
      favoriteGenres: _selectedGenres.toList(),
      topAnimes: List<OnboardingAnime>.from(_selectedAnimes),
    );
    await OnboardingStore.saveProfile(profile);

    if (!mounted) return;

    if (widget.isEditing) {
      Navigator.of(context).pop(true);
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider(
          create: (_) => MainNavProvider(),
          child: (PlatformInfo.isWindows || PlatformInfo.isLinux)
              ? AppWrapper(firstPage: MainNavigator())
              : MainNavigator(),
        ),
      ),
    );
  }

  void _toggleAnime(OnboardingAnime anime) {
    setState(() {
      final idx = _selectedAnimes.indexWhere((a) => a.id == anime.id);
      if (idx >= 0) {
        _selectedAnimes.removeAt(idx);
      } else if (_selectedAnimes.length < _maxAnimes) {
        _selectedAnimes.add(anime);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = PlatformInfo.isMobileLayout(context);
    return Scaffold(
      backgroundColor: appTheme.backgroundColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 18 : 32,
                vertical: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (_step > 0)
                        IconButton(
                          onPressed: _prevStep,
                          icon: Icon(
                            Icons.arrow_back_rounded,
                            color: appTheme.textMainColor,
                          ),
                        )
                      else if (widget.isEditing)
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          icon: Icon(
                            Icons.close_rounded,
                            color: appTheme.textMainColor,
                          ),
                        )
                      else
                        const SizedBox(width: 12),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: (_step + 1) / 3,
                            minHeight: 7,
                            backgroundColor: appTheme.backgroundSubColor,
                            color: appTheme.accentColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        "${_step + 1} / 3",
                        style: TextStyle(
                          color: appTheme.textSubColor,
                          fontFamily: "Poppins",
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _buildUsernameStep(),
                        _buildGenreStep(),
                        _buildAnimeStep(isMobile),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _canProceed && !_saving ? _nextStep : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: appTheme.accentColor,
                        foregroundColor: appTheme.onAccent,
                        disabledBackgroundColor: appTheme.backgroundSubColor,
                        disabledForegroundColor: appTheme.textSubColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _saving
                          ? SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: appTheme.onAccent,
                              ),
                            )
                          : Text(
                              _step == 2 ? "Start Watching" : "Continue",
                              style: const TextStyle(
                                fontFamily: "Poppins",
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUsernameStep() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          Center(
            child: Image.asset(
              'lib/assets/icons/logo_foreground.png',
              height: 92,
              width: 92,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            "Welcome to LexStream",
            style: TextStyle(
              color: appTheme.textMainColor,
              fontFamily: "Poppins",
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "No sign-up required. Pick a username and curate your taste to personalize your Home feed.",
            style: TextStyle(
              color: appTheme.textSubColor,
              fontFamily: "NunitoSans",
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            "Choose your username",
            style: TextStyle(
              color: appTheme.textMainColor,
              fontFamily: "Poppins",
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _usernameController,
            maxLength: 24,
            style: TextStyle(
              color: appTheme.textMainColor,
              fontFamily: "Poppins",
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _nextStep(),
            decoration: InputDecoration(
              hintText: "e.g. LexaStrong",
              hintStyle: TextStyle(
                color: appTheme.textSubColor.withValues(alpha: 0.6),
              ),
              filled: true,
              fillColor: appTheme.backgroundSubColor,
              prefixIcon: Icon(
                Icons.person_rounded,
                color: appTheme.accentColor,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: appTheme.accentColor, width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGenreStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Pick your favorite genres",
          style: TextStyle(
            color: appTheme.textMainColor,
            fontFamily: "Poppins",
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          "Select at least $_minGenres genres (${_selectedGenres.length} selected)",
          style: TextStyle(
            color: _selectedGenres.length >= _minGenres
                ? appTheme.accentColor
                : appTheme.textSubColor,
            fontFamily: "NunitoSans",
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: genres.map((genre) {
                final selected = _selectedGenres.contains(genre);
                return FilterChip(
                  label: Text(genre),
                  selected: selected,
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _selectedGenres.add(genre);
                      } else {
                        _selectedGenres.remove(genre);
                      }
                    });
                  },
                  backgroundColor: appTheme.backgroundSubColor,
                  selectedColor: appTheme.accentColor,
                  checkmarkColor: appTheme.onAccent,
                  labelStyle: TextStyle(
                    color: selected
                        ? appTheme.onAccent
                        : appTheme.textMainColor,
                    fontFamily: "Poppins",
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: selected
                          ? appTheme.accentColor
                          : Colors.transparent,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnimeStep(bool isMobile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Select your top 5–10 anime",
          style: TextStyle(
            color: appTheme.textMainColor,
            fontFamily: "Poppins",
            fontSize: 23,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          "${_selectedAnimes.length} / $_maxAnimes selected (minimum $_minAnimes)",
          style: TextStyle(
            color: _selectedAnimes.length >= _minAnimes
                ? appTheme.accentColor
                : appTheme.textSubColor,
            fontFamily: "NunitoSans",
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        if (_selectedAnimes.isNotEmpty) ...[
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _selectedAnimes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final anime = _selectedAnimes[index];
                return InputChip(
                  label: Text(
                    anime.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: appTheme.onAccent,
                      fontSize: 12,
                      fontFamily: "Poppins",
                    ),
                  ),
                  backgroundColor: appTheme.accentColor,
                  deleteIconColor: appTheme.onAccent,
                  onDeleted: () => _toggleAnime(anime),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          style: TextStyle(
            color: appTheme.textMainColor,
            fontFamily: "Poppins",
          ),
          decoration: InputDecoration(
            hintText: "Search anime to add...",
            hintStyle: TextStyle(
              color: appTheme.textSubColor.withValues(alpha: 0.7),
            ),
            filled: true,
            fillColor: appTheme.backgroundSubColor,
            prefixIcon: Icon(Icons.search_rounded, color: appTheme.accentColor),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear_rounded,
                      color: appTheme.textSubColor,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      _loadInitialAnimes();
                    },
                  )
                : null,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _loadingAnime
              ? Center(
                  child: CircularProgressIndicator(color: appTheme.accentColor),
                )
              : GridView.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: isMobile ? 130 : 160,
                    mainAxisExtent: isMobile ? 195 : 225,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: _catalogAnimes.length,
                  itemBuilder: (context, index) {
                    final anime = _catalogAnimes[index];
                    final selected = _selectedAnimes.any(
                      (a) => a.id == anime.id,
                    );
                    return InkWell(
                      onTap: () => _toggleAnime(anime),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? appTheme.accentColor
                                : Colors.transparent,
                            width: 2.5,
                          ),
                          color: appTheme.backgroundSubColor,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (anime.cover.isNotEmpty)
                              Image.network(
                                anime.cover,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  color: appTheme.backgroundSubColor,
                                ),
                              ),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Colors.black87,
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                                child: Text(
                                  anime.displayTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontFamily: "Poppins",
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            if (selected)
                              Positioned(
                                top: 6,
                                right: 6,
                                child: CircleAvatar(
                                  radius: 13,
                                  backgroundColor: appTheme.accentColor,
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: appTheme.onAccent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
