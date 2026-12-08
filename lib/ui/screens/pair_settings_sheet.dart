import 'package:checkin_track/models/checkin_models.dart';
import 'package:checkin_track/repositories/checkin_controller.dart';
import 'package:checkin_track/ui/widgets/adaptive_primitives.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class PairSettingsSheet extends StatefulWidget {
  const PairSettingsSheet({super.key, required this.controller});

  final CheckInController controller;

  @override
  State<PairSettingsSheet> createState() => _PairSettingsSheetState();
}

class _PairSettingsSheetState extends State<PairSettingsSheet> {
  late final TextEditingController _partnerAController;
  late final TextEditingController _partnerBController;
  late final TextEditingController _inviteCodeController;
  late PartnerRole _selectedRole;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    final profile = widget.controller.profile;
    _partnerAController = TextEditingController(text: profile.partnerAName)
      ..addListener(_handleNameInputChanged);
    _partnerBController = TextEditingController(text: profile.partnerBName)
      ..addListener(_handleNameInputChanged);
    _inviteCodeController = TextEditingController();
    _selectedRole = profile.currentRole;
  }

  void _handleNameInputChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _partnerAController
      ..removeListener(_handleNameInputChanged)
      ..dispose();
    _partnerBController
      ..removeListener(_handleNameInputChanged)
      ..dispose();
    _inviteCodeController.dispose();
    super.dispose();
  }

  Future<void> _saveLocalProfile() async {
    await widget.controller.updateProfile(
      partnerAName: _partnerAController.text,
      partnerBName: _partnerBController.text,
      currentRole: _selectedRole,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _statusMessage = 'Profile & Home Screen Widget owner updated.';
    });
  }

  Future<void> _createPairSpace() async {
    final myName = _selectedRole == PartnerRole.partnerA
        ? _partnerAController.text
        : _partnerBController.text;
    final partnerName = _selectedRole == PartnerRole.partnerA
        ? _partnerBController.text
        : _partnerAController.text;
    try {
      await widget.controller.createPairSpace(
        myName: myName,
        partnerName: partnerName,
      );
      if (!mounted) {
        return;
      }
      final updated = widget.controller.profile;
      _partnerAController.text = updated.partnerAName;
      _partnerBController.text = updated.partnerBName;
      setState(() {
        _selectedRole = updated.currentRole;
        _statusMessage =
            'Created pair space! Share code ${updated.inviteCode} with your partner.';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _statusMessage = 'Could not create space: $error';
      });
    }
  }

  Future<void> _joinPairSpace() async {
    final myName = _selectedRole == PartnerRole.partnerA
        ? _partnerAController.text
        : _partnerBController.text;
    try {
      await widget.controller.joinPairSpace(
        inviteCode: _inviteCodeController.text,
        myName: myName,
      );
      if (!mounted) {
        return;
      }
      final updated = widget.controller.profile;
      _partnerAController.text = updated.partnerAName;
      _partnerBController.text = updated.partnerBName;
      setState(() {
        _selectedRole = updated.currentRole;
        _statusMessage = 'Joined shared space ${updated.inviteCode}!';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _statusMessage = 'Could not join space: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final profile = widget.controller.profile;

        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Profiles & Pair Sync',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AdaptiveCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Partner Names',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      AdaptiveTextInput(
                        controller: _partnerAController,
                        placeholder: 'Partner A name',
                      ),
                      const SizedBox(height: 10),
                      AdaptiveTextInput(
                        controller: _partnerBController,
                        placeholder: 'Partner B name',
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Whose phone is this? (Controls Home Screen Widget)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      AdaptiveSegmentedPicker<PartnerRole>(
                        value: _selectedRole,
                        labels: {
                          PartnerRole.partnerA:
                              _partnerAController.text.trim().isEmpty
                              ? 'Partner A'
                              : _partnerAController.text.trim(),
                          PartnerRole.partnerB:
                              _partnerBController.text.trim().isEmpty
                              ? 'Partner B'
                              : _partnerBController.text.trim(),
                        },
                        onChanged: (role) => setState(() {
                          _selectedRole = role;
                        }),
                      ),
                      const SizedBox(height: 14),
                      AdaptivePrimaryButton(
                        label: 'Save Profile & Update Widget',
                        expand: true,
                        onPressed: _saveLocalProfile,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                AdaptiveCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Two-Device Cloud Sync (Supabase)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (!widget.controller.isRemoteConfigured)
                        Text(
                          'Running in offline-first local mode. Pass --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_PUBLISHABLE_KEY=... to enable live two-phone sync.',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        )
                      else if (profile.isPairedRemotely) ...[
                        Text(
                          'Paired! Invite Code: ${profile.inviteCode ?? "—"}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Live subscription: ${widget.controller.realtimeStatus.name}',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            AdaptiveSecondaryButton(
                              label: widget.controller.isSyncing
                                  ? 'Syncing...'
                                  : 'Sync Now',
                              onPressed: widget.controller.isSyncing
                                  ? null
                                  : () async {
                                      await widget.controller.syncNow(
                                        forceReconnect: true,
                                      );
                                      if (mounted) {
                                        setState(() {
                                          _statusMessage =
                                              'Synced with linked database.';
                                        });
                                      }
                                    },
                            ),
                            if (profile.inviteCode != null)
                              AdaptiveSecondaryButton(
                                label: 'Copy Code',
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: profile.inviteCode!),
                                  );
                                  if (mounted) {
                                    setState(() {
                                      _statusMessage = 'Invite code copied.';
                                    });
                                  }
                                },
                              ),
                            AdaptiveSecondaryButton(
                              label: 'Unlink Device',
                              onPressed: () async {
                                await widget.controller.unlinkRemoteSpace();
                                if (mounted) {
                                  setState(() {
                                    _statusMessage =
                                        'Unlinked from cloud space.';
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                      ] else ...[
                        AdaptivePrimaryButton(
                          label: widget.controller.isSyncing
                              ? 'Connecting...'
                              : 'Create Shared Space & Invite Code',
                          expand: true,
                          onPressed: widget.controller.isSyncing
                              ? null
                              : _createPairSpace,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: AdaptiveTextInput(
                                controller: _inviteCodeController,
                                placeholder: 'Enter 10-char partner code',
                              ),
                            ),
                            const SizedBox(width: 8),
                            AdaptiveSecondaryButton(
                              label: 'Join',
                              onPressed: widget.controller.isSyncing
                                  ? null
                                  : _joinPairSpace,
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _statusMessage!,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
