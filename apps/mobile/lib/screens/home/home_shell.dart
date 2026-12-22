import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/routes.dart';
import '../../l10n/app_localizations.dart';
import '../../services/api_client.dart';
import '../../services/notification_service.dart';
import '../../services/submission_controller.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/authenticated_image.dart';
import '../chat/conversations_screen.dart';
import '../profile/profile_screen.dart';
import '../review/history_screen.dart';
import '../review/request_detail_screen.dart';
import 'dashboard_page.dart';

/// The signed-in shell: a drawer, a bottom navigation bar, and one nested
/// navigator per tab.
///
/// Opening a case from a tab stays inside that tab (with the bottom bar still
/// visible), and each tab keeps its own back stack. Full-screen pages (new
/// request, chat, settings) go on the root navigator.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static const int dashboardTab = 0;
  static const int historyTab = 1;
  static const int chatsTab = 2;
  static const int profileTab = 3;

  static HomeShellState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<HomeShellState>();

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final List<GlobalKey<NavigatorState>> _tabNavigators =
      List<GlobalKey<NavigatorState>>.generate(4, (_) => GlobalKey<NavigatorState>());
  final List<StreamSubscription<NotificationTarget>> _subscriptions =
      <StreamSubscription<NotificationTarget>>[];

  int _index = HomeShell.dashboardTab;

  int get currentTab => _index;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final NotificationService notifications = context.read<NotificationService>();
    _subscriptions
      ..add(notifications.taps.listen(_openTarget))
      ..add(notifications.updates.listen(_onPush));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A new account starts from a clean slate: no previous user's data or photos.
      AuthenticatedImage.clearCache();
      context.read<SubmissionController>()
        ..clear()
        ..load();
      // The app was opened by tapping a notification.
      final NotificationTarget? pending = notifications.takePending();
      if (pending != null) _openTarget(pending);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final StreamSubscription<NotificationTarget> subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Diagnoses and agronomist reviews happen on the server while the app is away.
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<SubmissionController>().load();
    }
  }

  void openDrawer() => _scaffoldKey.currentState?.openDrawer();

  /// Switches tab; choosing the current tab again returns to its first page.
  void selectTab(int index) {
    if (index == _index) {
      _tabNavigators[index].currentState?.popUntil((Route<dynamic> r) => r.isFirst);
      return;
    }
    setState(() => _index = index);
  }

  Future<void> openNewRequest() async {
    await AgriSenseApp.navigatorKey.currentState?.pushNamed(Routes.newRequest);
    if (mounted) context.read<SubmissionController>().load();
  }

  void openSettings() => AgriSenseApp.navigatorKey.currentState?.pushNamed(Routes.settings);

  void openChat(int submissionId) => AgriSenseApp.navigatorKey.currentState
      ?.pushNamed(Routes.chat, arguments: ChatArgs(submissionId));

  /// Opens the case or its conversation from a notification.
  void _openTarget(NotificationTarget target) {
    final NavigatorState? root = AgriSenseApp.navigatorKey.currentState;
    if (root == null) return;
    root.popUntil((Route<dynamic> r) => r.isFirst);
    if (target.opensChat) {
      openChat(target.submissionId);
    } else {
      root.pushNamed(Routes.requestDetail, arguments: RequestDetailArgs(target.submissionId));
    }
  }

  /// A push arrived while the app is open: refresh that case straight away.
  Future<void> _onPush(NotificationTarget target) async {
    try {
      await context.read<SubmissionController>().refresh(target.submissionId);
    } on ApiException {
      // The next pull-to-refresh or resume reloads it.
    }
  }

  Future<void> _handleBack() async {
    final NavigatorState? tab = _tabNavigators[_index].currentState;
    if (tab != null && tab.canPop()) {
      tab.pop();
    } else if (_index != HomeShell.dashboardTab) {
      setState(() => _index = HomeShell.dashboardTab);
    } else {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        key: _scaffoldKey,
        drawer: AppDrawer(
          currentIndex: _index,
          onSelect: selectTab,
          onNewRequest: openNewRequest,
          onSettings: openSettings,
        ),
        // Case photos fly between a card and its page inside one tab's navigator.
        // Pages on the root navigator (chat, settings…) must not collect them:
        // every tab stays alive, so the same case's photo exists in several
        // tabs at once and the root transition would fail on duplicate tags.
        // The tab navigators search for heroes below this point, so theirs still fly.
        body: HeroMode(
          enabled: false,
          child: IndexedStack(
            index: _index,
            children: <Widget>[
              _TabNavigator(
                navigatorKey: _tabNavigators[0],
                root: DashboardPage(
                  onNewRequest: openNewRequest,
                  onViewHistory: () => selectTab(HomeShell.historyTab),
                ),
              ),
              _TabNavigator(navigatorKey: _tabNavigators[1], root: const HistoryScreen()),
              _TabNavigator(navigatorKey: _tabNavigators[2], root: const ConversationsScreen()),
              _TabNavigator(navigatorKey: _tabNavigators[3], root: const ProfileScreen()),
            ],
          ),
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _index,
          onTap: selectTab,
          items: <BottomNavigationBarItem>[
            BottomNavigationBarItem(
              icon: const Icon(Icons.dashboard_outlined),
              activeIcon: const Icon(Icons.dashboard_rounded),
              label: l.navDashboard,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.assignment_outlined),
              activeIcon: const Icon(Icons.assignment_rounded),
              label: l.navHistory,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              activeIcon: const Icon(Icons.chat_bubble_rounded),
              label: l.navChats,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.person_outline_rounded),
              activeIcon: const Icon(Icons.person_rounded),
              label: l.navProfile,
            ),
          ],
        ),
      ),
    );
  }
}

/// A tab's own navigator: its first page, then cases opened from it.
class _TabNavigator extends StatefulWidget {
  const _TabNavigator({required this.navigatorKey, required this.root});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget root;

  @override
  State<_TabNavigator> createState() => _TabNavigatorState();
}

class _TabNavigatorState extends State<_TabNavigator> {
  // Nested navigators need their own controller for Hero animations.
  final HeroController _heroController = MaterialApp.createMaterialHeroController();

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: widget.navigatorKey,
      observers: <NavigatorObserver>[_heroController],
      onGenerateRoute: (RouteSettings settings) {
        final Object? args = settings.arguments;
        if (settings.name == Routes.requestDetail && args is RequestDetailArgs) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => RequestDetailScreen(submissionId: args.submissionId, isNew: args.isNew),
          );
        }
        return MaterialPageRoute<void>(settings: settings, builder: (_) => widget.root);
      },
    );
  }
}
