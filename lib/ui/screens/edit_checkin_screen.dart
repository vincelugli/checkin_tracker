import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/models/week_date_utils.dart';
import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/ui/widgets/adaptive_primitives.dart';
import 'package:material_ui/material_ui.dart';

class EditCheckInScreen extends StatefulWidget {
  const EditCheckInScreen({
    super.key,
    required this.controller,
    required this.initialWeekIso,
    required this.onSaved,
  });

  final CheckInController controller;
  final String initialWeekIso;
  final ValueChanged<String> onSaved;

  @override
  State<EditCheckInScreen> createState() => _EditCheckInScreenState();
}

class _EditCheckInScreenState extends State<EditCheckInScreen> {
  late String _weekIso;
  late PartnerRole _activePartner;

  late final TextEditingController _gratitudeAController;
  late final TextEditingController _focusAController;
  late final TextEditingController _gratitudeBController;
  late final TextEditingController _focusBController;
  late final TextEditingController _newTaskController;
  late final TextEditingController _newFunController;

  late RatedCommitment _baseFocusA;
  late RatedCommitment _baseFocusB;
  late List<RatedCommitment> _tasksA;
  late List<RatedCommitment> _tasksB;
  late List<FunItem> _funItems;

  bool _dirtyA = false;
  bool _dirtyB = false;
  bool _dirtyFun = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _activePartner = widget.controller.profile.currentRole;
    _gratitudeAController = TextEditingController();
    _focusAController = TextEditingController();
    _gratitudeBController = TextEditingController();
    _focusBController = TextEditingController();
    _newTaskController = TextEditingController();
    _newFunController = TextEditingController();
    _loadWeekDraft(widget.initialWeekIso);
  }

  @override
  void didUpdateWidget(covariant EditCheckInScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialWeekIso != widget.initialWeekIso &&
        widget.initialWeekIso != _weekIso) {
      _loadWeekDraft(widget.initialWeekIso);
    }
  }

  void _loadWeekDraft(String weekIso) {
    final normalized = WeekDateUtils.normalizeIsoMonday(weekIso);
    final existing = widget.controller.checkInFor(normalized);
    _weekIso = normalized;
    _gratitudeAController.text = existing.partnerA.gratitude;
    _focusAController.text = existing.partnerA.focus.title;
    _baseFocusA = existing.partnerA.focus;
    _tasksA = List<RatedCommitment>.of(existing.partnerA.tasks);

    _gratitudeBController.text = existing.partnerB.gratitude;
    _focusBController.text = existing.partnerB.focus.title;
    _baseFocusB = existing.partnerB.focus;
    _tasksB = List<RatedCommitment>.of(existing.partnerB.tasks);

    _funItems = List<FunItem>.of(existing.funItems);
    _dirtyA = false;
    _dirtyB = false;
    _dirtyFun = false;
    _newTaskController.clear();
    _newFunController.clear();
  }

  @override
  void dispose() {
    _gratitudeAController.dispose();
    _focusAController.dispose();
    _gratitudeBController.dispose();
    _focusBController.dispose();
    _newTaskController.dispose();
    _newFunController.dispose();
    super.dispose();
  }

  List<RatedCommitment> get _activeTasks =>
      _activePartner == PartnerRole.partnerA ? _tasksA : _tasksB;

  void _markActivePartnerDirty() {
    if (_activePartner == PartnerRole.partnerA) {
      _dirtyA = true;
    } else {
      _dirtyB = true;
    }
  }

  void _addTask() {
    final text = _newTaskController.text.trim();
    if (text.isEmpty) {
      return;
    }
    setState(() {
      _markActivePartnerDirty();
      _activeTasks.add(widget.controller.createCommitment(text));
      _newTaskController.clear();
    });
  }

  void _removeTaskAt(int index) {
    setState(() {
      _markActivePartnerDirty();
      _activeTasks.removeAt(index);
    });
  }

  void _addFunItem() {
    final text = _newFunController.text.trim();
    if (text.isEmpty) {
      return;
    }
    setState(() {
      _dirtyFun = true;
      _funItems.add(widget.controller.createFunItem(text));
      _newFunController.clear();
    });
  }

  void _removeFunAt(int index) {
    setState(() {
      _dirtyFun = true;
      _funItems.removeAt(index);
    });
  }

  Future<void> _saveCheckIn() async {
    if (_isSaving) {
      return;
    }
    if (_newTaskController.text.trim().isNotEmpty) {
      _addTask();
    }
    if (_newFunController.text.trim().isNotEmpty) {
      _addFunItem();
    }

    final draftA = PartnerCheckIn(
      gratitude: _gratitudeAController.text.trim(),
      focus: _baseFocusA.withTitle(_focusAController.text),
      tasks: _tasksA,
    );
    final draftB = PartnerCheckIn(
      gratitude: _gratitudeBController.text.trim(),
      focus: _baseFocusB.withTitle(_focusBController.text),
      tasks: _tasksB,
    );

    setState(() {
      _isSaving = true;
    });
    try {
      await widget.controller.saveCheckInSlices(
        weekStartIso: _weekIso,
        partnerA: _dirtyA ? draftA : null,
        partnerB: _dirtyB ? draftB : null,
        funItems: _dirtyFun ? _funItems : null,
      );
      if (!mounted) {
        return;
      }
      widget.onSaved(_weekIso);
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.controller.profile;
    final activeName = profile.nameFor(_activePartner);
    final recipientName = profile.partnerNameFor(_activePartner);
    final gratitudeController = _activePartner == PartnerRole.partnerA
        ? _gratitudeAController
        : _gratitudeBController;
    final focusController = _activePartner == PartnerRole.partnerA
        ? _focusAController
        : _focusBController;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        AdaptiveCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Previous week',
                onPressed: () => setState(() {
                  _loadWeekDraft(WeekDateUtils.shiftWeeks(_weekIso, -1));
                }),
                icon: const Icon(Icons.chevron_left),
              ),
              Column(
                children: [
                  Text(
                    WeekDateUtils.formatWeekRange(_weekIso),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _weekIso == widget.controller.currentWeekIso
                        ? 'Current Week'
                        : 'Week of $_weekIso',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              IconButton(
                tooltip: 'Next week',
                onPressed: () => setState(() {
                  _loadWeekDraft(WeekDateUtils.shiftWeeks(_weekIso, 1));
                }),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdaptiveSegmentedPicker<PartnerRole>(
          value: _activePartner,
          labels: {
            PartnerRole.partnerA: "${profile.partnerAName}'s Items",
            PartnerRole.partnerB: "${profile.partnerBName}'s Items",
          },
          onChanged: (role) => setState(() {
            _activePartner = role;
          }),
        ),
        const SizedBox(height: 14),
        AdaptiveCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '1. Gratitude Towards $recipientName',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              AdaptiveTextInput(
                controller: gratitudeController,
                placeholder:
                    'What did you appreciate about $recipientName this week?',
                maxLines: 2,
                onChanged: (_) => _markActivePartnerDirty(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdaptiveCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '2. $activeName’s Weekly Focus (Non-Task)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              AdaptiveTextInput(
                controller: focusController,
                placeholder:
                    'Mindset or intention (e.g., Unplug after 7:30 PM)',
                onChanged: (_) => _markActivePartnerDirty(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdaptiveCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '3. $activeName’s Tasks This Week',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _activeTasks.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '• ${_activeTasks[i].title}',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      AdaptiveSecondaryButton(
                        label: 'Remove',
                        onPressed: () => _removeTaskAt(i),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: AdaptiveTextInput(
                      controller: _newTaskController,
                      placeholder: 'Add a task commitment...',
                      onSubmitted: (_) => _addTask(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AdaptiveSecondaryButton(
                    label: 'Add Task',
                    onPressed: _addTask,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdaptiveCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '4. Something Fun Together (Shared)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _funItems.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '• ${_funItems[i].title}',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      AdaptiveSecondaryButton(
                        label: 'Remove',
                        onPressed: () => _removeFunAt(i),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: AdaptiveTextInput(
                      controller: _newFunController,
                      placeholder: 'Add something fun to do together...',
                      onSubmitted: (_) => _addFunItem(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AdaptiveSecondaryButton(
                    label: 'Add Fun',
                    onPressed: _addFunItem,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdaptivePrimaryButton(
          label: _isSaving
              ? 'Saving...'
              : 'Publish Week & Update Home Widgets',
          expand: true,
          onPressed: _isSaving ? null : _saveCheckIn,
        ),
      ],
    );
  }
}
