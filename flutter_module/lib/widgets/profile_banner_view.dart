import 'package:flutter/widgets.dart';

import '../bridge/azi_bridge.dart';
import '../theme/azi_studio_theme.dart';
import 'azi_studio_icons.dart';
import 'azi_studio_ui.dart';
import 'azi_svg_icons.dart';

class ProfileHeaderCard extends StatefulWidget {
  const ProfileHeaderCard({
    super.key,
    required this.bridge,
    required this.profile,
    this.isOwnProfile = false,
    this.isProcessingMedia = false,
    this.onPickAvatar,
    this.onPickBanner,
    this.onClearBanner,
    this.onEditProfileInfo,
    this.onInspectBadge,
  });

  final AziBridgeController bridge;
  final PublicProfileModel profile;
  final bool isOwnProfile;
  final bool isProcessingMedia;
  final VoidCallback? onPickAvatar;
  final VoidCallback? onPickBanner;
  final VoidCallback? onClearBanner;
  final VoidCallback? onEditProfileInfo;
  final void Function(BadgeDetail badge)? onInspectBadge;

  @override
  State<ProfileHeaderCard> createState() => _ProfileHeaderCardState();
}

class _ProfileHeaderCardState extends State<ProfileHeaderCard> {
  int _videoTextureId = -1;
  String? _videoBoundSignature;

  @override
  void initState() {
    super.initState();
    _syncVideoBanner();
  }

