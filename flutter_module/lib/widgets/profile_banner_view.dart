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
                // Banner layer (Video Loop / Image / Architectural Base)
                SizedBox(
                  height: 152,
                  width: double.infinity,
                  child: _buildBannerSurface(scheme),
                ),

                // Edit banner trigger overlay
                if (widget.isOwnProfile)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (p.bannerKind != 'none' && widget.onClearBanner != null)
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
                          child: p.avatarBytes != null &&
                                  p.avatarBytes!.isNotEmpty
                              ? Image.memory(
                                  p.avatarBytes!,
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

                // Edit name/bio action on bottom-right under banner
                if (widget.isOwnProfile && widget.onEditProfileInfo != null)
                  Positioned(
                    right: 12,
                    bottom: 0,
                    child: OutlinedButton.icon(
                      onPressed: widget.onEditProfileInfo,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 36),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Изменить'),
                    ),
                  ),
              ],
            ),
          ),

          // Name, Handles, Role, Bio
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                    if (p.isAdmin) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'ADMIN',
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  p.handleLabel,
                  style: textTheme.bodyMedium?.copyWith(
                    color: p.primaryNickname != null
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                if (p.extraNicknames.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: p.extraNicknames
                        .map(
                          (nick) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: scheme.outlineVariant,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              '@$nick',
                              style: textTheme.labelMedium?.copyWith(
                                color: scheme.onSurface,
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

  Widget _buildBannerSurface(ColorScheme scheme) {
    final p = widget.profile;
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
            height: 40,
            child: Center(
              child: Icon(icon, size: 18, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
