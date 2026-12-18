import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode, compute;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../../../../cubits/user_cubit.dart';
import '../../../../generated/app_localizations.dart';
import '../../../../services/profile_apis.dart';
import '../../../common/widgets/assignee_avatar.dart';
import '../../../common/widgets/simple_cropper.dart';

class ProfilePage extends StatefulWidget {
  final fb.User user;
  final ProfileApis apis;

  /// [apis] is optional and defaults to real Firebase/ImagePicker
  /// implementations. Tests can pass a fake [ProfileApis] to isolate
  /// platform interactions.
  const ProfilePage({
    super.key,
    required this.user,
    this.apis = const ProfileApis(),
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Color? _selectedColor;
  final TextEditingController _nameCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.user.displayName ?? '';
    // Load displayName and color from Firestore if available
    widget.apis.firestore
        .collection('users')
        .doc(widget.user.uid)
        .get()
        .then((data) {
          if (!mounted || data == null) return;
          final storedName = (data['displayName'] as String?)?.trim();
          final storedColor = data['personalColor'];
          setState(() {
            if (storedName != null &&
                storedName.isNotEmpty &&
                _nameCtrl.text == (widget.user.displayName ?? '')) {
              _nameCtrl.text = storedName;
            }
            if (storedColor is int) {
              _selectedColor = Color(storedColor);
            }
          });
        })
        .catchError((e) {
          debugPrint(
            'ProfilePage: failed to fetch user ${widget.user.uid}: $e',
          );
        });
  }

  Future<void> _pickAndUploadPhoto() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final picked = await widget.apis.picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (picked == null) return;
    if (!mounted) return;
    // Optionally crop on non-web platforms using our SimpleCropper
    Uint8List? croppedBytes;
    if (!kIsWeb && widget.apis.useCropper) {
      // open simple cropper which returns bytes
      final bytes = await navigator.push(
        MaterialPageRoute(
          builder: (_) => SimpleCropper(imagePath: picked.path),
        ),
      );
      if (!mounted) return;
      if (bytes is Uint8List) {
        croppedBytes = bytes;
      }
    }
    // Ensure widget still mounted before showing modal progress
    if (!mounted) return;
    // Show modal progress
    setState(() => _saving = true);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      ),
    );
    try {
      final uid = widget.user.uid;
      final ref = widget.apis.storage.ref('users/$uid/profile.jpg');

      Uint8List uploadBytes;
      if (widget.apis.skipImageProcessing) {
        // In tests we may skip decoding/resizing and upload the raw bytes
        final bytes = croppedBytes ?? await picked.readAsBytes();
        if (!mounted) return;
        uploadBytes = bytes;
        await ref.putData(uploadBytes, null);
      } else if (croppedBytes != null) {
        // compress/resize cropped PNG bytes
        final encoded = await compute(_resizeAndEncodeJpeg, croppedBytes);
        if (!mounted) return;
        if (encoded == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not decode selected image.')),
          );
          return;
        }
        uploadBytes = encoded;
        await ref.putData(
          uploadBytes,
          SettableMetadata(contentType: 'image/jpeg'),
        );
      } else if (kIsWeb) {
        final bytes = await picked.readAsBytes() as Uint8List;
        if (!mounted) return;
        // decode and re-encode to control size
        final encoded = await compute<Uint8List, Uint8List?>(
          _resizeAndEncodeJpeg,
          bytes,
        );
        if (!mounted) return;
        if (encoded == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not decode selected image.')),
          );
          return;
        }
        uploadBytes = encoded;
        await ref.putData(
          uploadBytes,
          SettableMetadata(contentType: 'image/jpeg'),
        );
      } else {
        // no crop and not web: read file and compress
        final fileBytes = await picked.readAsBytes() as Uint8List;
        if (!mounted) return;
        final encoded = await compute(_resizeAndEncodeJpeg, fileBytes);
        if (!mounted) return;
        if (encoded == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not decode selected image.')),
          );
          return;
        }
        uploadBytes = encoded;
        await ref.putData(
          uploadBytes,
          SettableMetadata(contentType: 'image/jpeg'),
        );
      }

      final url = await ref.getDownloadURL();
      // update firebase auth profile and firestore
      await widget.user.updateProfile(
        displayName: widget.user.displayName,
        photoURL: url,
      );
      await widget.apis.firestore.collection('users').doc(uid).set({
        'photoURL': url,
      }, merge: true);
      await widget.user.reload();
      // update app-wide user cubit so other widgets (ProfileMenu) update immediately
      try {
        final refreshed = widget.apis.auth.currentUser;
        if (refreshed != null) {
          try {
            if (!mounted) return;
            final userCubit = context.read<UserCubit?>();
            userCubit?.setUser(refreshed);
          } catch (_) {
            // no cubit provided; ignore
          }
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {});
    } catch (e) {
      if (mounted && messenger != null) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to upload photo: $e')),
        );
      }
    } finally {
      if (mounted) navigator.pop();
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveProfile() async {
    final name = _nameCtrl.text.trim();
    // widget.user is non-nullable
    // Show modal progress
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      ),
    );
    try {
      await widget.user.updateProfile(
        displayName: name,
        photoURL: widget.user.photoURL,
      );
      await widget.apis.firestore.collection('users').doc(widget.user.uid).set({
        'displayName': name,
        if (_selectedColor != null) 'personalColor': _selectedColor!.toARGB32(),
      }, merge: true);
      await widget.user.reload();
      AssigneeAvatar.updateCache(
        widget.user.uid,
        displayName: name,
        personalColor: _selectedColor,
      );
      try {
        final refreshed = widget.apis.auth.currentUser ?? widget.user;
        if (mounted) {
          context.read<UserCubit?>()?.setUser(refreshed);
        }
      } catch (_) {}
    } catch (e) {
      if (messenger != null) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to save profile: $e')),
        );
      }
    } finally {
      if (mounted) navigator.pop();
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteAccount() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context);
        return AlertDialog(
          title: Text(l10n.deleteAccount),
          content: Text(l10n.deleteAccountConfirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.delete),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;
    if (!mounted) return;

    setState(() => _saving = true);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      ),
    );

    try {
      await FirebaseFunctions.instance
          .httpsCallable('deleteUserAccount')
          .call<void>();
      try {
        await fb.FirebaseAuth.instance.signOut();
      } catch (_) {}

      if (mounted) {
        navigator.popUntil((route) => route.isFirst);
      }
    } on fb.FirebaseAuthException catch (e) {
      if (mounted) {
        navigator.pop(); // Pop progress dialog
        setState(() => _saving = false);
      }
      if (e.code == 'requires-recent-login' && messenger != null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Please log out and log back in to delete your account.',
            ),
            duration: Duration(seconds: 4),
          ),
        );
      } else if (messenger != null) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to delete account: $e')),
        );
      }
    } catch (e) {
      if (mounted) {
        navigator.pop(); // Pop progress dialog
        setState(() => _saving = false);
      }
      if (messenger != null) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to delete account: $e')),
        );
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final user = widget.apis.auth.currentUser ?? widget.user;
    final color = _selectedColor;
    final onColor = color != null
        ? (ThemeData.estimateBrightnessForColor(color) == Brightness.dark
              ? const Color(0xFFFFFFFF)
              : const Color(0xFF1F1F1F))
        : scheme.onSurface;
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.profile),
        backgroundColor: color,
        foregroundColor: onColor,
      ),
      body: Container(
        decoration: color != null
            ? BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    color.withAlpha((0.10 * 255).round()),
                    color.withAlpha((0.03 * 255).round()),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              )
            : null,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (user.photoURL != null)
                CircleAvatar(
                  radius: 48,
                  backgroundImage: NetworkImage(user.photoURL!),
                  backgroundColor: color?.withAlpha((0.7 * 255).round()),
                )
              else
                CircleAvatar(
                  radius: 48,
                  backgroundColor:
                      color?.withAlpha((0.7 * 255).round()) ??
                      scheme.surfaceContainerHighest,
                  child: const Icon(Icons.person, size: 48),
                ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: onColor,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _saving ? null : _pickAndUploadPhoto,
                icon: const Icon(Icons.photo_camera),
                label: Text(l10n.changePhoto),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: l10n.displayName,
                  labelStyle: theme.textTheme.bodyMedium?.copyWith(
                    color: color ?? scheme.onSurfaceVariant,
                  ),
                  filled: color != null,
                  fillColor: color?.withAlpha((0.08 * 255).round()),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: color ?? scheme.outline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(
                      color: color ?? scheme.primary,
                      width: 2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Personal color:',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: color ?? scheme.onSurface,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkResponse(
                    onTap: _saving ? null : _pickColor,
                    radius: 24,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor:
                              color ?? scheme.surfaceContainerHighest,
                          child: color == null
                              ? Icon(
                                  Icons.color_lens,
                                  color: scheme.onSurfaceVariant,
                                  size: 18,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                user.email ?? 'No email',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: color ?? scheme.onSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
              // Debug: Show current user UID only in debug mode
              if (kDebugMode)
                Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: SelectableText(
                    'UID: ${user.uid}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: onColor,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _saving ? null : _saveProfile,
                child: _saving
                    ? const CircularProgressIndicator()
                    : Text(l10n.save),
              ),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  side: BorderSide(color: theme.colorScheme.error),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _saving ? null : _deleteAccount,
                icon: const Icon(Icons.delete_forever),
                label: Text(l10n.deleteAccount),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickColor() async {
    final scheme = Theme.of(context).colorScheme;
    final colors = [
      scheme.primary,
      scheme.secondary,
      scheme.tertiary,
      scheme.error,
      scheme.primaryContainer,
      scheme.secondaryContainer,
      scheme.tertiaryContainer,
      scheme.surfaceContainerHighest,
      scheme.surface,
      scheme.outline,
      scheme.inversePrimary,
      scheme.inverseSurface,
    ];
    final selected = await showDialog<Color>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).selectPersonalColor),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: colors
              .map(
                (color) => GestureDetector(
                  onTap: () => Navigator.of(context).pop(color),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: CircleAvatar(
                        backgroundColor: color,
                        radius: 18,
                        child: _selectedColor == color
                            ? Icon(
                                Icons.check,
                                color:
                                    ThemeData.estimateBrightnessForColor(
                                          color,
                                        ) ==
                                        Brightness.dark
                                    ? const Color(0xFFFFFFFF)
                                    : const Color(0xFF1F1F1F),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
    if (selected != null) {
      setState(() => _selectedColor = selected);
    }
  }
}

Uint8List? _resizeAndEncodeJpeg(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final resized = img.copyResize(decoded, width: 800);
  return Uint8List.fromList(img.encodeJpg(resized, quality: 85));
}
