import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_page.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_surface.dart';
import 'package:wayhunter_mobile/features/leaderboards/data/leaderboard_preview.dart';
import 'package:wayhunter_mobile/features/leaderboards/data/module_leaderboard_api.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/games/presentation/game_imperial_ui.dart';
import 'package:wayhunter_mobile/shared/domain/models/navigation_refs.dart';
import 'package:wayhunter_mobile/shared/presentation/person2_content.dart';

// ============================================================
// MODULE INFORMATION
// ============================================================

extension on ModuleId {
  String get category => switch (this) {
    ModuleId.traveler => 'Traveller',
    ModuleId.hunter => 'Hunter',
    ModuleId.game => 'Game',
  };

  String get previewMetric => switch (this) {
    ModuleId.traveler => 'valid finished trips',
    ModuleId.hunter => 'approved Hunter Coins',
    ModuleId.game => 'approved Game Coins',
  };
}

// ============================================================
// ROYAL LEADERBOARD THEME
// ============================================================

abstract final class _RoyalTheme {
  static const navy = Color(0xFF09274F);
  static const blue = Color(0xFF0755A5);

  static const gold = Color(0xFFC89A35);
  static const lightGold = Color(0xFFFFD77D);
  static const silver = Color(0xFF8495AA);
  static const bronze = Color(0xFFB47743);
  static const muted = Color(0xFF526D8B);

  static const radius = BorderRadius.only(
    topLeft: Radius.circular(10),
    topRight: Radius.circular(25),
    bottomLeft: Radius.circular(25),
    bottomRight: Radius.circular(10),
  );

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF071C3E), Color(0xFF104781), Color(0xFF0875B5)],
  );
}

// ============================================================
// LEADERBOARD HOME
// ============================================================

class LeaderboardHomeScreen extends StatefulWidget {
  const LeaderboardHomeScreen({
    super.key,
    required this.initialModule,
    this.previewLoader = loadLeaderboardPreview,
    this.api,
  });

  final ModuleId initialModule;
  final LeaderboardPreviewLoader previewLoader;
  final ModuleLeaderboardApi? api;

  @override
  State<LeaderboardHomeScreen> createState() => _LeaderboardHomeScreenState();
}

class _LeaderboardHomeScreenState extends State<LeaderboardHomeScreen> {
  late ModuleId _module = widget.initialModule;

  Future<List<LeaderboardEntry>?>? _preview;

  void _loadPreview() {
    _preview = Future.sync(() => widget.previewLoader(_module))
        .then<List<LeaderboardEntry>?>(
          (entries) => entries,
          onError: (Object _) => null,
        );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.api case final api?) {
      return _ServerLeaderboard(api: api);
    }

    final preview = _preview;

    return Person2Content(
      children: [
        const _RoyalHeader(),

        Wrap(
          spacing: WayhunterLayout.small,
          runSpacing: WayhunterLayout.small,
          children: [
            for (final module in ModuleId.values)
              ChoiceChip(
                label: Text(module.category),
                selected: module == _module,
                selectedColor: WayhunterColors.moduleAccent(module),
                onSelected: (selected) {
                  if (!selected) return;

                  setState(() {
                    _module = module;

                    if (_preview != null) {
                      _loadPreview();
                    }
                  });
                },
              ),
          ],
        ),

        WayhunterHeader(title: '${_module.category} rankings'),

        if (kDebugMode)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() {
                if (_preview == null) {
                  _loadPreview();
                } else {
                  _preview = null;
                }
              }),
              child: Text(
                preview == null ? 'Open DEMO preview' : 'Exit DEMO preview',
              ),
            ),
          ),

        if (preview == null)
          const WayhunterUnavailableView(
            title: 'Rankings unavailable',
            message: 'Official rankings are currently unavailable.',
          )
        else ...[
          const _DemoLabel(),

          FutureBuilder<List<LeaderboardEntry>?>(
            future: preview,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(WayhunterLayout.large),
                  child: WayhunterLoadingView(label: 'Loading DEMO rankings'),
                );
              }

              final entries = snapshot.data;

              if (entries == null) {
                return WayhunterErrorView(
                  title: 'Could not load DEMO rankings',
                  onRetry: () => setState(_loadPreview),
                );
              }

              if (entries.isEmpty) {
                return const WayhunterEmptyView(title: 'No DEMO rankings yet');
              }

              return Column(
                children: [
                  for (final entry in entries)
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: WayhunterLayout.small,
                      ),
                      child: WayhunterSurfaceCard(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          selected: entry.user.id == previewCurrentUser.id,
                          selectedColor: WayhunterColors.moduleInk(_module),
                          title: Text(entry.displayName),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                label: 'Position ${entry.position}',
                                excludeSemantics: true,
                                child: Text('#${entry.position}'),
                              ),

                              if (entry.user.id == previewCurrentUser.id)
                                const Text('You (DEMO)'),

                              if (entry.score case final score?)
                                Text('$score ${_module.previewMetric}'),
                            ],
                          ),
                          trailing: isNavigationId(entry.user.id)
                              ? const Icon(Icons.chevron_right)
                              : null,
                          onTap: isNavigationId(entry.user.id)
                              ? () => _openRanking(context, entry.user, entries)
                              : null,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  void _openRanking(
    BuildContext context,
    UserRef user,
    List<LeaderboardEntry> entries,
  ) {
    final module = _module;

    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            _UserRankingScreen(module: module, user: user, entries: entries),
      ),
    );
  }
}

