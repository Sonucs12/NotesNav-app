import 'package:flutter/material.dart';

import '../../services/google_account_history.dart';
import 'app_bottom_sheet.dart';
import 'google_logo.dart';
import 'list_row_style.dart';

class GoogleAccountChoice {
  const GoogleAccountChoice([this.account]);
  final RememberedGoogleAccount? account;
}

Future<GoogleAccountChoice?> showGoogleAccountSheet({
  required BuildContext context,
  required List<RememberedGoogleAccount> accounts,
  required Future<void> Function(RememberedGoogleAccount) onRemove,
}) => showAppBottomSheet<GoogleAccountChoice>(context: context,
  builder: (_) => _GoogleAccountSheet(accounts: accounts, onRemove: onRemove));

class _GoogleAccountSheet extends StatefulWidget {
  const _GoogleAccountSheet({required this.accounts, required this.onRemove});
  final List<RememberedGoogleAccount> accounts;
  final Future<void> Function(RememberedGoogleAccount) onRemove;

  @override
  State<_GoogleAccountSheet> createState() => _GoogleAccountSheetState();
}

class _GoogleAccountSheetState extends State<_GoogleAccountSheet> {
  late final _accounts = ValueNotifier<List<RememberedGoogleAccount>>(widget.accounts);

  @override
  void dispose() {
    _accounts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    primary: true,
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8, children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 10),
          child: SheetHeading(title: 'Choose an account', icon: Icons.account_circle_outlined)),
        ValueListenableBuilder<List<RememberedGoogleAccount>>(
          valueListenable: _accounts,
          builder: (context, accounts, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            for (final account in accounts)
              ListTile(
                key: ValueKey(account.key),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                leading: CircleAvatar(child: Text(account.name.isEmpty
                  ? account.email.characters.first.toUpperCase()
                  : account.name.characters.first.toUpperCase())),
                title: Text(account.name.isEmpty ? account.email : account.name,
                  style: materialListTitleStyle(context), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: account.name.isEmpty ? null : Text(account.email,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(context, GoogleAccountChoice(account)),
                trailing: IconButton(tooltip: 'Forget account', icon: const Icon(Icons.close, size: 20),
                  onPressed: () async {
                    _accounts.value = _accounts.value.where((e) => e.key != account.key).toList();
                    await widget.onRemove(account);
                  }),
              ),
          ]),
        ),
        ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          leading: const CircleAvatar(child: GoogleLogo(size: 20)),
          title: Text('Login with another account', style: materialListTitleStyle(context)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.pop(context, const GoogleAccountChoice())),
      ]),
  );
}
