import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../focus/covered_route_focus_boundary.dart';
import '../focus/dpad_navigator.dart';
import '../focus/focusable_button.dart';
import '../focus/hub_vertical_navigation.dart';
import '../focus/locked_hub_controller.dart';

import '../media/media_item.dart';
import '../media/ids.dart';
import '../media/media_hub.dart';
import '../widgets/toolbar_scrim.dart';
import '../widgets/system_clock.dart';
import '../providers/discover_provider.dart';
import '../profiles/active_profile_provider.dart';
import '../profiles/profile_avatar.dart';
import '../widgets/hub_section.dart';
import '../widgets/loading_indicator_box.dart';
import '../services/settings_service.dart';
import '../widgets/settings_builder.dart';
import '../widgets/tv_browse_rail.dart';
import '../widgets/tv_spotlight_scaffold.dart';
import '../widgets/home_feature.dart';
import '../widgets/media_grid_delegate.dart';
import '../mixins/refreshable.dart';
import '../mixins/tab_visibility_aware.dart';
import '../i18n/strings.g.dart';
import '../utils/app_logger.dart';
import '../utils/snackbar_helper.dart';
import '../utils/platform_detector.dart';
import '../utils/layout_constants.dart';
import '../utils/provider_extensions.dart';
import '../theme/mono_tokens.dart';
import 'libraries/content_state_builder.dart';
import 'libraries/state_messages.dart';
import 'main_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, this.onOpenProfileMenu});

  final Future<void> Function(BuildContext)? onOpenProfileMenu;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen>
    with Refreshable, ManualRefreshable, FullRefreshable, TabVisibilityAware, FocusableTab, WidgetsBindingObserver {
  /// Data + refresh policy live in [DiscoverProvider]; this state keeps only
  /// UI concerns (hero carousel, focus, spotlight). The proxy getters keep
  /// the build code reading naturally.
  late final DiscoverProvider _discover;
  int _seenLoadGeneration = 0;

  List<MediaItem> get _onDeck => _discover.onDeck;
  List<MediaHub> get _hubs => _discover.hubs;
  bool get _hasMoreContinueWatching => _discover.hasMoreContinueWatching;
  bool get _isLoading => _discover.isLoading;
  bool get _areHubsLoading => _discover.areHubsLoading;
  String? get _errorMessage => _discover.errorMessage == null ? null : t.errors.unableToLoad(context: t.common.home);

  final ScrollController _scrollController = ScrollController();
  bool _isTabVisible = true;

  bool _initialLoadComplete = false;
  bool _pendingTvBrowseRailFocus = false;

  /// The armed rail claim is the screen's first focus (its initial load),
  /// which a root route covering the session holds for the uncover instead of
  /// dropping; see [TvBrowseRailState.requestInitialFocus].
  bool _pendingTvBrowseRailFocusIsInitial = false;

  /// Primary focus when the rail claim was armed, or the stand-in it parked
  /// on; see [_railClaimAbandoned] and [_parkRailClaim].
  FocusNode? _railClaimFocusOrigin;

  GlobalKey<HubSectionState>? _continueWatchingHubKey;
  final Map<String, GlobalKey<HubSectionState>> _hubKeysByIdentity = {};
  List<GlobalKey<HubSectionState>> _orderedHubKeys = const [];
  final _tvBrowseRailKey = GlobalKey<TvBrowseRailState>();
  final _spotlight = TvSpotlightController();
  final _hubFocusMemory = HubFocusMemory();

  final _profileMenuFocusNode = FocusNode(debugLabel: 'discover_profile_menu');

  /// The TV states that can hold focus while the rail has no content.
  final _tvRetryFocusNode = FocusNode(debugLabel: 'discover_tv_retry');
  final _tvEmptyFocusNode = FocusNode(debugLabel: 'discover_tv_empty');

  String _hubIdentity(MediaHub hub) => '${hub.serverId ?? ''}:${hub.identifier ?? hub.id}';

  /// Rebuild the per-hub focus keys, keyed by hub *identity* rather than
  /// list position so a row's focus memory follows it when the provider
  /// re-sorts hubs (library-order change). Existing keys are reused to avoid
  /// mass deep unmounts (ARM32 stack overflow during finalizeTree);
  /// duplicate identities get positional suffixes so two rows can never
  /// share a GlobalKey.
  void _updateHubKeys() {
    final occurrences = <String, int>{};
    final liveIdentities = <String>{};
    final ordered = <GlobalKey<HubSectionState>>[];
    for (final hub in _hubs) {
      var identity = _hubIdentity(hub);
      final occurrence = occurrences.update(identity, (n) => n + 1, ifAbsent: () => 0);
      if (occurrence > 0) identity = '$identity#$occurrence';
      liveIdentities.add(identity);
      ordered.add(_hubKeysByIdentity.putIfAbsent(identity, GlobalKey<HubSectionState>.new));
    }
    _hubKeysByIdentity.removeWhere((identity, _) => !liveIdentities.contains(identity));
    _orderedHubKeys = ordered;
    _continueWatchingHubKey ??= GlobalKey<HubSectionState>();
  }

  List<GlobalKey<HubSectionState>> get _allHubKeys {
    final keys = <GlobalKey<HubSectionState>>[];
    if (_continueWatchingHubKey != null && _onDeck.isNotEmpty) {
      keys.add(_continueWatchingHubKey!);
    }
    keys.addAll(_orderedHubKeys);
    return keys;
  }

  // Memoized on provider list identity (the provider always replaces _onDeck/
  // _hubs with fresh instances on change, never mutates in place) so unrelated
  // rebuilds hand TvBrowseRail the same hubs list and its didUpdateWidget
  // fast path — and the cached rail widget below — kick in.
  List<MediaHub>? _tvBrowseHubsCache;
  (List<MediaItem>, List<MediaHub>, bool, String)? _tvBrowseHubsCacheKey;

  List<MediaHub> get _tvBrowseHubs {
    final key = (_onDeck, _hubs, _hasMoreContinueWatching, t.discover.continueWatching);
    if (_tvBrowseHubsCache != null && key == _tvBrowseHubsCacheKey) return _tvBrowseHubsCache!;
    final hubs = <MediaHub>[];
    if (_onDeck.isNotEmpty) {
      hubs.add(_continueWatchingHub);
    }
    hubs.addAll(_hubs.where((hub) => hub.items.isNotEmpty));
    _tvBrowseHubsCache = hubs;
    _tvBrowseHubsCacheKey = key;
    return hubs;
  }

  /// The synthesized Continue Watching row, rendered ahead of the backend hubs
  /// on both the mobile list and the TV rail.
  MediaHub get _continueWatchingHub => MediaHub(
    id: 'continue_watching',
    title: t.discover.continueWatching,
    type: 'mixed',
    identifier: '_continue_watching_',
    size: _onDeck.length + (_hasMoreContinueWatching ? 1 : 0),
    more: _hasMoreContinueWatching,
    items: _onDeck,
  );

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
  }

  void _focusTopBoundary() {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    if (_profileMenuFocusNode.parent != null) _profileMenuFocusNode.requestFocus();
    _scrollToTop();
  }

  void _focusFirstHub() {
    final keys = _allHubKeys;
    if (keys.isEmpty) return;
    final firstRow = keys.first.currentState;
    if (firstRow != null) {
      firstRow.requestFocusFromMemory();
    } else if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isTabVisible && (ModalRoute.of(context)?.isCurrent ?? false)) {
          keys.first.currentState?.requestFocusFromMemory();
        }
      });
    }
  }

  void _focusTvBrowseRailWhenReady({bool initial = false}) {
    if (!PlatformDetector.isTV()) return;
    if (!_isTabVisible || !(ModalRoute.of(context)?.isCurrent ?? false)) {
      _pendingTvBrowseRailFocus = false;
      return;
    }

    _pendingTvBrowseRailFocus = true;
    _pendingTvBrowseRailFocusIsInitial = initial;
    _railClaimFocusOrigin = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_isTabVisible || !(ModalRoute.of(context)?.isCurrent ?? false)) {
        _pendingTvBrowseRailFocus = false;
        return;
      }
      if (_tvBrowseHubs.isEmpty) {
        _parkRailClaim();
        return;
      }
      final rail = _tvBrowseRailKey.currentState;
      if (rail == null) return;
      _claimTvBrowseRail(rail);
    });
  }

  void _claimTvBrowseRail(TvBrowseRailState rail) {
    _pendingTvBrowseRailFocus = false;
    if (_pendingTvBrowseRailFocusIsInitial) {
      rail.requestInitialFocus();
    } else {
      rail.requestFocus();
    }
  }

  /// While the rail has nothing to show, rest the armed claim on the control
  /// standing in for it (Retry on error or the empty state) and keep it armed
  /// so hubs landing later still take focus. During loading, the claim waits.
  void _parkRailClaim() {
    final FocusNode node;
    if (_errorMessage != null) {
      node = _tvRetryFocusNode;
    } else if (_isLoading || _areHubsLoading) {
      return;
    } else {
      node = _tvEmptyFocusNode;
    }
    if (node.parent == null) return;
    if (_pendingTvBrowseRailFocusIsInitial) {
      CoveredRouteFocusBoundary.requestInitialFocus(context, node);
    } else {
      node.requestFocus();
    }
    // A request held under a covering route leaves focus where the claim was
    // armed; that stays the origin until the cover lifts and replays it.
    if (node.canRequestFocus) _railClaimFocusOrigin = node;
  }

  /// Retry leaves the tree as soon as the pass starts, so arm the rail claim
  /// first: whatever replaces it — the rail, Retry again, or the empty state on an
  /// empty result — inherits focus.
  void _retryTvLoad() {
    _focusTvBrowseRailWhenReady();
    unawaited(_discover.load());
  }

  /// A rail-focus request stays armed while the rail has no hubs to focus
  /// (empty first load), so hubs landing later still receive it. It must not
  /// outlive the user's own navigation: hubs arriving minutes later would
  /// yank the remote off a control the user has since moved to, such as a sidebar item.
  ///
  /// Where focus *sits* cannot tell those apart — MainScreen hands a tab over
  /// while focus is still on the sidebar item that selected it, and that
  /// request is as live as one made from a bare scope. What distinguishes a
  /// stale claim is that focus *moved* off the node it was armed or parked
  /// on. A bare scope — MainScreen's content scope before any child has
  /// focus — is "nowhere yet", not a destination.
  bool get _railClaimAbandoned {
    final node = FocusManager.instance.primaryFocus;
    if (node == null || node is FocusScopeNode || node.context == null) return false;
    return !identical(node, _railClaimFocusOrigin);
  }

  void _applyPendingTvBrowseRailFocus() {
    if (!_pendingTvBrowseRailFocus) return;
    if (_railClaimAbandoned) {
      _pendingTvBrowseRailFocus = false;
      return;
    }
    _focusTvBrowseRailWhenReady(initial: _pendingTvBrowseRailFocusIsInitial);
  }

  /// Handle vertical navigation between hubs
  /// Returns true if the navigation was handled
  bool _handleVerticalNavigation(int hubIndex, bool isUp) {
    final keys = _allHubKeys;
    return navigateVerticalHubRows(
      hubCount: keys.length,
      hubIndex: hubIndex,
      isUp: isUp,
      onTopBoundary: _focusTopBoundary,
      requestFocus: (targetIndex) {
        keys[targetIndex].currentState?.requestFocusFromMemory();
      },
    );
  }

  void _navigateToSidebar() {
    MainScreenFocusScope.focusSidebarOf(context);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _discover = context.read<DiscoverProvider>();
    _seenLoadGeneration = _discover.loadGeneration;
    _discover.addListener(_onDiscoverChanged);
    _updateHubKeys();
    unawaited(_discover.load());
  }

  /// Mirror provider changes into this state's UI concerns: rebuild, apply
  /// pending TV-rail focus, and keep the hero carousel index in sync — a
  /// fresh [DiscoverProvider.load] resets it, a background Continue Watching
  /// refresh only clamps it.
  /// Everything the build reads from the provider (list identities — the
  /// provider replaces lists on change — plus the scalar flags). Notifies
  /// that leave this unchanged (e.g. a watch-state-driven Continue Watching
  /// refresh that found nothing new) skip the setState so the whole screen —
  /// TV rail included — is not rebuilt for nothing.
  (List<MediaItem>, List<MediaHub>, bool, bool, bool, String?) get _renderSignature =>
      (_onDeck, _hubs, _hasMoreContinueWatching, _isLoading, _areHubsLoading, _discover.errorMessage);

  (List<MediaItem>, List<MediaHub>, bool, bool, bool, String?)? _seenRenderSignature;

  void _onDiscoverChanged() {
    if (!mounted) return;
    final generation = _discover.loadGeneration;
    final isNewLoad = generation != _seenLoadGeneration;
    _seenLoadGeneration = generation;
    final signature = _renderSignature;
    if (isNewLoad || signature != _seenRenderSignature) {
      _seenRenderSignature = signature;
      setState(_updateHubKeys);
    }
    _applyPendingTvBrowseRailFocus();
    if (!_initialLoadComplete) {
      final hasContent = _onDeck.isNotEmpty || _hubs.isNotEmpty;
      if (PlatformDetector.isTV() && (hasContent || (!_isLoading && !_areHubsLoading))) {
        _initialLoadComplete = true;
        _focusTvBrowseRailWhenReady(initial: true);
      } else if (!PlatformDetector.isTV() && hasContent) {
        _initialLoadComplete = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) _focusFirstHub();
        });
      }
    }
  }

  @override
  void dispose() {
    _discover.removeListener(_onDiscoverChanged);
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    _profileMenuFocusNode.dispose();
    _tvRetryFocusNode.dispose();
    _tvEmptyFocusNode.dispose();
    _spotlight.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final startedFullPass = _discover.refreshIfStale();
      if (!startedFullPass && (Platform.isIOS || Platform.isAndroid)) {
        unawaited(_discover.refreshContinueWatching());
      }
    }
  }

  @override
  void onTabHidden() {
    _isTabVisible = false;
    _pendingTvBrowseRailFocus = false;
  }

  @override
  void onTabShown() {
    _isTabVisible = true;
    _discover.refreshIfStale();
  }

  @override
  void focusActiveTabIfReady() {
    if (PlatformDetector.isTV()) {
      _focusTvBrowseRailWhenReady();
      return;
    }
    if (PlatformDetector.isMobile(context) && _profileMenuFocusNode.parent != null) {
      _focusTopBoundary();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isTabVisible && (ModalRoute.of(context)?.isCurrent ?? false)) {
        _focusFirstHub();
      }
    });
  }

  @override
  void manualRefresh() => unawaited(_refreshManually());

  Future<void> _refreshManually() async {
    final outcome = await _discover.refreshNow();
    if (!mounted) return;
    switch (outcome) {
      case DiscoverRefreshOutcome.failed:
        showErrorSnackBar(context, t.errors.unableToLoad(context: t.common.home));
      case DiscoverRefreshOutcome.degraded:
        appLogger.w('Discover refresh completed with partial server failures');
      case DiscoverRefreshOutcome.cancelled:
      case DiscoverRefreshOutcome.refreshed:
        break;
    }
  }

  // Public method to refresh content (for normal navigation)
  @override
  void refresh() {
    // A stale-resume refresh must also refetch the home hubs; otherwise new
    // server-side media never appears until a restart (#1646). When fresh,
    // only Continue Watching refetches — one on-deck call, zero hub calls.
    if (_discover.refreshIfStale()) return;
    unawaited(_discover.refreshContinueWatching());
  }

  // Public method to fully reload all content (for profile switches)
  @override
  void fullRefresh() {
    unawaited(_discover.load());
  }

  @override
  void primeRefresh() {
    // `initState` already fired `load()`. On cold start that pass is still
    // running when the online-entry hook primes the tab, and asking again only
    // queues an identical trailing pass — the whole home fan-out twice (#1784).
    // When nothing is in flight (reconnect-from-offline, a first pass that
    // gave up because no server was online yet, or one skipped because the
    // profile was still binding) a real refresh is still owed.
    if (_discover.isLoadInFlight) return;
    fullRefresh();
  }

  /// Whether the loaded hubs span more than one connected server.
  bool _hubsSpanMultipleServers() {
    final serverIds = _hubs.where((hub) => hub.serverId != null).map((hub) => hub.serverId).toSet();
    return serverIds.length > 1;
  }

  Widget _buildOverlaidAppBar() {
    final colorScheme = Theme.of(context).colorScheme;
    final foregroundColor = colorScheme.onSurface;
    return ToolbarScrim(
      child: SizedBox(
        height: kMinInteractiveDimension,
        child: Row(
          children: [
            if (PlatformDetector.isMobile(context)) ...[
              if (widget.onOpenProfileMenu case final openProfileMenu?)
                Builder(
                  builder: (context) {
                    final profiles = context.watch<ActiveProfileProvider>();
                    final active = profiles.active;
                    if (active == null || profiles.profiles.length < 2) return const SizedBox.shrink();
                    return FocusableButton(
                      focusNode: _profileMenuFocusNode,
                      onPressed: () => unawaited(openProfileMenu(context)),
                      onNavigateDown: _focusFirstHub,
                      child: IconButton(
                        icon: ProfileAvatar(profile: active, avatarUrl: profiles.avatarUrlFor(active.id), size: 28),
                        tooltip: t.connections.switchAccount,
                        onPressed: () => unawaited(openProfileMenu(context)),
                      ),
                    );
                  },
                ),
              Expanded(
                child: Text(
                  t.discover.title,
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(color: foregroundColor, fontWeight: .bold),
                ),
              ),
            ] else
              const Spacer(),
            // TV only: a fullscreen leanback app hides the system clock, while a
            // phone status bar and a desktop menu bar already show one.
            if (PlatformDetector.isTV())
              SystemClock(
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: foregroundColor, fontWeight: .w500),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingsBuilder(
      prefs: const [
        SettingsService.showServerNameOnHubs,
        SettingsService.hideSpoilers,
        SettingsService.libraryDensity,
        SettingsService.episodePosterMode,
        SettingsService.movieThumbnails,
        SettingsService.showHeroSection,
        // The TV hero takes the height its rail leaves over.
        SettingsService.tvFullCardLayout,
        SettingsService.gridSpacing,
      ],
      builder: (context) => _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final svc = SettingsService.instance;

    if (PlatformDetector.isTV()) {
      return _buildTvContent(context);
    }

    final showServerNameOnHubs = svc.read(SettingsService.showServerNameOnHubs);
    final hubsSpanMultipleServers = _hubsSpanMultipleServers();

    final desktop = PlatformDetector.isDesktop(context);
    final homeLeadingInset = desktop ? MainScreenFocusScope.homeLeadingInsetOf(context) : 0.0;
    final toolbarSpace = kToolbarHeight + MediaQuery.paddingOf(context).top + 16;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final theme = Theme.of(context);
    final continueWatchingHub = _onDeck.isEmpty ? null : _continueWatchingHub;
    final showsFeature = desktop && svc.read(SettingsService.showHeroSection) && _tvBrowseHubs.isNotEmpty;
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final layout = desktop
              ? _desktopHomeLayout(
                  context,
                  constraints,
                  leadingInset: homeLeadingInset,
                  hasFeature: showsFeature,
                  toolbarSpace: toolbarSpace,
                )
              : null;
          return Stack(
            children: [
              Column(
                children: [
                  if (showsFeature)
                    ValueListenableBuilder<MediaItem?>(
                      valueListenable: _spotlight,
                      builder: (context, _, _) {
                        final item = _spotlight.resolve(_tvBrowseHubs);
                        return HomeFeature(
                          item: item,
                          client: context.tryGetMediaClientForServer(serverIdOrNull(item?.serverId)),
                          hideSpoilers: svc.read(SettingsService.hideSpoilers),
                          height: layout!.heroHeight,
                          backdropHeight: layout.backdropHeight,
                          leadingInset: homeLeadingInset,
                        );
                      },
                    )
                  else if (desktop)
                    SizedBox(height: layout!.heroHeight),
                  Expanded(
                    child: CustomScrollView(
                      controller: _scrollController,
                      slivers: [
                        if (!desktop) SliverToBoxAdapter(child: SizedBox(height: toolbarSpace)),
                        if (_isLoading && showsFeature) LoadingIndicatorBox.sliver,
                        if (_errorMessage != null) SliverErrorState(message: _errorMessage!, onRetry: _discover.load),
                        if (!_isLoading && _errorMessage == null) ...[
                          if (continueWatchingHub != null)
                            SliverToBoxAdapter(
                              child: HubSection(
                                key: _continueWatchingHubKey,
                                hub: continueWatchingHub,
                                leadingInset: homeLeadingInset,
                                focusMemory: _hubFocusMemory,
                                onFocusedItemChanged: desktop ? _spotlight.select : null,
                                onRefresh: _discover.updateItem,
                                onRemoveFromContinueWatching: _discover.refreshContinueWatching,
                                isInContinueWatching: true,
                                maxPosterHeight: layout?.maxPosterHeight,
                                loadMoreItems: _discover.loadAllContinueWatching,
                                onVerticalNavigation: (isUp) => _handleVerticalNavigation(0, isUp),
                                onNavigateUp: _focusTopBoundary,
                                onNavigateToSidebar: _navigateToSidebar,
                              ),
                            ),

                          // Recommendation Hubs (Trending, Top in Genre, etc.)
                          for (int i = 0; i < _hubs.length; i++)
                            SliverToBoxAdapter(
                              child: HubSection(
                                key: i < _orderedHubKeys.length ? _orderedHubKeys[i] : null,
                                hub: _hubs[i],
                                leadingInset: homeLeadingInset,
                                focusMemory: _hubFocusMemory,
                                onFocusedItemChanged: desktop ? _spotlight.select : null,
                                showServerName: showServerNameOnHubs || hubsSpanMultipleServers,
                                maxPosterHeight: layout?.maxPosterHeight,
                                onRefresh: _discover.updateItem,
                                // Hub index is i + 1 if continue watching exists, otherwise i
                                onVerticalNavigation: (isUp) =>
                                    _handleVerticalNavigation(_onDeck.isNotEmpty ? i + 1 : i, isUp),
                                onNavigateUp: (i == 0 && _onDeck.isEmpty) ? _focusTopBoundary : null,
                                onNavigateToSidebar: _navigateToSidebar,
                              ),
                            ),

                          // Show loading skeleton for hubs while they're loading
                          if (_areHubsLoading && _hubs.isEmpty)
                            for (int i = 0; i < 3; i++)
                              SliverToBoxAdapter(
                                child: Container(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: .start,
                                    children: [
                                      Container(
                                        width: 200,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.surfaceContainerHighest,
                                          borderRadius: const BorderRadius.all(Radius.circular(4)),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      SizedBox(
                                        height: 200,
                                        child: ListView.builder(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: 5,
                                          itemBuilder: (context, index) {
                                            return Container(
                                              margin: const EdgeInsets.only(right: 12),
                                              width: 140,
                                              decoration: BoxDecoration(
                                                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                                borderRadius: BorderRadius.circular(
                                                  trendyRadius(context, tokens(context).radiusSm),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                          if (_onDeck.isEmpty && _hubs.isEmpty && !_areHubsLoading)
                            SliverEmptyState(
                              message: t.discover.noContentAvailable,
                              subtitle: t.discover.addMediaToLibraries,
                              icon: Icons.movie,
                            ),

                          SliverToBoxAdapter(child: SizedBox(height: 24 + bottomPadding)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (_isLoading && !showsFeature) _buildWindowCenteredProgress(context),
              // Overlaid app bar — excluded from default focus traversal so that
              // initial/tab-switch focus lands on content (hero/hubs), not the toolbar.
              // The mobile profile button is reachable via explicit UP from the first row.
              Positioned(top: 0, left: 0, right: 0, child: ExcludeFocusTraversal(child: _buildOverlaidAppBar())),
            ],
          );
        },
      ),
    );
  }

  /// The first-load ring, centered in the window rather than in this tab's
  /// share of it, so it stays put when Home takes over from the startup screen.
  /// Navigation only takes room from the bottom or the leading side, so the
  /// tab's top trailing corner is the window's. Must be a [Stack] child.
  Widget _buildWindowCenteredProgress(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    return PositionedDirectional(
      top: 0,
      end: 0,
      width: window.width,
      height: window.height,
      child: const Center(child: CircularProgressIndicator()),
    );
  }

  /// Splits the desktop Home height between the feature hero and the rows so
  /// one whole row always fits: the hero gives up height first (its text
  /// scales down), then posters shrink.
  ({double heroHeight, double backdropHeight, double maxPosterHeight}) _desktopHomeLayout(
    BuildContext context,
    BoxConstraints constraints, {
    required double leadingInset,
    required bool hasFeature,
    required double toolbarSpace,
  }) {
    final viewportHeight = constraints.maxHeight;
    final rowChrome = HubSection.desktopRowChromeHeight(context);
    // Room left under the first row, so it never sits flush on the window edge.
    const bottomGap = 16.0;
    if (!hasFeature) {
      return (
        heroHeight: toolbarSpace,
        backdropHeight: toolbarSpace,
        maxPosterHeight: math.max(80.0, viewportHeight - toolbarSpace - rowChrome - bottomGap),
      );
    }
    final safeTop = MediaQuery.paddingOf(context).top;
    final heroMax = (viewportHeight * 0.54).clamp(250.0, 670.0) + safeTop;
    // Toolbar clearance plus enough for the scaled-down title and details.
    final heroMin = math.min(heroMax, (viewportHeight * 0.15).clamp(68.0, 156.0) + safeTop + 180);
    final density = SettingsService.instance.read(SettingsService.libraryDensity);
    final cellWidth = MediaGridDelegate.cellWidth(
      context: context,
      availableWidth: math.max(0.0, constraints.maxWidth - leadingInset),
      density: density,
    );
    final naturalRowHeight = (cellWidth - 6) * 1.5 + rowChrome;
    final heroHeight = (viewportHeight - naturalRowHeight - bottomGap).clamp(heroMin, heroMax).toDouble();
    return (
      heroHeight: heroHeight,
      backdropHeight: heroHeight + (viewportHeight - heroHeight) * 0.7,
      maxPosterHeight: math.max(80.0, viewportHeight - heroHeight - rowChrome - bottomGap),
    );
  }

  // Cached so unrelated _buildTvContent rebuilds (loading flags, spotlight
  // geometry) hand Element.updateChild the identical widget instance and the
  // whole rail subtree is skipped. Rebuilt only when its actual inputs change.
  TvBrowseRail? _tvBrowseRailWidget;
  (List<MediaHub>, bool, bool)? _tvBrowseRailWidgetKey;

  Widget _cachedTvBrowseRail(List<MediaHub> browseHubs, {required bool showServerName, required bool showHero}) {
    final key = (browseHubs, showServerName, showHero);
    if (_tvBrowseRailWidget != null && key == _tvBrowseRailWidgetKey) return _tvBrowseRailWidget!;
    _tvBrowseRailWidgetKey = key;
    return _tvBrowseRailWidget = TvBrowseRail(
      key: _tvBrowseRailKey,
      hubs: browseHubs,
      initialHubId: 'continue_watching',
      // Under the hero the rail shows one row at a time.
      fillAvailableHeight: !showHero,
      onFocusedItemChanged: _spotlight.select,
      focusMemory: _hubFocusMemory,
      showServerName: showServerName,
      onRefresh: _discover.updateItem,
      onRemoveFromContinueWatching: _discover.refreshContinueWatching,
      isContinueWatchingHub: (hub) => hub.isContinueWatchingHub,
      usesContinueWatchingAction: (hub) => hub.usesContinueWatchingAction,
      // Every other hub pages from its server in View All, as on phones; handing
      // it the preview items only showed that preview again.
      loadMoreItems: (hub) => hub.id == 'continue_watching' ? _discover.loadAllContinueWatching : null,
      onNavigateToSidebar: _navigateToSidebar,
      tallPosterScale: TvBrowseRailLayout.compactTallPosterScale,
      widePosterScale: TvBrowseRailLayout.compactEpisodeThumbnailScale,
    );
  }

  // Cached for the same reason: every provider notification (Continue
  // Watching refreshes on return from Detail or the player) rebuilds this
  // screen, and the toolbar was most of that rebuild. Its own content reads
  // only the theme and translations; the providers and clock inside it
  // rebuild themselves.
  Widget? _tvToolbarOverlayWidget;
  (ThemeData, Translations)? _tvToolbarOverlayWidgetKey;

  Widget _cachedTvToolbarOverlay() {
    final key = (Theme.of(context), t);
    if (_tvToolbarOverlayWidget != null && key == _tvToolbarOverlayWidgetKey) return _tvToolbarOverlayWidget!;
    _tvToolbarOverlayWidgetKey = key;
    return _tvToolbarOverlayWidget = TvToolbarOverlay(child: _buildOverlaidAppBar());
  }

  /// The TV hero: the desktop banner for the card the rail has selected, in
  /// the space above the rail. Its artwork runs under the sidebar, pinned to
  /// the screen while the content slides. Must be a [Stack] child.
  Widget _buildTvHero(BuildContext context, List<MediaHub> browseHubs) {
    final svc = SettingsService.instance;
    final size = MediaQuery.sizeOf(context);
    final railHeight = TvBrowseRailLayout.estimateHeight(
      size: MainScreenFocusScope.foregroundSizeOf(context),
      hubs: browseHubs,
      density: svc.read(SettingsService.libraryDensity),
      episodePosterMode: svc.read(SettingsService.episodePosterMode),
      movieThumbnails: svc.read(SettingsService.movieThumbnails),
      fullCardLayout: svc.read(SettingsService.tvFullCardLayout),
      gridSpacing: svc.read(SettingsService.gridSpacing),
      tallPosterScale: TvBrowseRailLayout.compactTallPosterScale,
      widePosterScale: TvBrowseRailLayout.compactEpisodeThumbnailScale,
    );
    final heroHeight = math.max(0.0, size.height - railHeight);
    final railInset = TvBrowseRailLayout.horizontalInsetForScale(TvLayoutConstants.scaleForSize(size));
    return Builder(
      builder: (context) {
        final foregroundLeft = MainScreenFocusScope.foregroundLeftOf(context);
        return SideNavigationBleedBuilder(
          targetBleed: foregroundLeft,
          builder: (context, bleed, child) => Positioned(
            top: 0,
            left: -bleed,
            width: MainScreenFocusScope.fullBleedWidthOf(context),
            height: heroHeight,
            child: child!,
          ),
          child: ValueListenableBuilder<MediaItem?>(
            valueListenable: _spotlight,
            builder: (context, _, _) {
              final item = _spotlight.resolve(browseHubs);
              return HomeFeature(
                item: item,
                client: context.tryGetMediaClientForServer(serverIdOrNull(item?.serverId)),
                hideSpoilers: svc.read(SettingsService.hideSpoilers),
                height: heroHeight,
                backdropHeight: heroHeight + railHeight * 0.7,
                leadingInset: foregroundLeft + railInset - HomeFeature.horizontalPadding,
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildTvContent(BuildContext context) {
    final svc = SettingsService.instance;
    final showHero = svc.read(SettingsService.showHeroSection);
    final showServerNameOnHubs = svc.read(SettingsService.showServerNameOnHubs);
    final hubsSpanMultipleServers = _hubsSpanMultipleServers();
    final browseHubs = _tvBrowseHubs;

    final scale = TvLayoutConstants.scaleForSize(MediaQuery.sizeOf(context));
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          if (showHero && browseHubs.isNotEmpty) _buildTvHero(context, browseHubs),
          if (_isLoading || (_areHubsLoading && browseHubs.isEmpty)) _buildWindowCenteredProgress(context),
          if (_errorMessage != null)
            ErrorStateWidget(
              message: _errorMessage!,
              icon: Icons.error_outline,
              onRetry: _retryTvLoad,
              actionFocusNode: _tvRetryFocusNode,
              onActionNavigateUp: () {},
              onActionNavigateLeft: _navigateToSidebar,
              actionUseBackgroundFocus: true,
            ),
          if (!_isLoading && _errorMessage == null && browseHubs.isEmpty && !_areHubsLoading)
            Focus(
              focusNode: _tvEmptyFocusNode,
              skipTraversal: true,
              onKeyEvent: (_, event) {
                if (event.logicalKey.isLeftKey && event.isActionable) _navigateToSidebar();
                return event.logicalKey.isDpadDirection ? KeyEventResult.handled : KeyEventResult.ignored;
              },
              child: EmptyStateWidget(
                message: t.discover.noContentAvailable,
                subtitle: t.discover.addMediaToLibraries,
                icon: Icons.movie,
              ),
            ),
          if (browseHubs.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              top: showHero ? null : kToolbarHeight + 16 * scale,
              bottom: 0,
              child: _cachedTvBrowseRail(
                browseHubs,
                showServerName: showServerNameOnHubs || hubsSpanMultipleServers,
                showHero: showHero,
              ),
            ),
          _cachedTvToolbarOverlay(),
        ],
      ),
    );
  }
}
