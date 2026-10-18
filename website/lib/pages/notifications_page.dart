import 'package:flutter/material.dart';
import '../widgets/app_shell.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppShell(
      currentRoute: '/notifications',
      child: Center(
        child: Text('Notifications — coming soon',
            style: TextStyle(fontSize: 16, color: Colors.grey)),
      ),
    );
  }
}
