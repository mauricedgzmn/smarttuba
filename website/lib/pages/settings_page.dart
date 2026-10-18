import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/mock_profile_data.dart';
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

  final _auth = AuthService();
  final _nameCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();

  AppUser? _user;
  bool _loading = true;
  bool _editing = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    AppUser? user;
    try {
      user = await _auth.getCurrentAppUser();
    } catch (_) {
      user = null;
    }
    if (!mounted) return;
    setState(() {
      _user = user;
      _loading = false;
    });
  }

  String get _displayName {
    final n = _user?.fullName.trim() ?? '';
    if (n.isNotEmpty) return n;
    return _auth.fallbackName ?? 'Your name';
  }

  String get _roleLabel => _user?.role == UserRole.expert
      ? 'IT expert / evaluator'
      : 'Tuba producer';

  String get _locationText {
    final l = _user?.location?.trim() ?? '';
    return l.isEmpty ? '—' : l;
  }

  void _startEdit() {
    _nameCtrl.text = _user?.fullName.trim().isNotEmpty == true
        ? _user!.fullName
        : (_auth.fallbackName ?? '');
    _locationCtrl.text = _user?.location ?? '';
    setState(() => _editing = true);
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await _auth.updateProfile(
        fullName: name,
        location: _locationCtrl.text.trim(),
      );
      await _load();
      if (!mounted) return;
      setState(() => _editing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save profile: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/settings',
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 40),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('My Profile',
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF111827))),
                      const SizedBox(height: 16),
                      _headerCard(),
                      const SizedBox(height: 16),
                      _detailsCard(),
                      const SizedBox(height: 16),
                      _activityCard(),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  // ---------- Cards ----------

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

  Widget _headerCard() {
    final initial =
        _displayName.isNotEmpty ? _displayName[0].toUpperCase() : 'U';
    final verified = _auth.currentUser?.emailVerified ?? false;

    return _card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF10B981), Color(0xFFEAB308)],
              ),
            ),
            child: Text(initial,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_editing)
                  _field(_nameCtrl, 'Full name')
                else
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_displayName,
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF111827))),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: _teal,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(_roleLabel,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600)),
                    ),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                          verified
                              ? Icons.verified_user_outlined
                              : Icons.error_outline,
                          size: 13,
                          color: verified ? _green : Colors.orange),
                      const SizedBox(width: 3),
                      Text(verified ? 'Verified' : 'Email not verified',
                          style: TextStyle(
                              fontSize: 10.5,
                              color: verified ? _green : Colors.orange)),
                    ]),
                    if (_editing)
                      InkWell(
                        onTap: _saving
                            ? null
                            : () => setState(() => _editing = false),
                        child: Text('Cancel',
                            style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade600,
                                decoration: TextDecoration.underline)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _editing
              ? FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.save_outlined, size: 16),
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
                        horizontal: 18, vertical: 12),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                ),
        ],
      ),
    );
  }

  Widget _detailsCard() {
    final created = _auth.currentUser?.metadata.creationTime;
    final verified = _auth.currentUser?.emailVerified ?? false;
    final email = _auth.currentUser?.email ?? _user?.email ?? '—';

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Account Details',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
          const SizedBox(height: 16),
          _detailRow(Icons.mail_outline, 'Email Address', Text(email)),
          const SizedBox(height: 14),
          _detailRow(
            Icons.location_on_outlined,
            'Location',
            _editing
                ? _field(_locationCtrl, 'e.g. Catalunan Grande, Davao City')
                : Text(_locationText),
          ),
          const SizedBox(height: 14),
          _detailRow(
            Icons.calendar_today_outlined,
            'Member Since',
            Text(created == null
                ? '—'
                : DateFormat('yyyy-MM-dd').format(created)),
          ),
          const SizedBox(height: 14),
          _detailRow(Icons.shield_outlined, 'Account Status',
              Text(verified ? 'Verified' : 'Not verified')),
        ],
      ),
    );
  }

  Widget _activityCard() {
    Widget tile(String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF9),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(children: [
              Text(value,
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _green)),
              const SizedBox(height: 2),
              Text(label,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
            ]),
          ),
        );

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Text('Activity Summary',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFE5E7EB),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text('DEMO DATA',
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF4B5563))),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            tile('${MockProfileSummary.totalBatches}', 'Total Batches'),
            const SizedBox(width: 12),
            tile('${MockProfileSummary.activeBatches}', 'Active Batches'),
            const SizedBox(width: 12),
            tile(MockProfileSummary.avgQuality, 'Avg Quality'),
          ]),
        ],
      ),
    );
  }

  // ---------- Small helpers ----------

  Widget _detailRow(IconData icon, String label, Widget value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: const BoxDecoration(color: _mint, shape: BoxShape.circle),
          child: Icon(icon, size: 16, color: _green),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 11.5, color: Color(0xFF065F46))),
              const SizedBox(height: 2),
              DefaultTextStyle.merge(
                style:
                    const TextStyle(fontSize: 13.5, color: Color(0xFF111827)),
                child: value,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _field(TextEditingController c, String hint) {
    return TextField(
      controller: c,
      style: const TextStyle(fontSize: 13.5),
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: _mint,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
          borderSide: const BorderSide(color: _green, width: 1.5),
        ),
      ),
    );
  }
}
