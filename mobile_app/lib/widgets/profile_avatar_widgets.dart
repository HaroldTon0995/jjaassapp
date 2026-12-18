import 'package:flutter/material.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/helpers.dart';
import '../services/image_webp_converter.dart';
import '../services/profile_avatar_service.dart';

class ProfileAvatarView extends StatelessWidget {
  final String fallbackInitial;
  final double radius;
  final VoidCallback? onTap;

  const ProfileAvatarView({
    super.key,
    required this.fallbackInitial,
    this.radius = 19,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: ProfileAvatarService.avatarNotifier,
      builder: (context, rawUrl, _) {
        final avatarImage = ProfileAvatarService.memoryImageFor(rawUrl);
        final avatar = CircleAvatar(
          radius: radius,
          backgroundColor: AppTheme.navyColor,
          backgroundImage: avatarImage,
          child: avatarImage == null
              ? Text(
                  fallbackInitial,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: radius * 0.72,
                  ),
                )
              : null,
        );
        if (onTap == null) return avatar;
        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius + 4),
          child: avatar,
        );
      },
    );
  }
}

class ProfilePhotoDialog extends StatefulWidget {
  final String fallbackInitial;
  final bool isDark;

  const ProfilePhotoDialog({
    super.key,
    required this.fallbackInitial,
    this.isDark = false,
  });

  @override
  State<ProfilePhotoDialog> createState() => _ProfilePhotoDialogState();
}

class _ProfilePhotoDialogState extends State<ProfilePhotoDialog> {
  bool _saving = false;
  String? _previewDataUrl;

  @override
  void initState() {
    super.initState();
    _previewDataUrl = ProfileAvatarService.avatarNotifier.value;
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? picked = await ImagePickerPlatform.instance
          .getImageFromSource(
            source: source,
            options: const ImagePickerOptions(
              maxWidth: 480,
              maxHeight: 480,
            ),
          );
      if (picked == null || !mounted) return;
      final rawBytes = await picked.readAsBytes();
      final converted = await ImageWebpConverter.convertToWebp(
        bytes: rawBytes,
        originalName: picked.name,
        quality: 78,
        maxDimension: 480,
        fallbackBaseName: 'avatar',
      );
      if (!mounted) return;
      if (converted.bytes.length > 3 * 1024 * 1024) {
        Helpers.showSnackBar(
          context,
          'Please choose an image smaller than 3 MB.',
          isError: true,
        );
        return;
      }
      setState(() => _previewDataUrl = converted.dataUrl);
    } catch (e) {
      if (!mounted) return;
      Helpers.showSnackBar(
        context,
        'Unable to access ${source == ImageSource.camera ? 'camera' : 'gallery'}.',
        isError: true,
      );
    }
  }

  Future<void> _save() async {
    final dataUrl = _previewDataUrl;
    if (dataUrl == null || dataUrl.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      await ProfileAvatarService.saveAvatarDataUrl(dataUrl);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      Helpers.showSnackBar(context, 'Profile photo saved!');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      Helpers.showSnackBar(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _remove() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ProfileAvatarService.removeAvatar();
      if (!mounted) return;
      Navigator.of(context).pop(true);
      Helpers.showSnackBar(context, 'Profile photo removed.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      Helpers.showSnackBar(context, 'Failed to remove photo.', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark || AppTheme.isDark(context);
    final previewImage = ProfileAvatarService.memoryImageFor(_previewDataUrl);
    return AlertDialog(
      backgroundColor: isDark ? AppTheme.darkSurface : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.account_circle_rounded, color: AppTheme.primaryColor),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Profile Photo',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 48,
                backgroundColor: AppTheme.navyColor,
                backgroundImage: previewImage,
                child: previewImage == null
                    ? Text(
                        widget.fallbackInitial,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_rounded, size: 18),
                    label: const Text('Camera'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.navyColor,
                      foregroundColor: Colors.white,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Gallery'),
                  ),
                  if (ProfileAvatarService.avatarNotifier.value != null)
                    TextButton.icon(
                      onPressed: _saving ? null : _remove,
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: Colors.red,
                      ),
                      label: const Text(
                        'Remove',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: (_saving || _previewDataUrl == null) ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            foregroundColor: Colors.white,
          ),
          child: Text(_saving ? 'Saving...' : 'Save Photo'),
        ),
      ],
    );
  }
}
