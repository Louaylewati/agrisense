import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../services/auth_controller.dart';
import '../../services/review_controller.dart';
import '../../widgets/app_drawer.dart';
import '../chat/chat_screen.dart';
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
  Timer? _syncTimer;

  static const List<String> _titles = <String>[
    'AgriSense',
    'Request history',
    'Expert chat',
    'My profile',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ReviewController reviews = context.read<ReviewController>();
      reviews.clear();
      reviews.load();
    });
    // Retry pending AI diagnoses while the app is open, so a submission made
    // offline is processed once the network returns.
    _syncTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!mounted) return;
      context.read<ReviewController>().syncPendingDiagnoses();
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<ReviewController>().syncPendingDiagnoses();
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
    if (mounted) context.read<ReviewController>().load();
  }

  void _openRequest(String id) {
    setState(() => _index = 1);
    // Give the history tab a frame, then open the detail page.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RequestDetailScreen(requestId: id),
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
              tooltip: 'New sickness review',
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
          const ChatScreen(),
          const ProfileScreen(),
        ],
      ),
    );
  }
}
