import 'package:flutter/material.dart';

import '../../../data/services/jose_assistant_controller.dart';
import '../../../domain/models/jose_models.dart';
import '../../../l10n/app_localizations.dart';
import '../../core/wecare_theme.dart';

/// Full-page Jose AI Companion screen featuring the animated voice orb,
/// live transcripts, conversation/chat history, quick action chips, and text input,
/// styled in WeCare's Calm Craft light high-contrast theme.
class JoseAssistantScreen extends StatefulWidget {
  const JoseAssistantScreen({
    super.key,
    required this.controller,
    required this.onBackHome,
  });

  final JoseAssistantController controller;
  final VoidCallback onBackHome;

  @override
  State<JoseAssistantScreen> createState() => _JoseAssistantScreenState();
}

class _JoseAssistantScreenState extends State<JoseAssistantScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  int _lastMsgCount = 0;
  int _lastDraftLen = 0;

  @override
  void initState() {
    super.initState();
    _syncScrollState();
    widget.controller.addListener(_onControllerUpdated);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _scrollToBottom(jump: true));
  }

  @override
  void didUpdateWidget(covariant JoseAssistantScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerUpdated);
      widget.controller.addListener(_onControllerUpdated);
    }
  }

  void _syncScrollState() {
    _lastMsgCount = widget.controller.messages.length;
    _lastDraftLen = widget.controller.liveInputCaption.length +
        widget.controller.liveOutputCaption.length;
  }

  void _onControllerUpdated() {
    final c = widget.controller;
    final nextCount = c.messages.length;
    final nextDraftLen =
        c.liveInputCaption.length + c.liveOutputCaption.length;

    if (nextCount != _lastMsgCount || nextDraftLen != _lastDraftLen) {
      _lastMsgCount = nextCount;
      _lastDraftLen = nextDraftLen;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
  }

  void _scrollToBottom({bool jump = false}) {
    if (!mounted || !_scrollController.hasClients) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (jump) {
      _scrollController.jumpTo(maxExtent);
    } else {
      _scrollController.animateTo(
        maxExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdated);
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _phaseLabel(JoseStrings strings, JoseAssistantPhase phase) {
    return switch (phase) {
      JoseAssistantPhase.standby => strings.t('standby_hint'),
      JoseAssistantPhase.connecting => strings.t('connecting'),
      JoseAssistantPhase.listeningContinuous => strings.t('live_continuous'),
      JoseAssistantPhase.joseSpeaking => strings.t('jose_speaking'),
    };
  }

  void _handleOrbTap() {
    final c = widget.controller;
    if (c.phase == JoseAssistantPhase.joseSpeaking) {
      c.interruptJose();
    } else if (c.isLiveActive) {
      c.stopLiveSession();
    } else {
      c.startLiveSession();
    }
  }

  void _sendTyped() {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    _textController.clear();
    widget.controller.sendTextMessage(text);
  }

  void _showRatingSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: WeCareColors.warmIvory,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'How helpful was Tom today?',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: WeCareColors.charcoalInk,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your feedback helps tune Tom\'s warmth and pacing.',
                  style: TextStyle(
                    fontSize: 16,
                    color: WeCareColors.inkMuted,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (index) {
                    final stars = index + 1;
                    return IconButton(
                      iconSize: 38,
                      tooltip: 'Rate $stars stars',
                      icon: const Icon(
                        Icons.star_rounded,
                        color: WeCareColors.amberBorder,
                      ),
                      onPressed: () {
                        widget.controller.recordSatisfactionRating(stars);
                        Navigator.of(ctx).pop();
                      },
                    );
                  }),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSettingsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: WeCareColors.warmIvory,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _JoseSettingsSheet(controller: widget.controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final strings = JoseStrings(c.settings.language);
        final hasKey = c.effectiveApiKey.isNotEmpty;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxHeight < 480;
            final banners = <Widget>[
              if (!hasKey)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: WeCareColors.amberSoftBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: WeCareColors.amberBorder,
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.key_rounded,
                        color: WeCareColors.charcoalInk,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          strings.t('api_key_missing'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: WeCareColors.charcoalInk,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _showSettingsSheet(context),
                        child: const Text('Setup'),
                      ),
                    ],
                  ),
                ),
              if (c.statusBanner != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: WeCareColors.terracottaSoftBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: WeCareColors.terracottaDark,
                      width: 1.25,
                    ),
                  ),
                  child: Text(
                    c.statusBanner!,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: WeCareColors.charcoalInk,
                    ),
                  ),
                ),
            ];

            final orbSection = Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                isCompact ? 6 : 10,
                16,
                isCompact ? 4 : 6,
              ),
              child: isCompact
                  ? Row(
                      children: [
                        _CalmJoseOrb(
                          phase: c.phase,
                          onTap: _handleOrbTap,
                          size: 62,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _phaseLabel(strings, c.phase),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: c.isLiveActive
                                    ? WeCareColors.deepSageAccessible
                                    : WeCareColors.inkMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        _CalmJoseOrb(
                          phase: c.phase,
                          onTap: _handleOrbTap,
                          size: 112,
                        ),
                        const SizedBox(height: 6),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _phaseLabel(strings, c.phase),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: c.isLiveActive
                                  ? WeCareColors.deepSageAccessible
                                  : WeCareColors.inkMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
            );

            final chipsRow = SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _JoseQuickChip(
                    label: strings.t('quick_meds'),
                    icon: Icons.medication_outlined,
                    iconColor: WeCareColors.deepSageAccessible,
                    onTap: () => c.sendTextMessage(strings.t('quick_meds')),
                  ),
                  _JoseQuickChip(
                    label: strings.t('quick_call'),
                    icon: Icons.call_outlined,
                    iconColor: WeCareColors.calmIndigo,
                    onTap: () => c.sendTextMessage(strings.t('quick_call')),
                  ),
                  _JoseQuickChip(
                    label: strings.t('quick_plumber'),
                    icon: Icons.handyman_outlined,
                    iconColor: WeCareColors.terracottaDark,
                    onTap: () => c.sendTextMessage(strings.t('quick_plumber')),
                  ),
                  _JoseQuickChip(
                    label: strings.t('quick_brief'),
                    icon: Icons.today_outlined,
                    iconColor: WeCareColors.amberBorder,
                    onTap: () => c.sendTextMessage(strings.t('quick_brief')),
                  ),
                  _JoseQuickChip(
                    label: 'Check Weather',
                    icon: Icons.wb_sunny_outlined,
                    iconColor: WeCareColors.amberBorder,
                    onTap: () => c.sendTextMessage(
                      'How is the weather right now? Should I take any precautions?',
                    ),
                  ),
                  _JoseQuickChip(
                    label: strings.t('quick_chat'),
                    icon: Icons.forum_outlined,
                    iconColor: WeCareColors.deepSageAccessible,
                    onTap: () => c.sendTextMessage(strings.t('quick_chat')),
                  ),
                ],
              ),
            );

            final listOrEmpty = c.messages.isEmpty &&
                    c.liveInputCaption.isEmpty &&
                    c.liveOutputCaption.isEmpty
                ? _EmptyChatPrompt(
                    seniorName: c.repository.medicalCard.seniorName,
                  )
                : ListView(
                    controller: _scrollController,
                    shrinkWrap: isCompact,
                    physics: isCompact
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    children: [
                      for (final msg in c.messages)
                        _CalmTranscriptBubble(message: msg),
                      if (c.liveInputCaption.isNotEmpty)
                        _CalmTranscriptBubble(
                          message: JoseConversationMessage(
                            id: 'draft_in',
                            sender: JoseMessageSender.user,
                            text: '${c.liveInputCaption} ...',
                            timestamp: DateTime.now(),
                            isPartial: true,
                          ),
                        ),
                      if (c.liveOutputCaption.isNotEmpty)
                        _CalmTranscriptBubble(
                          message: JoseConversationMessage(
                            id: 'draft_out',
                            sender: JoseMessageSender.jose,
                            text: '${c.liveOutputCaption} ...',
                            timestamp: DateTime.now(),
                            isPartial: true,
                          ),
                        ),
                    ],
                  );

            final chatHistoryBox = Container(
              margin: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: WeCareColors.cardWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: WeCareColors.warmBorder,
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 8, 12, 2),
                    child: Text(
                      'Chat history auto-deletes after 24 hours',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: WeCareColors.inkMuted,
                      ),
                    ),
                  ),
                  if (c.handsFreeWakeEnabled)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(12, 0, 12, 2),
                      child: Text(
                        'Hands-free: Say "Hey Tom" anytime • Say "Goodbye" for standby',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: WeCareColors.deepSageAccessible,
                        ),
                      ),
                    ),
                  if (isCompact)
                    listOrEmpty
                  else
                    Expanded(child: listOrEmpty),
                ],
              ),
            );

            return Column(
              children: [
                // Pinned Compact Header with Back to Home, Jose Title, & Settings
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                  decoration: const BoxDecoration(
                    color: WeCareColors.cardWhite,
                    border: Border(
                      bottom: BorderSide(
                        color: WeCareColors.warmBorder,
                        width: 1.5,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      ElevatedButton.icon(
                        onPressed: () async {
                          if (c.isLiveActive) {
                            await c.stopLiveSession();
                          }
                          widget.onBackHome();
                        },
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(96, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          backgroundColor: WeCareColors.surfaceSubtle,
                          foregroundColor: WeCareColors.charcoalInk,
                          elevation: 0,
                          side: const BorderSide(
                            color: WeCareColors.strongBorder,
                            width: 1.5,
                          ),
                        ),
                        icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        label: Text(l10n.backToHome),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  strings.t('title'),
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: WeCareColors.sageFixedMint,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  c.settings.language == JoseLanguage.auto
                                      ? 'Auto'
                                      : c.settings.language.code.toUpperCase(),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF002117),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (c.isLiveActive)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: IconButton(
                            onPressed: () async {
                              await c.stopLiveSession();
                              if (context.mounted) {
                                _showRatingSheet(context);
                              }
                            },
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            tooltip: strings.t('end_session'),
                            icon: const Icon(
                              Icons.stop_circle_outlined,
                              color: WeCareColors.sosCrimsonDark,
                              size: 26,
                            ),
                          ),
                        ),
                      IconButton(
                        onPressed: () => _showSettingsSheet(context),
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        tooltip: 'Tom Settings & Notes',
                        icon: const Icon(
                          Icons.tune_rounded,
                          color: WeCareColors.charcoalInk,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                ),

                if (isCompact)
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...banners,
                          orbSection,
                          chipsRow,
                          const SizedBox(height: 6),
                          chatHistoryBox,
                        ],
                      ),
                    ),
                  )
                else ...[
                  ...banners,
                  orbSection,
                  chipsRow,
                  const SizedBox(height: 6),
                  Expanded(child: chatHistoryBox),
                ],

                // Bottom Text Composer
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _textController,
                          style: const TextStyle(
                            fontSize: 16,
                            color: WeCareColors.charcoalInk,
                          ),
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendTyped(),
                          decoration: InputDecoration(
                            hintText: strings.t('type_message_hint'),
                            filled: true,
                            fillColor: WeCareColors.cardWhite,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: const BorderSide(
                                color: WeCareColors.strongBorder,
                                width: 1.5,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: const BorderSide(
                                color: WeCareColors.strongBorder,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Semantics(
                        button: true,
                        excludeSemantics: true,
                        label: 'Send message to Tom',
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _sendTyped,
                            style: ElevatedButton.styleFrom(
                              padding: EdgeInsets.zero,
                              backgroundColor: WeCareColors.deepSageAccessible,
                              foregroundColor: Colors.white,
                              shape: const CircleBorder(),
                            ),
                            child: const Icon(Icons.send_rounded, size: 22),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _CalmJoseOrb extends StatefulWidget {
  const _CalmJoseOrb({
    required this.phase,
    required this.onTap,
    this.size = 126,
  });

  final JoseAssistantPhase phase;
  final VoidCallback onTap;
  final double size;

  @override
  State<_CalmJoseOrb> createState() => _CalmJoseOrbState();
}

class _CalmJoseOrbState extends State<_CalmJoseOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    if (widget.phase != JoseAssistantPhase.standby) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _CalmJoseOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shouldAnimate = widget.phase != JoseAssistantPhase.standby;
    if (shouldAnimate && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!shouldAnimate && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0;
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  List<Color> _orbGradientColors() {
    return switch (widget.phase) {
      JoseAssistantPhase.standby => const [
          WeCareColors.deepSage,
          WeCareColors.terracottaDark,
        ],
      JoseAssistantPhase.connecting => const [
          WeCareColors.warmTerracotta,
          WeCareColors.amberBorder,
        ],
      JoseAssistantPhase.listeningContinuous => const [
          WeCareColors.deepSage,
          WeCareColors.deepSageAccessible,
        ],
      JoseAssistantPhase.joseSpeaking => const [
          WeCareColors.calmIndigo,
          WeCareColors.deepSage,
        ],
    };
  }

  Color _primaryColor() {
    return switch (widget.phase) {
      JoseAssistantPhase.standby => WeCareColors.deepSage,
      JoseAssistantPhase.connecting => WeCareColors.warmTerracotta,
      JoseAssistantPhase.listeningContinuous => WeCareColors.deepSageAccessible,
      JoseAssistantPhase.joseSpeaking => WeCareColors.calmIndigo,
    };
  }

  IconData _centerIcon() {
    return switch (widget.phase) {
      JoseAssistantPhase.standby => Icons.mic_rounded,
      JoseAssistantPhase.connecting => Icons.sync_rounded,
      JoseAssistantPhase.listeningContinuous => Icons.graphic_eq_rounded,
      JoseAssistantPhase.joseSpeaking => Icons.record_voice_over_rounded,
    };
  }

  String _semanticLabel() {
    return switch (widget.phase) {
      JoseAssistantPhase.standby => 'Tap to start talking with Tom',
      JoseAssistantPhase.connecting => 'Connecting to Tom',
      JoseAssistantPhase.listeningContinuous =>
        'Tom is listening. Tap to stop voice chat',
      JoseAssistantPhase.joseSpeaking =>
        'Tom is speaking. Tap to interrupt and talk',
    };
  }

  @override
  Widget build(BuildContext context) {
    final color = _primaryColor();
    final isAnimated = widget.phase != JoseAssistantPhase.standby;

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: _semanticLabel(),
      child: InkWell(
        onTap: widget.onTap,
        customBorder: const CircleBorder(),
        child: AnimatedBuilder(
          animation: _pulseController,
          builder: (context, _) {
            final pulse = isAnimated ? _pulseController.value : 0.0;
            final scale = widget.size / 140.0;
            final outerSize = (118.0 + (pulse * 18.0)) * scale;
            final middleSize = (100.0 + (pulse * 10.0)) * scale;

            return SizedBox(
              width: widget.size,
              height: widget.size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: outerSize,
                    height: outerSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color.withValues(alpha: 0.12 + (pulse * 0.08)),
                    ),
                  ),
                  Container(
                    width: middleSize,
                    height: middleSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: color.withValues(alpha: 0.4),
                        width: 2,
                      ),
                      color: color.withValues(alpha: 0.14),
                    ),
                  ),
                  Container(
                    width: 82 * scale,
                    height: 82 * scale,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: _orbGradientColors(),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.3),
                          blurRadius: 18 * scale,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Icon(
                      _centerIcon(),
                      size: 36 * scale,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _JoseQuickChip extends StatelessWidget {
  const _JoseQuickChip({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: ActionChip(
          avatar: Icon(icon, size: 18, color: iconColor),
          label: Text(
            label,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: WeCareColors.charcoalInk,
            ),
          ),
          backgroundColor: WeCareColors.cardWhite,
          side: const BorderSide(
            color: WeCareColors.warmBorder,
            width: 1.5,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          onPressed: onTap,
        ),
      ),
    );
  }
}

class _EmptyChatPrompt extends StatelessWidget {
  const _EmptyChatPrompt({required this.seniorName});

  final String seniorName;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 28,
              backgroundColor: WeCareColors.sageSoftBg,
              child: Icon(
                Icons.volunteer_activism_rounded,
                color: WeCareColors.deepSageAccessible,
                size: 28,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Namaste $seniorName, I\'m Tom',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: WeCareColors.charcoalInk,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap the circle above to speak naturally, or type below. I can check your medicines, call Surya or Justin, book a plumber, log your daily check-in, and chat with you anytime.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                height: 1.4,
                color: WeCareColors.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalmTranscriptBubble extends StatelessWidget {
  const _CalmTranscriptBubble({required this.message});

  final JoseConversationMessage message;

  @override
  Widget build(BuildContext context) {
    if (message.sender == JoseMessageSender.systemTool) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: WeCareColors.sageFixedMint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: Color(0xFF002117),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    message.text,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF002117),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final isUser = message.sender == JoseMessageSender.user;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? WeCareColors.cobaltPillBg
              : WeCareColors.surfaceSubtle,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 18),
          ),
          border: Border.all(
            color: isUser
                ? WeCareColors.cobaltBorderTint
                : WeCareColors.warmBorder,
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isUser ? 'You' : 'Tom',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: isUser
                    ? WeCareColors.calmIndigo
                    : WeCareColors.deepSageAccessible,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message.text,
              style: const TextStyle(
                fontSize: 17,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: WeCareColors.charcoalInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JoseSettingsSheet extends StatefulWidget {
  const _JoseSettingsSheet({required this.controller});

  final JoseAssistantController controller;

  @override
  State<_JoseSettingsSheet> createState() => _JoseSettingsSheetState();
}

class _JoseSettingsSheetState extends State<_JoseSettingsSheet> {
  late final TextEditingController _apiKeyCtrl;
  bool _obscureKey = true;

  @override
  void initState() {
    super.initState();
    _apiKeyCtrl = TextEditingController(
      text: widget.controller.customOverrideApiKey,
    );
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final settings = c.settings;
        final strings = JoseStrings(settings.language);

        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              20 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Tom Voice & Notes',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: WeCareColors.charcoalInk,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 28),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Language',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: WeCareColors.charcoalInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: JoseLanguage.values.map((lang) {
                      final selected = settings.language == lang;
                      return ChoiceChip(
                        selected: selected,
                        label: Text(lang.displayName),
                        onSelected: (_) async {
                          await c.updateSettings(
                            settings.copyWith(language: lang),
                          );
                          if (lang != JoseLanguage.auto) {
                            await c.repository.setLocaleCode(lang.code);
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Tom Voice',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: WeCareColors.charcoalInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: settings.voiceName,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      filled: true,
                      fillColor: WeCareColors.cardWhite,
                    ),
                    items: JoseConstants.voiceOptions
                        .map(
                          (v) => DropdownMenuItem<String>(
                            value: v.id,
                            child: Text(
                              v.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        c.updateSettings(settings.copyWith(voiceName: val));
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Gemini API Key (Built-In Protected Key Active)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: WeCareColors.charcoalInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Tom uses the protected built-in key automatically. Only enter a key below if you want to override it.',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: WeCareColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _apiKeyCtrl,
                          obscureText: _obscureKey,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: WeCareColors.cardWhite,
                            hintText: 'Optional custom Gemini API key',
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => _obscureKey = !_obscureKey),
                              icon: Icon(
                                _obscureKey
                                    ? Icons.visibility_rounded
                                    : Icons.visibility_off_rounded,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () async {
                          final entered = _apiKeyCtrl.text.trim();
                          await c.updateSettings(
                            settings.copyWith(
                              geminiApiKey: entered,
                            ),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  entered.isEmpty
                                      ? 'Reverted to built-in protected key'
                                      : 'Custom Gemini API key saved',
                                ),
                              ),
                            );
                          }
                        },
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                  if (c.reminders.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      strings.t('notes_title'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: WeCareColors.charcoalInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...c.reminders.take(5).map(
                          (r) => Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: WeCareDecorations.calmCard(),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.title,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (r.content.isNotEmpty)
                                  Text(
                                    r.content,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: WeCareColors.inkMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                  ],
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await c.clearConversationMemory();
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: WeCareColors.sosCrimsonDark,
                      side: const BorderSide(
                        color: WeCareColors.sosCrimsonDark,
                        width: 1.5,
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(strings.t('clear_memory')),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
