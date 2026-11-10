import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../services/auth_controller.dart';
import '../../services/submission_controller.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/authenticated_image.dart';
import '../chat/conversations_screen.dart';
import '../profile/profile_screen.dart';
import '../review/history_screen.dart';
import '../review/request_detail_screen.dart';
import '../review/request_review_screen.dart';
import 'dashboard_page.dart';

/// Signed-in shell: owns the drawer, the current tab and the shared app bar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;

  static const List<String> _titles = <String>[
    'AgriSense',
    'My submissions',
    'Conversations',
    'My profile',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A new account starts from a clean slate: no previous user's data or photos.
      AuthenticatedImage.clearCache();
      context.read<SubmissionController>()
        ..clear()
        ..load();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Diagnoses and agronomist reviews happen on the server while the app is away.
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<SubmissionController>().load();
    }
  }

  void _select(int index) {
    if (index == _index) return;
    setState(() => _index = index);
  }

  Future<void> _openNewRequest() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RequestReviewScreen()),
    );
    if (mounted) context.read<SubmissionController>().load();
  }

  void _openRequest(int id) {
    setState(() => _index = 1);
    // Give the history tab a frame, then open the detail page.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RequestDetailScreen(submissionId: id),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            if (_index == 0) ...<Widget>[
              const Icon(Icons.eco_rounded, color: AppColors.primary, size: 24),
              const SizedBox(width: 8),
            ],
            Text(_titles[_index]),
          ],
        ),
        actions: <Widget>[
          if (_index == 0)
            IconButton(
              tooltip: 'Check a crop',
              onPressed: _openNewRequest,
              icon: const Icon(Icons.add_a_photo_outlined),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => context.read<AuthController>().logout(),
            icon: const Icon(Icons.logout_rounded, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
      drawer: AppDrawer(
        currentIndex: _index,
        onSelect: _select,
        onNewRequest: _openNewRequest,
      ),
      body: IndexedStack(
        index: _index,
        children: <Widget>[
          DashboardPage(
            onNewRequest: _openNewRequest,
            onViewHistory: () => _select(1),
            onOpenRequest: _openRequest,
          ),
          const HistoryScreen(),
          const ConversationsScreen(),
          const ProfileScreen(),
        ],
      ),
    );
  }
}
