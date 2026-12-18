import 'package:material_ui/material_ui.dart';
import '../bridge/azi_bridge.dart';
import '../widgets/azi_svg_icons.dart';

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
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final p = widget.profile;
    final progressTo100 = (p.fullListensCount / 100.0).clamp(0.0, 1.0);

    // Owner previews their pending avatar/banner; everyone else sees approved media
    final showPendingPreview = widget.isOwnProfile && p.hasPendingMedia;
    final effectiveAvatarBytes =
        (showPendingPreview &&
                p.pendingAvatarBytes != null &&
                p.pendingAvatarBytes!.isNotEmpty)
            ? p.pendingAvatarBytes
            : p.avatarBytes;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant, width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Banner + Overlapping Avatar
          SizedBox(
            height: 192,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Banner layer (Pending Preview / Video Loop / Image / Architectural Base)
                SizedBox(
                  height: 152,
                  width: double.infinity,
                  child: _buildBannerSurface(scheme, showPendingPreview),
                ),

                // Combined top banner overlay: pending-review badge + edit pills (prevents horizontal overlap)
                if (showPendingPreview || widget.isOwnProfile)
                  Positioned(
                    top: 10,
                    left: 12,
                    right: 12,
                    child: Row(
                      children: [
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
                                      color: Colors.black.withValues(alpha: 0.68),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: const Color(0xFFF2B94B)
                                            .withValues(alpha: 0.8),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.hourglass_top_rounded,
                                          size: 14,
                                          color: Color(0xFFF2B94B),
                                        ),
                                        SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            'На проверке у администратора',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white,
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
                        if (widget.isOwnProfile) ...[
                          const SizedBox(width: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (p.bannerKind != 'none' &&
                                  widget.onClearBanner != null)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: _BannerActionPill(
                                    icon: Icons.close_rounded,
                                    tooltip: 'Убрать баннер',
                                    onTap: widget.isProcessingMedia
                                        ? null
                                        : widget.onClearBanner,
                                  ),
                                ),
                              _BannerActionPill(
                                icon: Icons.wallpaper_rounded,
                                tooltip: 'Изменить баннер (фото или видео до 5с)',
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

                // Media transcode indicator
                if (widget.isProcessingMedia)
                  Positioned.fill(
                    bottom: 40,
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.48),
                      child: const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Сжатие медиа...',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Avatar overlapping bottom-left edge of banner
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
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: scheme.surfaceContainer,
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
                                  )
                                : Center(
                                    child: Text(
                                      p.displayName.isNotEmpty
                                          ? p.displayName[0].toUpperCase()
                                          : 'A',
                                      style: textTheme.headlineSmall?.copyWith(
                                        color: scheme.primary,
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
                                  color: scheme.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: scheme.surfaceContainer,
                                    width: 2,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.photo_camera_outlined,
                                  size: 14,
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Edit name/bio action on bottom-right under banner (bounded away from avatar)
                if (widget.isOwnProfile && widget.onEditProfileInfo != null)
                  Positioned(
                    left: 112,
                    right: 12,
                    bottom: 0,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: widget.onEditProfileInfo,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text(
                          'Изменить',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Name, Inline SVG Verification + Admin Icons, Handles, Extra Nicknames Below, Bio
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.isOwnProfile &&
                    p.pendingMediaRejectedReason.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Медиа отклонено: ${p.pendingMediaRejectedReason}',
                      style: textTheme.bodySmall?.copyWith(color: scheme.error),
                    ),
                  ),
                ],
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        p.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineSmall,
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
                  children: [
                    Flexible(
                      child: Text(
                        p.handleLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          color: p.primaryNickname != null
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (p.primaryNickname != null)
                      AziProfileInlineIcons(
                        verified: p.verified,
                        isAdmin: p.isAdmin,
                        badgeDetails: const [],
                        iconSize: 15,
                      ),
                  ],
                ),

                // Extra nicknames rendered directly below primary nickname in slightly smaller font
                if (p.extraNicknames.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: p.extraNicknames
                        .map(
                          (nick) => Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Text(
                              '@$nick',
                              style: textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ],

                if (p.bio.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    p.bio,
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ],

                // Progress toward 100 full listens badge
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.headphones_rounded,
                            size: 16,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Полные прослушивания (≥95% без перемотки)',
                              style: textTheme.labelMedium,
                            ),
                          ),
                          Text(
                            '${p.fullListensCount} / 100',
                            style: textTheme.labelLarge?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progressTo100,
                          minHeight: 5,
                          backgroundColor: scheme.surfaceContainer,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(scheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),

                // Badges showcase
                if (p.badgeDetails.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Значки (${p.badgeDetails.length})',
                    style: textTheme.labelLarge,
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

  Widget _buildBannerSurface(ColorScheme scheme, bool showPendingPreview) {
    final p = widget.profile;
    if (showPendingPreview) {
      if (p.pendingBannerKind == 'image' &&
          p.pendingBannerBytes != null &&
          p.pendingBannerBytes!.isNotEmpty) {
        return Image.memory(
          p.pendingBannerBytes!,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        );
      }
      if (p.pendingBannerKind == 'video') {
        return DecoratedBox(
          decoration: BoxDecoration(color: scheme.surfaceContainerHighest),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.videocam_rounded, size: 32, color: scheme.primary),
                const SizedBox(height: 4),
                const Text(
                  'Видео-баннер на проверке',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant, width: 0.8),
        ),
      ),
      child: Center(
        child: Icon(
          Icons.graphic_eq_rounded,
          size: 32,
          color: scheme.onSurfaceVariant.withValues(alpha: 0.32),
        ),
      ),
    );
  }
}

class _BannerActionPill extends StatelessWidget {
  const _BannerActionPill({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.56),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Icon(icon, size: 18, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