// ============================================================
// ANIMATED BLUE AND GOLD FRAME
// ============================================================

class _RoyalFrame extends StatelessWidget {
  const _RoyalFrame({required this.child, this.animated = true});

  final Widget child;
  final bool animated;

  @override
  Widget build(BuildContext context) {
    if (!animated) {
      return Container(
        padding: const EdgeInsets.all(1.3),
        decoration: BoxDecoration(
          borderRadius: _RoyalTheme.radius,
          border: Border.all(color: const Color(0xFF92BFEA)),
        ),
        child: child,
      );
    }

    return GameImperialMotion(
      builder: (animation) => AnimatedBuilder(
        animation: animation,
        builder: (context, content) => Container(
          padding: const EdgeInsets.all(1.6),
          decoration: BoxDecoration(
            borderRadius: _RoyalTheme.radius,
            gradient: SweepGradient(
              transform: GradientRotation(animation.value * 6.283185),
              colors: const [
                Color(0xFF0755A5),
                Color(0xFF7BD3FF),
                Color(0xFFFFD77D),
                Color(0xFFC89A35),
                Color(0xFF0755A5),
              ],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x25103F77),
                blurRadius: 13,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: content,
        ),
        child: child,
      ),
    );
  }
}

// ============================================================
// GOLDEN TROPHY ANIMATION
// ============================================================

class _RoyalTrophy extends StatelessWidget {
  const _RoyalTrophy();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      height: 78,
      child: GameImperialMotion(
        builder: (animation) => AnimatedBuilder(
          animation: animation,
          builder: (context, child) => Stack(
            alignment: Alignment.center,
            children: [
              Transform.rotate(
                angle: animation.value * 6.283185,
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0x88FFD77D)),
                  ),
                  child: const Align(
                    alignment: Alignment.topCenter,
                    child: Icon(
                      Icons.auto_awesome,
                      color: _RoyalTheme.lightGold,
                      size: 13,
                    ),
                  ),
                ),
              ),

              Transform.translate(
                offset: Offset(0, -animation.value * 4),
                child: child,
              ),

              const Positioned(
                left: 0,
                bottom: 10,
                child: Icon(
                  Icons.auto_awesome,
                  color: _RoyalTheme.lightGold,
                  size: 14,
                ),
              ),

