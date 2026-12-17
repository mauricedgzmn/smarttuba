import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../models/app_user.dart';
import '../services/auth_service.dart';
import '../widgets/app_shell.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _green = Color(0xFF10B981);
  static const _teal = Color(0xFF14B8A6);
  static const _mint = Color(0xFFD1FAE5);
  static const _mintBorder = Color(0xFFA7F3D0);

  final AuthService _auth = AuthService();
  final TextEditingController _nameCtrl = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  AppUser? _user;
  bool _loading = true;
  bool _editing = false;
  bool _saving = false;
  bool _uploadingPhoto = false;

  Uint8List? _photoPreview;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final user = await _auth.getCurrentAppUser();

      if (!mounted) return;

      setState(() {
        _user = user;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
      });

      _showMessage('Could not load your profile. Please try again.');
    }
  }

  String get _displayName {
    final name = _user?.fullName.trim() ?? '';

    if (name.isNotEmpty) return name;

    return _auth.fallbackName ?? 'Your name';
  }

  String get _roleLabel {
    return _user?.role == UserRole.expert
        ? 'IT expert / evaluator'
        : 'Tuba Producer';
  }

  void _startEdit() {
    _nameCtrl.text = _user?.fullName.trim().isNotEmpty == true
        ? _user!.fullName
        : (_auth.fallbackName ?? '');

    setState(() {
      _editing = true;
    });
  }

  void _cancelEdit() {
    _nameCtrl.clear();

    setState(() {
      _editing = false;
    });
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();

    if (name.isEmpty) {
      _showMessage('Please enter your full name.');
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      await _auth.updateProfile(fullName: name);

      if (!mounted) return;

      setState(() {
        _user = AppUser(
          uid: _user?.uid ?? _auth.currentUser!.uid,
          fullName: name,
          email: _user?.email ?? _auth.currentUser?.email ?? '',
          role: _user?.role ?? UserRole.producer,
          photoUrl: _user?.photoUrl,
        );
        _editing = false;
      });

      _showMessage('Profile updated successfully.');
    } catch (_) {
      if (!mounted) return;

      _showMessage('Could not update your profile. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  Future<void> _changePhoto() async {
    if (_uploadingPhoto || _saving) return;

    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 50,
      );

      if (image == null || !mounted) return;

      final bytes = await image.readAsBytes();

      if (bytes.isEmpty) {
        _showMessage('The selected image could not be read.');
        return;
      }

      // The service enforces the final size limit.
      setState(() {
        _photoPreview = bytes;
        _uploadingPhoto = true;
      });

      await _auth.uploadProfilePhoto(image);

      if (!mounted) return;

      // Read the updated profile, including its saved photo.
      final updatedUser = await _auth.getCurrentAppUser();

      if (!mounted) return;

      setState(() {
        _user = updatedUser;
        _photoPreview = null;
      });

      _showMessage('Profile photo updated successfully.');
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _photoPreview = null;
      });

      final message = error is ArgumentError
          ? error.message.toString()
          : 'Could not save your photo. Please check your internet '
              'connection and Firestore permissions, then try again.';

      _showMessage(message);
    } finally {
      if (mounted) {
        setState(() {
          _uploadingPhoto = false;
        });
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
      );
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/settings',
      child: _loading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 40),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'My Profile',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF111827),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _headerCard(),
                      const SizedBox(height: 16),
                      _detailsCard(),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _mint),
      ),
      child: child,
    );
  }

  Widget _avatar(String displayName) {
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';
    final photoUrl = _user?.photoUrl;

    Widget fallback() {
      return Container(
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF10B981),
              Color(0xFFEAB308),
            ],
          ),
        ),
        child: Text(
          initial,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    Widget savedPhoto() {
      if (photoUrl == null || photoUrl.isEmpty) {
        return fallback();
      }

      if (photoUrl.startsWith('data:image/')) {
        try {
          final commaIndex = photoUrl.indexOf(',');

          if (commaIndex < 0) return fallback();

          final encoded = photoUrl.substring(commaIndex + 1);

          return Image.memory(
            base64Decode(encoded),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallback(),
          );
        } catch (_) {
          return fallback();
        }
      }

      return Image.network(
        photoUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback(),
      );
    }

    return SizedBox(
      width: 82,
      height: 82,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _photoPreview != null
                  ? Image.memory(
                      _photoPreview!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => fallback(),
                    )
                  : savedPhoto(),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Material(
              color: _green,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _uploadingPhoto || _saving ? null : _changePhoto,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: _uploadingPhoto
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.camera_alt_outlined,
                          size: 17,
                          color: Colors.white,
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerCard() {
    final displayName = _displayName;

    return _card(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 480;
          final avatar = _avatar(displayName);

          final nameAndRole = Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_editing)
                  _field(_nameCtrl, 'Full name')
                else
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      displayName,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF111827),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _teal,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _roleLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (_editing)
                      TextButton(
                        onPressed: _saving ? null : _cancelEdit,
                        child: const Text('Cancel'),
                      ),
                  ],
                ),
                if (_uploadingPhoto) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Saving profile photo...',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF065F46),
                    ),
                  ),
                ],
              ],
            ),
          );

          final actionButton = _editing
              ? FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.save_outlined,
                          size: 16,
                        ),
                  label: const Text('Save'),
                )
              : FilledButton.icon(
                  onPressed: _startEdit,
                  style: FilledButton.styleFrom(
                    backgroundColor: _mint,
                    foregroundColor: const Color(0xFF065F46),
                    elevation: 0,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 16,
                  ),
                  label: const Text('Edit'),
                );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    avatar,
                    const SizedBox(width: 14),
                    nameAndRole,
                  ],
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: actionButton,
                ),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              avatar,
              const SizedBox(width: 16),
              nameAndRole,
              const SizedBox(width: 12),
              actionButton,
            ],
          );
        },
      ),
    );
  }

  Widget _detailsCard() {
    final user = _auth.currentUser;
    final created = user?.metadata.creationTime;
    final email = user?.email ?? _user?.email ?? '—';

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Account Details',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF111827),
            ),
          ),
          const SizedBox(height: 18),
          _detailRow(
            Icons.mail_outline,
            'Email Address',
            Text(email),
          ),
          const SizedBox(height: 18),
          _detailRow(
            Icons.calendar_today_outlined,
            'Member Since',
            Text(
              created == null ? '—' : DateFormat('yyyy-MM-dd').format(created),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(
    IconData icon,
    String label,
    Widget value,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: const BoxDecoration(
            color: _mint,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 16,
            color: _green,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF065F46),
                ),
              ),
              const SizedBox(height: 4),
              DefaultTextStyle.merge(
                style: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xFF111827),
                ),
                child: value,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String hint,
  ) {
    return TextField(
      controller: controller,
      textCapitalization: TextCapitalization.words,
      enabled: !_saving,
      style: const TextStyle(
        fontSize: 13.5,
        color: Color(0xFF111827),
      ),
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: _mint,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: _mintBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: _mintBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(
            color: _green,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}
