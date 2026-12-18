import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';

import '../../../../../generated/app_localizations.dart';
import '../../pages/profile_page.dart';
import 'settings_section_card.dart';

class SettingsAccountSection extends StatelessWidget {
  final VoidCallback onLogout;

  const SettingsAccountSection({super.key, required this.onLogout});

  String _accountSubtitle(fb.User? user, AppLocalizations l10n) {
    final displayName = user?.displayName?.trim();
    final email = user?.email?.trim();
    if (displayName != null && displayName.isNotEmpty) {
      return email != null && email.isNotEmpty
          ? '$displayName • $email'
          : displayName;
    }
    if (email != null && email.isNotEmpty) return email;
    return l10n.viewAccountSubtitle;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final errorColor = Theme.of(context).colorScheme.error;

    return SettingsCard(
      children: [
        StreamBuilder<fb.User?>(
          stream: fb.FirebaseAuth.instance.userChanges(),
          initialData: fb.FirebaseAuth.instance.currentUser,
          builder: (context, snapshot) {
            final current =
                snapshot.data ?? fb.FirebaseAuth.instance.currentUser;
            final subtitleText = _accountSubtitle(current, l10n);

            return ListTile(
              leading: CircleAvatar(
                backgroundImage: current?.photoURL != null
                    ? NetworkImage(current!.photoURL!)
                    : null,
                child: current?.photoURL == null
                    ? const Icon(Icons.person)
                    : null,
              ),
              title: Text(l10n.viewAccount),
              subtitle: Text(subtitleText),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                final targetUser =
                    current ?? fb.FirebaseAuth.instance.currentUser;
                if (targetUser != null) {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ProfilePage(user: targetUser),
                    ),
                  );
                }
              },
            );
          },
        ),
        ListTile(
          leading: Icon(Icons.logout, color: errorColor),
          title: Text(l10n.logout, style: TextStyle(color: errorColor)),
          onTap: onLogout,
        ),
      ],
    );
  }
}
