import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/app_user.dart';
import '../services/auth_service.dart';

class AppShell extends StatelessWidget {
  final Widget child;
  final String currentRoute;
  final Widget? floatingActionButton;

  const AppShell({
    super.key,
    required this.child,
    required this.currentRoute,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    final authService = AuthService();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      floatingActionButton: floatingActionButton,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 230,
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                  child: Row(
                    children: [
                      Image.asset('assets/images/logo.png', height: 30),
                      const SizedBox(width: 8),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('SmartTuba',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF14532D))),
                          Text('Fermentation AI',
                              style: TextStyle(
                                  fontSize: 10.5, color: Colors.grey)),
                        ],
                      ),
                    ],
                  ),
                ),
                FutureBuilder<AppUser?>(
                  future: authService.getCurrentAppUser(),
                  builder: (context, snapshot) {
                    final user = snapshot.data;
                    final name = user?.fullName.isNotEmpty == true
                        ? user!.fullName
                        : 'Signed in';
                    final roleLabel = user?.role == UserRole.expert
                        ? 'IT Expert'
                        : 'Producer';
                    return InkWell(
                      onTap: () => context.go('/settings'),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF16A34A).withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor:
                                  const Color(0xFF16A34A).withOpacity(0.2),
                              backgroundImage: (user?.photoUrl != null &&
                                      user!.photoUrl!.isNotEmpty)
                                  ? NetworkImage(user.photoUrl!)
                                  : null,
                              child: (user?.photoUrl == null ||
                                      user!.photoUrl!.isEmpty)
                                  ? Text(
                                      name.isNotEmpty
                                          ? name[0].toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                          color: Color(0xFF14532D),
                                          fontWeight: FontWeight.w700),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF14532D))),
                                  Text(roleLabel,
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF16A34A))),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                _NavItem(
                  icon: Icons.grid_view_rounded,
                  label: 'Dashboard',
                  route: '/dashboard',
                  isActive: currentRoute == '/dashboard',
                ),
                _NavItem(
                  icon: Icons.science_outlined,
                  label: 'Fermentation Input',
                  route: '/fermentation-input',
                  isActive: currentRoute == '/fermentation-input',
                ),
                _NavItem(
                  icon: Icons.sensors,
                  label: 'Live Monitoring',
                  route: '/live-monitoring',
                  isActive: currentRoute == '/live-monitoring',
                ),
                _NavItem(
                  icon: Icons.psychology_outlined,
                  label: 'AI Prediction',
                  route: '/ai-prediction',
                  isActive: currentRoute == '/ai-prediction',
                ),
                // NEW: Recommendations (UI + demo data only)
                _NavItem(
                  icon: Icons.tips_and_updates_outlined,
                  label: 'Recommendations',
                  route: '/recommendations',
                  isActive: currentRoute == '/recommendations',
                ),
                _NavItem(
                  icon: Icons.description_outlined,
                  label: 'Reports',
                  route: '/reports',
                  isActive: currentRoute == '/reports',
                ),
                _NavItem(
                  icon: Icons.notifications_outlined,
                  label: 'Notifications',
                  route: '/notifications',
                  isActive: currentRoute == '/notifications',
                ),
                _NavItem(
                  icon: Icons.person_outline,
                  label: 'My Profile',
                  route: '/settings',
                  isActive: currentRoute == '/settings',
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextButton.icon(
                    onPressed: () async {
                      await authService.logout();
                      if (context.mounted) context.go('/login');
                    },
                    icon:
                        const Icon(Icons.logout, size: 16, color: Colors.grey),
                    label: const Text('Log out',
                        style: TextStyle(color: Colors.grey, fontSize: 12.5)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String route;
  final bool isActive;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.route,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Material(
        color: isActive
            ? const Color(0xFF16A34A).withOpacity(0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => context.go(route),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Icon(icon,
                    size: 19,
                    color: isActive
                        ? const Color(0xFF16A34A)
                        : Colors.grey.shade500),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    color: isActive
                        ? const Color(0xFF14532D)
                        : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
