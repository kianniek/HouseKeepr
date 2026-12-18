import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Small helper that resolves a user's avatar URL from Firestore and shows
/// either the network image or initials fallback.
class AssigneeAvatar extends StatefulWidget {
  final String? userId;
  final String? displayName;

  /// Optional override for the photo URL. Useful for tests or when the
  /// caller already knows the URL and wants to avoid a Firestore lookup.
  final String? photoUrl;
  final double radius;

  const AssigneeAvatar({
    super.key,
    this.userId,
    this.displayName,
    this.photoUrl,
    this.radius = 16,
  });

  static void invalidateCache(String userId) {
    _AssigneeAvatarState._cache.remove(userId);
  }

  static void updateCache(
    String userId, {
    String? displayName,
    String? photoUrl,
    Color? personalColor,
  }) {
    final existing = _AssigneeAvatarState._cache[userId] ?? <String, dynamic>{};
    _AssigneeAvatarState._cache[userId] = {
      ...existing,
      'displayName': ?displayName,
      'photoURL': ?photoUrl,
      'personalColor': ?personalColor,
    };
  }

  @override
  State<AssigneeAvatar> createState() => _AssigneeAvatarState();
}

class _AssigneeAvatarState extends State<AssigneeAvatar> {
  static final Map<String, Map<String, dynamic>> _cache = {};
  String? _photoUrl;
  Color? _personalColor;
  String? _displayName;
  bool _loadFailed = false;

  static final Map<String, Future<Map<String, dynamic>?>> _inFlight = {};

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  void _loadUser() {
    final uid = widget.userId;
    _displayName = widget.displayName;
    _photoUrl = widget.photoUrl;
    _personalColor = null;
    _loadFailed = false;

    if (uid != null && _cache.containsKey(uid)) {
      final data = _cache[uid]!;
      _photoUrl = data['photoURL'] as String? ?? _photoUrl;
      _personalColor = data['personalColor'] as Color?;
      _displayName = data['displayName'] as String? ?? _displayName;
      _loadFailed = data['loadFailed'] as bool? ?? false;
      return;
    }

    if (uid == null) return;

    try {
      final future = _inFlight.putIfAbsent(uid, () async {
        try {
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .get();
          final data = doc.data();
          if (data == null) return null;
          final url = (data['photoURL'] is String)
              ? data['photoURL'] as String
              : null;
          final name = (data['displayName'] is String)
              ? data['displayName'] as String
              : null;
          Color? col;
          if (data['personalColor'] is int) {
            try {
              col = Color(data['personalColor'] as int);
            } catch (_) {}
          }
          final entry = <String, dynamic>{
            'photoURL': url,
            'displayName': name,
            'personalColor': col,
            'loadFailed': false,
          };
          _cache[uid] = entry;
          return entry;
        } finally {
          unawaited(_inFlight.remove(uid));
        }
      });

      future
          .then((entry) {
            if (!mounted || widget.userId != uid || entry == null) return;
            setState(() {
              _photoUrl = entry['photoURL'] as String? ?? _photoUrl;
              _personalColor = entry['personalColor'] as Color?;
              _loadFailed = false;
              final name = entry['displayName'] as String?;
              if (name != null) _displayName = name;
            });
          })
          .catchError((e) {
            debugPrint('AssigneeAvatar: failed to fetch user $uid: $e');
          });
    } catch (e) {
      debugPrint('AssigneeAvatar: Firestore unavailable: $e');
    }
  }

  @override
  void didUpdateWidget(covariant AssigneeAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.userId != oldWidget.userId) {
      _loadUser();
      return;
    }
    if (widget.displayName != oldWidget.displayName ||
        widget.photoUrl != oldWidget.photoUrl) {
      _displayName = widget.displayName;
      if (widget.photoUrl != null) {
        _photoUrl = widget.photoUrl;
        _loadFailed = false;
      }
      if (widget.userId != null && _cache.containsKey(widget.userId)) {
        final data = _cache[widget.userId]!;
        _photoUrl = data['photoURL'] as String? ?? _photoUrl;
        _personalColor = data['personalColor'] as Color?;
        _displayName = data['displayName'] as String? ?? _displayName;
        _loadFailed = data['loadFailed'] as bool? ?? false;
      }
    }
  }

  String _initials(String? name) {
    if (name == null || name.trim().isEmpty) return '?';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fallbackBg =
        _personalColor ?? theme.colorScheme.surfaceContainerHighest;
    final isDarkBg =
        ThemeData.estimateBrightnessForColor(fallbackBg) == Brightness.dark;
    final fallbackTextColor = isDarkBg
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF1F1F1F);
    // Validate URL and skip if it previously failed to load.
    final url = _photoUrl?.trim();
    final validUrl =
        url != null &&
        url.isNotEmpty &&
        (Uri.tryParse(url)?.hasAbsolutePath ?? false) &&
        (Uri.tryParse(url)?.scheme == 'https' ||
            Uri.tryParse(url)?.scheme == 'http');

    if (validUrl && !_loadFailed) {
      // Use Image.network with an errorBuilder to detect failures and
      // fall back to initials. We wrap the image in a ClipOval sized to
      // the circle avatar radius so we can control the fallback.
      final size = widget.radius * 2;
      return SizedBox(
        width: size,
        height: size,
        child: ClipOval(
          child: Image.network(
            url,
            fit: BoxFit.cover,
            width: size,
            height: size,
            // While loading, show a placeholder background color.
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return Container(color: fallbackBg);
            },
            errorBuilder: (context, error, stackTrace) {
              // Mark this URL as failed so we don't keep retrying.
              if (widget.userId != null) {
                _cache[widget.userId!] = {
                  'photoURL': _photoUrl,
                  'displayName': _displayName,
                  'personalColor': _personalColor,
                  'loadFailed': true,
                };
              }
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !_loadFailed) {
                  setState(() => _loadFailed = true);
                }
              });
              // Return initials fallback
              final initials = _initials(_displayName ?? widget.displayName);
              return Container(
                color: fallbackBg,
                alignment: Alignment.center,
                child: Text(
                  initials,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: widget.radius * 0.9,
                    color: fallbackTextColor,
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
    final initials = _initials(_displayName ?? widget.displayName);
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: fallbackBg,
      child: Text(
        initials,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: widget.radius * 0.9,
          color: fallbackTextColor,
        ),
      ),
    );
  }
}
