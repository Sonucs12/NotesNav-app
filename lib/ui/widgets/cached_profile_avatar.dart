import 'dart:io';

import 'package:flutter/material.dart';

import '../../services/profile_photo_cache.dart';

class CachedProfileAvatar extends StatefulWidget {
  const CachedProfileAvatar({
    super.key,
    required this.userId,
    required this.photoUrl,
    required this.displayName,
  });

  final String userId;
  final String? photoUrl;
  final String displayName;

  @override
  State<CachedProfileAvatar> createState() => _CachedProfileAvatarState();
}

class _CachedProfileAvatarState extends State<CachedProfileAvatar> {
  late Future<File?> _photo;

  void _load() {
    _photo = ProfilePhotoCache.instance.load(widget.userId, widget.photoUrl);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CachedProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId || oldWidget.photoUrl != widget.photoUrl) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.displayName.trim();
    final fallback = CircleAvatar(
      radius: 28,
      child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: Theme.of(context).textTheme.titleLarge),
    );
    return FutureBuilder<File?>(
      // Reset the snapshot when accounts/photos change.
      key: ValueKey((widget.userId, widget.photoUrl)),
      future: _photo,
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) return fallback;
        final provider = ResizeImage.resizeIfNeeded(
          (56 * MediaQuery.devicePixelRatioOf(context)).ceil(),
          null,
          FileImage(file),
        );
        ProfilePhotoCache.instance.trackImage(file, provider);
        return ClipOval(
          child: Image(
            image: provider,
            width: 56, height: 56, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallback,
          ),
        );
      },
    );
  }
}