  @override
  void didUpdateWidget(covariant ProfileHeaderCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.uid != widget.profile.uid ||
        oldWidget.profile.bannerKind != widget.profile.bannerKind ||
        oldWidget.profile.bannerUpdatedAt != widget.profile.bannerUpdatedAt ||
        oldWidget.profile.hasVideoBanner != widget.profile.hasVideoBanner) {
      _syncVideoBanner();
    }
  }

  Future<void> _syncVideoBanner() async {
    final p = widget.profile;
    final sig = '${p.uid}_${p.bannerKind}_${p.bannerUpdatedAt}';
    if (p.bannerKind != 'video' || !p.hasVideoBanner) {
      _releaseCurrentTexture();
      _videoBoundSignature = null;
      return;
    }
    if (_videoBoundSignature == sig && _videoTextureId >= 0) return;

    _releaseCurrentTexture();
    _videoBoundSignature = sig;
    final texId = await widget.bridge.createVideoBannerTexture(p.uid);
    if (!mounted) {
      if (texId >= 0) {
        widget.bridge.disposeVideoBannerTexture(texId);
      }
      return;
    }
    setState(() => _videoTextureId = texId);
  }

  void _releaseCurrentTexture() {
    if (_videoTextureId >= 0) {
      final old = _videoTextureId;
      _videoTextureId = -1;
      widget.bridge.disposeVideoBannerTexture(old);
    }
  }

  @override
  void dispose() {
    _releaseCurrentTexture();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AziStudioTheme.colorsOf(context);
    final type = AziStudioTheme.typeOf(context);
    final p = widget.profile;
    final progressTo100 = (p.fullListensCount / 100.0).clamp(0.0, 1.0);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final avatarPx = (80 * dpr).round().clamp(120, 360);

    final showPendingPreview = widget.isOwnProfile && p.hasPendingMedia;
    final effectiveAvatarBytes = (showPendingPreview &&
            p.pendingAvatarBytes != null &&
            p.pendingAvatarBytes!.isNotEmpty)
        ? p.pendingAvatarBytes
        : p.avatarBytes;

    final initial = p.displayName.trim().isEmpty
        ? 'A'
        : String.fromCharCode(p.displayName.trim().runes.first).toUpperCase();

    return Container(
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.hairlineStrong, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            height: 192,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                SizedBox(
                  height: 152,
                  width: double.infinity,
                  child: _buildBannerSurface(colors, showPendingPreview, dpr),
                ),
                if (showPendingPreview || widget.isOwnProfile)
                  Positioned(
                    top: 10,
                    left: 12,
                    right: 12,
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: showPendingPreview
                                ? Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xCC060609),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: const Color(0xCCF2B94B),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        AziIcon(
                                          AziIconKind.hourglass,
                                          size: 13,
                                          color: Color(0xFFF2B94B),
                                        ),
                                        SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            'На проверке у администратора',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              color: Color(0xFFFFFFFF),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                        if (widget.isOwnProfile) ...<Widget>[
                          const SizedBox(width: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (p.bannerKind != 'none' &&
                                  widget.onClearBanner != null)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: _BannerActionPill(
                                    icon: AziIconKind.close,
                                    label: 'Убрать баннер',
                                    onTap: widget.isProcessingMedia
                                        ? null
                                        : widget.onClearBanner,
                                  ),
                                ),
                              _BannerActionPill(
                                icon: AziIconKind.wallpaper,
                                label: 'Изменить баннер',
                                onTap: widget.isProcessingMedia
                                    ? null
                                    : widget.onPickBanner,
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                if (widget.isProcessingMedia)
                  const Positioned.fill(
                    bottom: 40,
                    child: ColoredBox(
                      color: Color(0x8A060609),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            AziSpinner(
                              size: 24,
                              color: Color(0xFFFFFFFF),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Сжатие медиа...',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                color: Color(0xFFFFFFFF),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 18,
                  bottom: 0,
                  child: Semantics(
                    button: widget.isOwnProfile,
                    label: widget.isOwnProfile ? 'Изменить аватар' : 'Аватар',
                    child: GestureDetector(
                      onTap: widget.isOwnProfile && !widget.isProcessingMedia
                          ? widget.onPickAvatar
                          : null,
                      child: Stack(
                        children: <Widget>[
                          Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              color: colors.panelElevated,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: colors.panel,
                                width: 4,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: effectiveAvatarBytes != null &&
                                    effectiveAvatarBytes.isNotEmpty
                                ? Image.memory(
                                    effectiveAvatarBytes,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                    cacheWidth: avatarPx,
                                    cacheHeight: avatarPx,
                                  )
                                : Center(
                                    child: Text(
                                      initial,
                                      style: type.titleLg.copyWith(
                                        color: colors.accent,
                                      ),
                                    ),
                                  ),
                          ),
                          if (widget.isOwnProfile)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: colors.accent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.panel,
                                    width: 2,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: AziIcon(
                                  AziIconKind.camera,
                                  size: 13,
                                  color: colors.onAccent,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (widget.isOwnProfile && widget.onEditProfileInfo != null)
                  Positioned(
                    left: 112,
                    right: 12,
                    bottom: 0,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: AziButton(
                        label: 'Изменить',
                        icon: AziIconKind.edit,
                        variant: AziButtonVariant.secondary,
                        compact: true,
                        onPressed: widget.onEditProfileInfo,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (widget.isOwnProfile &&
                    p.pendingMediaRejectedReason.isNotEmpty) ...<Widget>[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.dangerSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colors.danger.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      'Медиа отклонено: ${p.pendingMediaRejectedReason}',
                      style: type.caption.copyWith(color: colors.danger),
                    ),
                  ),
                ],
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        p.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type.titleLg,
                      ),
                    ),
                    AziProfileInlineIcons(
                      verified: p.verified,
                      isAdmin: p.isAdmin,
                      badgeDetails: p.badgeDetails,
                      iconSize: 20,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        p.handleLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type.bodyMedium.copyWith(
                          color: p.primaryNickname != null
                              ? colors.accent
                              : colors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (p.primaryNickname != null)
                      AziProfileInlineIcons(
                        verified: p.verified,
                        isAdmin: p.isAdmin,
                        badgeDetails: const <BadgeDetail>[],
                        iconSize: 15,
                      ),
                  ],
                ),
                if (p.extraNicknames.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 3),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: p.extraNicknames
                        .map(
                          (nick) => Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Text(
                              '@$nick',
                              style: type.caption.copyWith(
                                fontSize: 12.5,
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ],
                if (p.bio.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    p.bio,
                    style: type.body.copyWith(color: colors.textPrimary),
                  ),
                ],
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.panelElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          AziIcon(
                            AziIconKind.headphones,
                            size: 16,
                            color: colors.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Полные прослушивания (≥95% без перемотки)',
                              style: type.caption.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${p.fullListensCount} / 100',
                            style: type.monoTimer.copyWith(
                              color: colors.accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AziProgressBar(
                        value: progressTo100,
                        height: 5,
                        color: colors.accent,
                        trackColor: colors.panel,
                        borderRadius: 3,
                      ),
                    ],
                  ),
                ),
                if (p.badgeDetails.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 14),
                  Text(
                    'Значки (${p.badgeDetails.length})',
                    style: type.titleSm,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: p.badgeDetails
                        .map(
                          (badge) => AziBadgeTile(
                            badge: badge,
                            isAdminHighlight: badge.badgeId == 'admin',
                            onTap: () {
                              widget.onInspectBadge?.call(badge);
                            },
                          ),
                        )
                        .toList(growable: false),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBannerSurface(
    AziStudioColors colors,
    bool showPendingPreview,
    double dpr,
  ) {
    final p = widget.profile;
    final bannerCacheW = (420 * dpr).round().clamp(480, 1280);
    if (showPendingPreview) {
      if (p.pendingBannerKind == 'image' &&
          p.pendingBannerBytes != null &&
          p.pendingBannerBytes!.isNotEmpty) {
        return Image.memory(
          p.pendingBannerBytes!,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          cacheWidth: bannerCacheW,
        );
      }
      if (p.pendingBannerKind == 'video') {
        return DecoratedBox(
          decoration: BoxDecoration(color: colors.panelElevated),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AziIcon(AziIconKind.videocam, size: 30, color: colors.accent),
                const SizedBox(height: 6),
                Text(
                  'Видео-баннер на проверке',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }
    if (p.bannerKind == 'video' && _videoTextureId >= 0) {
      return ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: 720,
            height: 304,
            child: Texture(textureId: _videoTextureId),
          ),
        ),
      );
    }
    if (p.bannerKind == 'image' &&
        p.bannerBytes != null &&
        p.bannerBytes!.isNotEmpty) {
      return Image.memory(
        p.bannerBytes!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: bannerCacheW,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.panelElevated,
        border: Border(
          bottom: BorderSide(color: colors.hairline, width: 1),
        ),
      ),
      child: Center(
        child: AziIcon(
          AziIconKind.graphicEq,
          size: 32,
          color: colors.textMuted.withValues(alpha: 0.35),
        ),
      ),
    );
  }
}

class _BannerActionPill extends StatelessWidget {
  const _BannerActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final AziIconKind icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: AziSpringPress(
        scaleDown: 0.9,
        enabled: onTap != null,
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0x9E060609),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0x38FFFFFF),
                  width: 1,
                ),
              ),
              alignment: Alignment.center,
              child: AziIcon(
                icon,
                size: 16,
                color: const Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
