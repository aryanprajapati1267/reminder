import 'dart:io';
import 'package:flutter/material.dart';
import '../services/pref_service.dart';
import '../theme/app_theme.dart';

/// Displays the active user's profile image across app chrome, reacting to
/// [PrefService.profileRevision] updates and falling back cleanly to initials
/// or an icon when no valid image file is available.
class UserAvatar extends StatefulWidget {
  final double size;
  final String? fallbackText;
  final IconData? fallbackIcon;
  final double? fallbackIconSize;
  final Color? fallbackIconColor;
  final Color? backgroundColor;
  final TextStyle? textStyle;
  final BorderRadius? borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final String? imagePathOverride;
  final bool transparentWhenFallbackIcon;
  final bool showBorderOnFallback;

  const UserAvatar({
    super.key,
    required this.size,
    this.fallbackText,
    this.fallbackIcon,
    this.fallbackIconSize,
    this.fallbackIconColor,
    this.backgroundColor,
    this.textStyle,
    this.borderRadius,
    this.borderColor,
    this.borderWidth = 0,
    this.imagePathOverride,
    this.transparentWhenFallbackIcon = false,
    this.showBorderOnFallback = false,
  });

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  File? _imageFile;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    PrefService.profileRevision.addListener(_onProfileChanged);
    _resolveImage();
  }

  @override
  void didUpdateWidget(covariant UserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imagePathOverride != widget.imagePathOverride) {
      _resolveImage();
    }
  }

  @override
  void dispose() {
    PrefService.profileRevision.removeListener(_onProfileChanged);
    super.dispose();
  }

  void _onProfileChanged() {
    final currentFile = _imageFile;
    if (currentFile != null) {
      PaintingBinding.instance.imageCache.evict(FileImage(currentFile));
    }
    _resolveImage();
  }

  Future<void> _resolveImage() async {
    final generation = ++_loadGeneration;
    final rawPath = widget.imagePathOverride != null
        ? widget.imagePathOverride!.trim()
        : (await PrefService.getProfileImagePath())?.trim() ?? '';

    if (rawPath.isEmpty) {
      if (!mounted || generation != _loadGeneration) return;
      if (_imageFile != null) {
        setState(() => _imageFile = null);
      }
      return;
    }

    final file = File(rawPath);
    bool exists = false;
    try {
      exists = await file.exists();
    } catch (_) {
      exists = false;
    }

    if (!mounted || generation != _loadGeneration) return;

    final nextFile = exists ? file : null;
    if (_imageFile?.path != nextFile?.path || exists) {
      setState(() => _imageFile = nextFile);
    }
  }

  Widget _buildFallback(AppColors colors) {
    final isCircular = widget.borderRadius == null;
    final border = widget.showBorderOnFallback &&
            widget.borderColor != null &&
            widget.borderWidth > 0
        ? Border.all(color: widget.borderColor!, width: widget.borderWidth)
        : null;

    if (widget.fallbackIcon != null) {
      final icon = Icon(
        widget.fallbackIcon,
        size: widget.fallbackIconSize ?? widget.size * 0.55,
        color: widget.fallbackIconColor ?? colors.primary,
      );
      if (widget.transparentWhenFallbackIcon) {
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: Center(child: icon),
        );
      }
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.backgroundColor ?? colors.primarySoft,
          shape: isCircular ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: isCircular ? null : widget.borderRadius,
          border: border,
        ),
        child: Center(child: icon),
      );
    }

    final initial = (widget.fallbackText ?? 'A').trim();
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? colors.primarySoft,
        shape: isCircular ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircular ? null : widget.borderRadius,
        border: border,
      ),
      child: Center(
        child: Text(
          initial.isNotEmpty ? initial : 'A',
          style: widget.textStyle ??
              TextStyle(
                color: colors.primary,
                fontSize: widget.size * 0.4,
                fontWeight: FontWeight.bold,
              ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fallback = _buildFallback(colors);
    final file = _imageFile;
    if (file == null) {
      return fallback;
    }

    final isCircular = widget.borderRadius == null;
    final imageWidget = Image.file(
      file,
      key: ValueKey(file.path),
      width: widget.size,
      height: widget.size,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => fallback,
    );

    final clipped = isCircular
        ? ClipOval(child: imageWidget)
        : ClipRRect(borderRadius: widget.borderRadius!, child: imageWidget);

    if (widget.borderColor != null && widget.borderWidth > 0) {
      return Container(
        width: widget.size,
        height: widget.size,
        foregroundDecoration: BoxDecoration(
          shape: isCircular ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: isCircular ? null : widget.borderRadius,
          border: Border.all(
            color: widget.borderColor!,
            width: widget.borderWidth,
          ),
        ),
        child: clipped,
      );
    }

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: clipped,
    );
  }
}
