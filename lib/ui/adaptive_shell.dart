import 'dart:async';

import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/ui/screens/current_week_screen.dart';
import 'package:checkin_track/ui/screens/edit_checkin_screen.dart';
import 'package:checkin_track/ui/screens/history_screen.dart';
import 'package:checkin_track/ui/screens/pair_settings_sheet.dart';
import 'package:checkin_track/ui/screens/partner_checkin_screen.dart';
import 'package:checkin_track/ui/screens/rate_checkin_screen.dart';
import 'package:checkin_track/ui/widgets/adaptive_primitives.dart';
import 'package:cupertino_ui/cupertino_ui.dart' hide RefreshCallback;
import 'package:material_ui/material_ui.dart';

class AdaptiveShell extends StatefulWidget {
  const AdaptiveShell({super.key, required this.controller});

  final CheckInController controller;

  @override
  State<AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends State<AdaptiveShell>
    with WidgetsBindingObserver {
  int _tabIndex = 0;
  String? _editTargetWeekIso;
  String? _rateTargetWeekIso;

  static const int _currentTab = 0;
  static const int _partnerTab = 1;
  static const int _editTab = 2;
  static const int _rateTab = 3;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.controller.profile.isPairedRemotely) {
      unawaited(widget.controller.syncNow());
    }
  }

  void _selectBottomTab(int idx) {
    setState(() {
      if (idx == _editTab) {
        _editTargetWeekIso = null;
      } else if (idx == _rateTab) {
        _rateTargetWeekIso = null;
      }
      _tabIndex = idx;
    });
  }

  void _openEditForWeek(String weekIso) {
    setState(() {
      _editTargetWeekIso = weekIso;
      _tabIndex = _editTab;
    });
  }

  void _openRateForWeek(String weekIso) {
    setState(() {
      _rateTargetWeekIso = weekIso;
      _tabIndex = _rateTab;
    });
  }

  void _openPairSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PairSettingsSheet(controller: widget.controller),
    );
  }

  String _titleForTab(int index) {
    return switch (index) {
      _currentTab => 'Weekly Check-In',
      _partnerTab => "${widget.controller.otherPartnerName}'s Check-In",
      _editTab => 'New Check-In',
      _rateTab => 'Rate Check-In',
      _ => 'Check-In History',
    };
  }

  Widget _buildActiveScreen(BuildContext context) {
    final editWeek = _editTargetWeekIso ?? widget.controller.currentWeekIso;
    final rateWeek = _rateTargetWeekIso ?? widget.controller.defaultRateWeekIso;

    return switch (_tabIndex) {
      _currentTab => CurrentWeekScreen(
        controller: widget.controller,
        onNavigateToEdit: _openEditForWeek,
        onNavigateToRate: _openRateForWeek,
        onOpenPairSettings: () => _openPairSheet(context),
      ),
      _partnerTab => PartnerCheckInScreen(
        controller: widget.controller,
        onOpenPairSettings: () => _openPairSheet(context),
        onNavigateToEdit: _openEditForWeek,
      ),
      _editTab => EditCheckInScreen(
        controller: widget.controller,
        initialWeekIso: editWeek,
        onSaved: (savedWeek) => setState(() {
          _editTargetWeekIso = null;
          _rateTargetWeekIso = savedWeek;
          _tabIndex = _currentTab;
        }),
      ),
      _rateTab => RateCheckInScreen(
        controller: widget.controller,
        initialWeekIso: rateWeek,
        onEditWeek: _openEditForWeek,
      ),
      _ => HistoryScreen(
        controller: widget.controller,
        onRateWeek: _openRateForWeek,
        onEditWeek: _openEditForWeek,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final cupertino = isCupertinoPlatform(context);
        final profile = widget.controller.profile;
        final isPaired = profile.isPairedRemotely;
        final pairLabel = isPaired
            ? 'Synced • ${profile.currentOwnerName}'
            : profile.currentOwnerName;

        if (cupertino) {
          return Scaffold(
            appBar: CupertinoNavigationBar(
              leading: isPaired
                  ? CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: widget.controller.isSyncing
                          ? null
                          : () => widget.controller.syncNow(),
                      child: widget.controller.isSyncing
                          ? const CupertinoActivityIndicator(radius: 9)
                          : const Icon(CupertinoIcons.arrow_2_circlepath, size: 20),
                    )
                  : null,
              middle: Text(
                _titleForTab(_tabIndex),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () => _openPairSheet(context),
                child: Text(
                  pairLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            body: _buildActiveScreen(context),
            bottomNavigationBar: CupertinoTabBar(
              currentIndex: _tabIndex,
              onTap: _selectBottomTab,
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.square_grid_2x2),
                  label: 'Current',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.person_2),
                  label: 'Partner',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.add_circled),
                  label: 'New Week',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.slider_horizontal_3),
                  label: 'Rate',
                ),
                BottomNavigationBarItem(
                  icon: Icon(CupertinoIcons.clock),
                  label: 'History',
                ),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(_titleForTab(_tabIndex)),
            actions: [
              if (isPaired)
                IconButton(
                  tooltip: 'Sync now',
                  onPressed: widget.controller.isSyncing
                      ? null
                      : () => widget.controller.syncNow(),
                  icon: widget.controller.isSyncing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ActionChip(
                  avatar: const Icon(Icons.people_outline, size: 18),
                  label: Text(pairLabel),
                  onPressed: () => _openPairSheet(context),
                ),
              ),
            ],
          ),
          body: _buildActiveScreen(context),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: _selectBottomTab,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.widgets_outlined),
                selectedIcon: Icon(Icons.widgets),
                label: 'Current',
              ),
              NavigationDestination(
                icon: Icon(Icons.favorite_outline),
                selectedIcon: Icon(Icons.favorite),
                label: 'Partner',
              ),
              NavigationDestination(
                icon: Icon(Icons.edit_calendar_outlined),
                selectedIcon: Icon(Icons.edit_calendar),
                label: 'New Week',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune),
                label: 'Rate',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history),
                label: 'History',
              ),
            ],
          ),
        );
      },
    );
  }
}