              const Positioned(
                right: 0,
                top: 12,
                child: Icon(
                  Icons.auto_awesome,
                  color: _RoyalTheme.lightGold,
                  size: 12,
                ),
              ),
            ],
          ),
          child: Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFE9A6),
                  Color(0xFFD8A83F),
                  Color(0xFF9B6819),
                ],
              ),
              border: Border.all(color: const Color(0xFFFFE6A0), width: 2),
              boxShadow: const [
                BoxShadow(color: Color(0x55FFD36A), blurRadius: 15),
              ],
            ),
            child: const Icon(
              Icons.emoji_events_rounded,
              color: Colors.white,
              size: 38,
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// OFFICIAL LOGO AND CHAMPIONSHIP HEADER
// ============================================================

class _RoyalHeader extends StatelessWidget {
  const _RoyalHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Image.asset(
            'assets/images/branding/wayhunter_logo.png',
            width: 150,
            height: 65,
            fit: BoxFit.contain,
          ),
        ),

        const SizedBox(height: 5),

        _RoyalFrame(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 13),
            decoration: const BoxDecoration(
              borderRadius: _RoyalTheme.radius,
              gradient: _RoyalTheme.gradient,
            ),
            child: Column(
              children: [
                const _RoyalTrophy(),

                const Text(
                  'Leaderboard',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    height: 1.1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -.6,
                  ),
                ),

                const SizedBox(height: 8),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFFFFE8A5),
                        Color(0xFFD9AB42),
                        Color(0xFFFFD77D),
                      ],
                    ),
                  ),
                  child: const Text(
                    'CHAMPIONS OF DISCOVERY',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _RoyalTheme.navy,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .8,
                    ),
                  ),
                ),

                const SizedBox(height: 7),

                const Text(
                  'Explore more. Rise higher.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFFD0E6FF),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// HUNTER AND GAME SELECTION BUTTONS
// ============================================================

class _RoyalCategoryButton extends StatelessWidget {
  const _RoyalCategoryButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: _RoyalFrame(
        animated: selected,
        child: Material(
          color: Colors.transparent,
          borderRadius: _RoyalTheme.radius,
          child: InkWell(
            borderRadius: _RoyalTheme.radius,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              decoration: BoxDecoration(
                borderRadius: _RoyalTheme.radius,
                gradient: selected
                    ? _RoyalTheme.gradient
                    : const LinearGradient(
                        colors: [Colors.white, Color(0xFFF0F7FF)],
                      ),
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    color: selected ? Colors.white : _RoyalTheme.blue,
                    size: 24,
                  ),

                  const SizedBox(width: 8),

                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: selected ? Colors.white : _RoyalTheme.navy,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),

                  if (selected)
                    const Icon(
                      Icons.check_circle,
                      color: _RoyalTheme.lightGold,
                      size: 18,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// RANKING SECTION HEADER
// ============================================================

class _RoyalRankingTitle extends StatelessWidget {
  const _RoyalRankingTitle({required this.module, required this.onRefresh});

  final String module;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final isGame = module == 'game';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 7, 5, 7),
      decoration: BoxDecoration(
        borderRadius: _RoyalTheme.radius,
        gradient: _RoyalTheme.gradient,
        border: Border.all(color: _RoyalTheme.gold),
      ),
      child: Row(
        children: [
          Icon(
            isGame ? Icons.sports_esports_outlined : Icons.explore_outlined,
            color: _RoyalTheme.lightGold,
            size: 25,
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              '${isGame ? 'Game' : 'Hunter'} rankings',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),

          IconButton(
            tooltip: 'Refresh rankings',
            onPressed: onRefresh,
            icon: const Icon(
              Icons.refresh_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// REAL RANKING CARD
// ============================================================

class _RoyalRankingCard extends StatelessWidget {
  const _RoyalRankingCard({
    required this.position,
    required this.name,
    required this.score,
  });

  final int position;
  final String name;
  final String score;

  Color get _rankColor => switch (position) {
    1 => _RoyalTheme.gold,
    2 => _RoyalTheme.silver,
    3 => _RoyalTheme.bronze,
    _ => _RoyalTheme.blue,
  };

  @override
  Widget build(BuildContext context) {
    final color = _rankColor;
    final topThree = position >= 1 && position <= 3;

    final initial = name.trim().isEmpty
        ? '?'
        : String.fromCharCode(name.trim().runes.first).toUpperCase();

    return _RoyalFrame(
      animated: position == 1,
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          borderRadius: _RoyalTheme.radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white,
              if (position == 1)
                const Color(0xFFFFF6DE)
              else
                const Color(0xFFF0F7FF),
            ],
          ),
          border: Border.all(color: color.withValues(alpha: .65)),
        ),
        child: Row(
          children: [
            // Actual rank medal.

            Semantics(
              label: 'Position $position',
              excludeSemantics: true,
              child: SizedBox(
                width: 48,
                height: 49,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [color.withValues(alpha: .5), color],
                        ),
                        border: Border.all(color: color, width: 1.5),
                      ),
                      child: Center(
                        child: Text(
                          '#$position',
                          style: TextStyle(
                            color: position == 1
                                ? _RoyalTheme.navy
                                : Colors.white,
                            fontSize: position > 99 ? 10 : 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),

                    if (topThree)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Icon(
                          position == 1
                              ? Icons.workspace_premium
                              : Icons.military_tech_rounded,
                          color: color,
                          size: 17,
                        ),
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(width: 9),

            // Initial-based avatar.
            // No fake profile photographs.
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF1767AF), Color(0xFF09274F)],
                ),
                border: Border.all(color: color, width: 2),
              ),
              child: Center(
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),

            const SizedBox(width: 10),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _RoyalTheme.navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    switch (position) {
                      1 => 'Champion',
                      2 => 'Second place',
                      3 => 'Third place',
                      _ => 'Rank $position',
                    },
                    style: TextStyle(
                      color: color,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 7),

            // Actual score from server.
            Container(
              constraints: const BoxConstraints(maxWidth: 82, minWidth: 52),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: color.withValues(alpha: .30)),
              ),
              child: Column(
                children: [
                  Icon(Icons.stars_rounded, color: color, size: 19),

                  const SizedBox(height: 2),

                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      score,
                      style: const TextStyle(
                        color: _RoyalTheme.navy,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),

                  const Text(
                    'SCORE',
                    style: TextStyle(
                      color: _RoyalTheme.muted,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// PAGINATION CONTROLS
// ============================================================

class _RoyalPagination extends StatelessWidget {
  const _RoyalPagination({
    required this.range,
    required this.onPrevious,
    required this.onNext,
  });

  final String range;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .8),
        borderRadius: _RoyalTheme.radius,
        border: Border.all(color: const Color(0xFFB6D4F2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextButton(
              onPressed: onPrevious,
              style: TextButton.styleFrom(
                foregroundColor: _RoyalTheme.blue,
                padding: const EdgeInsets.symmetric(horizontal: 3),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chevron_left_rounded, size: 20),
                  Flexible(
                    child: Text(
                      'Previous',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF4FF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              range,
              style: const TextStyle(
                color: _RoyalTheme.navy,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),

          Expanded(
            child: TextButton(
              onPressed: onNext,
              style: TextButton.styleFrom(
                foregroundColor: _RoyalTheme.blue,
                padding: const EdgeInsets.symmetric(horizontal: 3),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Next',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// SERVER LEADERBOARD
// ============================================================

class _ServerLeaderboard extends StatefulWidget {
  const _ServerLeaderboard({required this.api});

  final ModuleLeaderboardApi api;

  @override
  State<_ServerLeaderboard> createState() => _ServerLeaderboardState();
}

class _ServerLeaderboardState extends State<_ServerLeaderboard> {
  String? _module;

  int _offset = 0;

  static const int _pageSize = 5;

  Future<List<ModuleRanking>>? _rankings;

  // Preserve existing server ranking request.

  void _select(String module) {
    setState(() {
      _module = module;
      _offset = 0;
      _rankings = widget.api.read(module);
    });
  }

  @override
  void didUpdateWidget(covariant _ServerLeaderboard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.api != widget.api) {
      _offset = 0;

      final module = _module;

      _rankings = module == null ? null : widget.api.read(module);
    }
  }

  Widget _categorySelection() {
    return Row(
      children: [
        Expanded(
          child: _RoyalCategoryButton(
            label: 'Hunter',
            icon: Icons.explore_outlined,
            selected: _module == 'hunter',
            onTap: () => _select('hunter'),
          ),
        ),

        const SizedBox(width: 10),

        Expanded(
          child: _RoyalCategoryButton(
            label: 'Game',
            icon: Icons.sports_esports_outlined,
            selected: _module == 'game',
            onTap: () => _select('game'),
          ),
        ),
      ],
    );
  }

  Widget _chooseActivity() {
    return GameImperialCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          const Icon(
            Icons.leaderboard_outlined,
            size: 42,
            color: _RoyalTheme.gold,
          ),

          const SizedBox(height: 12),

          const Text(
            'Choose Your Arena',
            style: TextStyle(
              color: _RoyalTheme.navy,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),

          const SizedBox(height: 7),

          const Text(
            'Select Hunter or Game to discover the official rankings.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _RoyalTheme.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _rankingError() {
    return GameImperialCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 40,
            color: _RoyalTheme.gold,
          ),

          const SizedBox(height: 10),

          const Text(
            'Could not load rankings',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _RoyalTheme.navy,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),

          const SizedBox(height: 7),

          const Text(
            'Check your connection and try again.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _RoyalTheme.muted, fontSize: 12),
          ),

          const SizedBox(height: 13),

          GameImperialButton(
            label: 'Retry',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _module == null ? null : () => _select(_module!),
          ),
        ],
      ),
    );
  }

  Widget _emptyRankings() {
    return GameImperialCard(
      padding: const EdgeInsets.all(20),
      child: const Column(
        children: [
          Icon(Icons.emoji_events_outlined, color: _RoyalTheme.gold, size: 46),

          SizedBox(height: 12),

          Text(
            'No rankings yet.',
            style: TextStyle(
              color: _RoyalTheme.navy,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),

          SizedBox(height: 7),

          Text(
            'Official rankings will appear here when available.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _RoyalTheme.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _rankingContent() {
    return FutureBuilder<List<ModuleRanking>>(
      future: _rankings,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(28),
            child: Column(
              children: [
                CircularProgressIndicator(
                  color: _RoyalTheme.blue,
                  strokeWidth: 2.5,
                ),

                SizedBox(height: 12),

                Text(
                  'Loading official rankings...',
                  style: TextStyle(color: _RoyalTheme.muted, fontSize: 12),
                ),
              ],
            ),
          );
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return _rankingError();
        }

        final rows = snapshot.requireData;

        if (rows.isEmpty) {
          return _emptyRankings();
        }

        // Keep the exact ranking order returned by backend.

        final offset = _offset.clamp(0, rows.length - 1).toInt();

        final end = (offset + _pageSize).clamp(0, rows.length).toInt();

        final pageRows = rows
            .skip(offset)
            .take(_pageSize)
            .toList(growable: false);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            for (final row in pageRows)
              _RoyalRankingCard(
                position: row.position,
                name: row.name,
                score: '${row.score}',
              ),

            const SizedBox(height: 3),

            _RoyalPagination(
              range: '${offset + 1}-$end',
              onPrevious: offset == 0
                  ? null
                  : () => setState(() {
                      _offset = (offset - _pageSize)
                          .clamp(0, rows.length - 1)
                          .toInt();
                    }),
              onNext: end >= rows.length
                  ? null
                  : () => setState(() {
                      _offset = end;
                    }),
            ),

            Center(
              child: Text(
                '${rows.length} ranking entries',
                style: const TextStyle(
                  color: _RoyalTheme.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthBlueBackground(
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 5, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              const _RoyalHeader(),

              const Text(
                'Choose an activity to see its rankings.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _RoyalTheme.navy,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),

              _categorySelection(),

              if (_module == null)
                _chooseActivity()
              else ...[
                _RoyalRankingTitle(
                  module: _module!,
                  onRefresh: () => _select(_module!),
                ),

                _rankingContent(),
              ],

              const SizedBox(height: 7),

              const Text(
                'REAL WORLD. REAL ADVENTURES.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _RoyalTheme.gold,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// EXISTING DEMO RANKING DETAILS
// ============================================================

class _UserRankingScreen extends StatelessWidget {
  const _UserRankingScreen({
    required this.module,
    required this.user,
    required this.entries,
  });

  final ModuleId module;
  final UserRef user;
  final List<LeaderboardEntry> entries;

  @override
  Widget build(BuildContext context) {
    final entry = entries
        .where((entry) => entry.user.id == user.id)
        .firstOrNull;

    return WayhunterPageScaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Image.asset(
          'assets/images/branding/wayhunter_logo.png',
          height: 42,
          fit: BoxFit.contain,
        ),
      ),
      body: Person2Content(
        children: [
          const WayhunterHeader(title: 'Ranking detail'),

          const _DemoLabel(),

          if (entry == null)
            const WayhunterUnavailableView(title: 'Ranking detail unavailable')
          else
            WayhunterSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WayhunterHeader(
                    title: entry.displayName,
                    subtitle: '${module.category} ranking',
                  ),

                  Text('Position #${entry.position}'),

                  if (entry.score case final score?)
                    Text('$score ${module.previewMetric}'),

                  if (user.id == previewCurrentUser.id)
                    const Text('You (DEMO)'),
                ],
              ),
            ),

          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Back to Leaderboard'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// DEVELOPMENT DEMO LABEL
// ============================================================

class _DemoLabel extends StatelessWidget {
  const _DemoLabel();

  @override
  Widget build(BuildContext context) {
    return const WayhunterStatusIndicator(
      label: 'DEMO Â· Sample rankings',
      tone: WayhunterStatusTone.warning,
    );
  }
}
