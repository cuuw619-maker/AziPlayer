import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../theme/azi_studio_theme.dart';
import '../widgets/azi_studio_icons.dart';
import '../widgets/azi_studio_ui.dart';
import '../widgets/azi_svg_icons.dart';

/// Pure WidgetsApp E2EE voice call screen with lightweight ambient backdrop,
/// SF-Symbol-inspired vector icons, and single-purpose avatar pulse.
class CallScreen extends StatefulWidget {
  const CallScreen({
    super.key,
    required this.bridge,
    this.initialPeerName,
    this.initialPeerNickname,
  });

  final AziBridgeController bridge;
  final String? initialPeerName;
  final String? initialPeerNickname;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  Timer? _screenPollTimer;
  Uint8List? _remoteScreenBytes;
  bool _hadCall = false;
  bool _popped = false;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    final st = widget.bridge.state;
    _hadCall = st.activeCall != null || st.incomingCall != null;
    _screenPollTimer = Timer.periodic(
      const Duration(milliseconds: 420),
      (_) => _pollRemoteScreen(),
    );
  }

  Future<void> _pollRemoteScreen() async {
    if (!mounted || !widget.bridge.state.remoteScreenActive) {
      if (_remoteScreenBytes != null && mounted) {
        setState(() => _remoteScreenBytes = null);
      }
      return;
    }
    final bytes = await widget.bridge.getRemoteScreenFrame();
    if (!mounted || bytes == null || bytes.isEmpty) return;
    setState(() => _remoteScreenBytes = bytes);
  }

  @override
  void dispose() {
    _screenPollTimer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  String _formatCallSeconds(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.bridge,
      builder: (context, _) {
        final state = widget.bridge.state;
        final call = state.activeCall ?? state.incomingCall;
        if (call != null) {
          _hadCall = true;
        } else if (_hadCall && !_popped) {
          _popped = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          });
        }

        final colors = AziStudioTheme.colorsOf(context);
        final type = AziStudioTheme.typeOf(context);
        final peerName =
            call?.peerDisplayName ?? widget.initialPeerName ?? 'Друг';
        final peerNick = call?.peerNickname ?? widget.initialPeerNickname;
        final avatarBytes = call?.peerAvatarBytes;
        final isIncomingRinging =
            call != null && !call.isCaller && call.isRinging;
        final isActive = call?.isActive == true;
        final fingerprint = (call?.fingerprint.isNotEmpty == true)
            ? call!.fingerprint
            : state.callFingerprint;

        final statusText = isIncomingRinging
            ? 'Входящий аудиозвонок…'
            : isActive
                ? _formatCallSeconds(state.callDurationSec)
                : (call == null ? 'Завершение…' : 'Вызов…');

        return AziAmbientBackdrop(
          isDark: colors.isDark,
          glowIntensity: 0.72,
          colors: <Color>[
            colors.accentGlow,
            colors.isDark ? const Color(0xFF1F273B) : const Color(0xFFDFDACE),
            colors.background,
          ],
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, viewportBox) {
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: viewportBox.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              AziIconButton(
                                icon: AziIconKind.chevronDown,
                                semanticsLabel: 'Свернуть звонок',
                                backgroundColor:
                                    colors.panel.withValues(alpha: 0.52),
                                borderColor: colors.hairline,
                                onPressed: () {
                                  if (Navigator.of(context).canPop()) {
                                    Navigator.of(context).pop();
                                  }
                                },
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.panelElevated
                                          .withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: colors.hairlineStrong,
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        const AziE2eeLockIcon(size: 16),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            fingerprint.isNotEmpty
                                                ? 'E2EE · $fingerprint'
                                                : 'Защищено',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: type.caption.copyWith(
                                              color: colors.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 48),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Stack(
                                alignment: Alignment.center,
                                children: <Widget>[
                                  RepaintBoundary(
                                    child: AnimatedBuilder(
                                      animation: _pulseCtrl,
                                      builder: (context, child) {
                                        final s = isActive || isIncomingRinging
                                            ? 1.0 +
                                                0.12 *
                                                    Curves.easeInOutSine
                                                        .transform(
                                                      _pulseCtrl.value,
                                                    )
                                            : 1.0;
                                        return Transform.scale(
                                          scale: s,
                                          child: child,
                                        );
                                      },
                                      child: Container(
                                        width: 136,
                                        height: 136,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: colors.accent
                                              .withValues(alpha: 0.14),
                                        ),
                                      ),
                                    ),
                                  ),
                                  AziAvatar(
                                    name: peerName,
                                    bytes: avatarBytes,
                                    size: 108,
                                    borderColor: colors.accent
                                        .withValues(alpha: 0.55),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Flexible(
                                    child: Text(
                                      peerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type.titleLg,
                                    ),
                                  ),
                                  if (call != null)
                                    AziProfileInlineIcons(
                                      verified: call.peerVerified,
                                      isAdmin: call.peerIsAdmin,
                                      iconSize: 20,
                                    ),
                                ],
                              ),
                              if (peerNick != null &&
                                  peerNick.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 4),
                                Text(
                                  '@$peerNick',
                                  style: type.bodyMedium.copyWith(
                                    color: colors.accent,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Text(
                                statusText,
                                style: type.titleMd.copyWith(
                                  color: isActive
                                      ? colors.accent
                                      : colors.textSecondary,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              if (call != null &&
                                  call.peerMuted &&
                                  isActive) ...<Widget>[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.panelElevated,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: colors.hairline),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      AziIcon(
                                        AziIconKind.micOff,
                                        size: 16,
                                        color: colors.textSecondary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Собеседник выключил микрофон',
                                        style: type.caption.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (_remoteScreenBytes != null) ...<Widget>[
                                const SizedBox(height: 16),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(18),
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      maxWidth: 320,
                                      maxHeight: 280,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.panel,
                                      border: Border.all(
                                        color: colors.hairlineStrong,
                                      ),
                                    ),
                                    child: Image.memory(
                                      _remoteScreenBytes!,
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 20),
                          if (isIncomingRinging)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: <Widget>[
                                _CallCircleButton(
                                  icon: AziIconKind.callEnd,
                                  label: 'Отклонить',
                                  backgroundColor: colors.danger,
                                  foregroundColor: const Color(0xFFFFFFFF),
                                  onTap: () => widget.bridge
                                      .declineIncomingCall(callId: call.callId),
                                ),
                                _CallCircleButton(
                                  icon: AziIconKind.phone,
                                  label: 'Ответить',
                                  backgroundColor: colors.success,
                                  foregroundColor: const Color(0xFF061B12),
                                  onTap: () => widget.bridge
                                      .acceptIncomingCall(callId: call.callId),
                                ),
                              ],
                            )
                          else
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: <Widget>[
                                _CallCircleButton(
                                  icon: state.callMuted
                                      ? AziIconKind.micOff
                                      : AziIconKind.mic,
                                  label: state.callMuted
                                      ? 'Микр. выкл'
                                      : 'Микрофон',
                                  backgroundColor: state.callMuted
                                      ? colors.accent
                                      : colors.panelElevated,
                                  foregroundColor: state.callMuted
                                      ? colors.onAccent
                                      : colors.textPrimary,
                                  onTap: widget.bridge.toggleCallMute,
                                ),
                                _CallCircleButton(
                                  icon: AziIconKind.callEnd,
                                  label: 'Завершить',
                                  backgroundColor: colors.danger,
                                  foregroundColor: const Color(0xFFFFFFFF),
                                  size: 68,
                                  onTap: () async {
                                    await widget.bridge.endActiveCall(
                                      callId: call?.callId,
                                    );
                                    if (context.mounted &&
                                        Navigator.of(context).canPop()) {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                ),
                                _CallCircleButton(
                                  icon: state.callSpeaker
                                      ? AziIconKind.volume
                                      : AziIconKind.hearing,
                                  label: state.callSpeaker
                                      ? 'Громкая'
                                      : 'Обычная',
                                  backgroundColor: state.callSpeaker
                                      ? colors.accent
                                      : colors.panelElevated,
                                  foregroundColor: state.callSpeaker
                                      ? colors.onAccent
                                      : colors.textPrimary,
                                  onTap: widget.bridge.toggleCallSpeaker,
                                ),
                                _CallCircleButton(
                                  icon: state.callScreenSharing
                                      ? AziIconKind.videocamOff
                                      : AziIconKind.videocam,
                                  label: state.callScreenSharing
                                      ? 'Стоп экран'
                                      : 'Экран',
                                  backgroundColor: state.callScreenSharing
                                      ? colors.accent
                                      : colors.panelElevated,
                                  foregroundColor: state.callScreenSharing
                                      ? colors.onAccent
                                      : colors.textPrimary,
                                  onTap: () {
                                    if (state.callScreenSharing) {
                                      widget.bridge.stopScreenShare();
                                    } else {
                                      widget.bridge.startScreenShare();
                                    }
                                  },
                                ),
                              ],
                            ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _CallCircleButton extends StatelessWidget {
  const _CallCircleButton({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
    this.size = 60,
  });

  final AziIconKind icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final type = AziStudioTheme.typeOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          button: true,
          label: label,
          child: AziSpringPress(
            scaleDown: 0.90,
            onTap: onTap,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: backgroundColor,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: AziIcon(icon, color: foregroundColor, size: 26),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: type.caption),
      ],
    );
  }
}
