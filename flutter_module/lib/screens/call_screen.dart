import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../widgets/azi_svg_icons.dart';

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
  }

  @override
  void dispose() {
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
      animation: Listenable.merge([widget.bridge, _pulseCtrl]),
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

        final scheme = Theme.of(context).colorScheme;
        final textTheme = Theme.of(context).textTheme;
        final peerName =
            call?.peerDisplayName ?? widget.initialPeerName ?? 'Друг';
        final peerNick = call?.peerNickname ?? widget.initialPeerNickname;
        final avatarBytes = call?.peerAvatarBytes;
        final isIncomingRinging =
            call != null && !call.isCaller && call.status == 'ringing';
        final isActive = call?.status == 'active';
        final fingerprint = (call?.fingerprint.isNotEmpty == true)
            ? call!.fingerprint
            : state.callFingerprint;

        final statusText = isIncomingRinging
            ? 'Входящий аудиозвонок…'
            : isActive
                ? _formatCallSeconds(state.callDurationSec)
                : (call == null ? 'Завершение…' : 'Вызов…');

        final pulseScale = isActive || isIncomingRinging
            ? 1.0 + 0.08 * Curves.easeInOutSine.transform(_pulseCtrl.value)
            : 1.0;

        return Scaffold(
          backgroundColor: scheme.surface,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, viewportBox) {
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: viewportBox.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                onPressed: () {
                                  if (Navigator.of(context).canPop()) {
                                    Navigator.of(context).pop();
                                  }
                                },
                                tooltip: 'Свернуть звонок',
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                ),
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
                                      color: scheme.surfaceContainerHigh,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: scheme.outlineVariant,
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const AziE2eeLockIcon(size: 16),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            fingerprint.isNotEmpty
                                                ? 'E2EE · $fingerprint'
                                                : 'Rust E2EE',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.labelSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 56),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.scale(
                        scale: pulseScale,
                        child: Container(
                          width: 132,
                          height: 132,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: scheme.primary.withValues(alpha: 0.14),
                          ),
                        ),
                      ),
                      Container(
                        width: 104,
                        height: 104,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: scheme.primary.withValues(alpha: 0.5),
                            width: 2,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: avatarBytes != null && avatarBytes.isNotEmpty
                            ? Image.memory(
                                avatarBytes,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              )
                            : Center(
                                child: Text(
                                  peerName.isNotEmpty
                                      ? peerName[0].toUpperCase()
                                      : 'A',
                                  style: textTheme.displaySmall?.copyWith(
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          peerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.headlineSmall,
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
                  if (peerNick != null && peerNick.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '@$peerNick',
                      style: textTheme.bodyMedium?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    statusText,
                    style: textTheme.titleMedium?.copyWith(
                      color: isActive ? scheme.primary : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (call != null && call.peerMuted && isActive) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.mic_off_rounded,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Собеседник выключил микрофон',
                            style: textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                            ],
                          ),
                          const SizedBox(height: 20),
                  if (isIncomingRinging)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _CallCircleButton(
                          icon: Icons.call_end_rounded,
                          label: 'Отклонить',
                          backgroundColor: scheme.error,
                          foregroundColor: scheme.onError,
                          onTap: () => widget.bridge.declineIncomingCall(
                            callId: call.callId,
                          ),
                        ),
                        _CallCircleButton(
                          icon: Icons.call_rounded,
                          label: 'Ответить',
                          backgroundColor: const Color(0xFF28A745),
                          foregroundColor: Colors.white,
                          onTap: () => widget.bridge.acceptIncomingCall(
                            callId: call.callId,
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _CallCircleButton(
                          icon: state.callMuted
                              ? Icons.mic_off_rounded
                              : Icons.mic_rounded,
                          label: state.callMuted ? 'Микр. выкл' : 'Микрофон',
                          backgroundColor: state.callMuted
                              ? scheme.primary
                              : scheme.surfaceContainerHigh,
                          foregroundColor: state.callMuted
                              ? scheme.onPrimary
                              : scheme.onSurface,
                          onTap: widget.bridge.toggleCallMute,
                        ),
                        _CallCircleButton(
                          icon: Icons.call_end_rounded,
                          label: 'Завершить',
                          backgroundColor: scheme.error,
                          foregroundColor: scheme.onError,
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
                              ? Icons.volume_up_rounded
                              : Icons.hearing_rounded,
                          label: state.callSpeaker ? 'Громкая' : 'Обычная',
                          backgroundColor: state.callSpeaker
                              ? scheme.primary
                              : scheme.surfaceContainerHigh,
                          foregroundColor: state.callSpeaker
                              ? scheme.onPrimary
                              : scheme.onSurface,
                          onTap: widget.bridge.toggleCallSpeaker,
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

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: backgroundColor,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, color: foregroundColor, size: 28),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: textTheme.labelSmall,
        ),
      ],
    );
  }
}
