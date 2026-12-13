import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import 'messages.dart';

Future<void> showPremiumLockSheet({
  required BuildContext context,
  required PdfNote note,
  required NotesRepository repo,
  required String? userEmail,
  required VoidCallback onOpenLogin,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _PremiumLockSheetBody(
      note: note,
      repo: repo,
      userEmail: userEmail,
      onOpenLogin: () {
        Navigator.pop(ctx);
        onOpenLogin();
      },
    ),
  );
}

class _PremiumLockSheetBody extends StatefulWidget {
  const _PremiumLockSheetBody({
    required this.note,
    required this.repo,
    required this.userEmail,
    required this.onOpenLogin,
  });

  final PdfNote note;
  final NotesRepository repo;
  final String? userEmail;
  final VoidCallback onOpenLogin;

  @override
  State<_PremiumLockSheetBody> createState() => _PremiumLockSheetBodyState();
}

class _PremiumLockSheetBodyState extends State<_PremiumLockSheetBody> {
  SellerPaymentInfo _info = SellerPaymentInfo.defaults;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    widget.repo.getSellerPaymentInfo(widget.note.uploadedBy).then((info) {
      if (mounted) {
        setState(() {
          _info = info;
          _loading = false;
        });
      }
    });
  }

  Future<void> _launchUpi() async {
    final shortTitle = widget.note.title.length > 30
        ? widget.note.title.substring(0, 30)
        : widget.note.title;
    final uri = Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: {
        'pa': _info.upiId,
        'pn': 'NotesNav',
        'am': '${widget.note.price}',
        'cu': 'INR',
        'tn': shortTitle,
      },
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) showMessage(context, 'No UPI app found on this device.');
    }
  }

  Future<void> _launchWhatsApp() async {
    final phone = (_info.whatsapp ?? SellerPaymentInfo.defaults.whatsapp!)
        .replaceFirst(RegExp(r'^\+'), '');
    final emailPart = widget.userEmail != null
        ? ' My email is: ${widget.userEmail}'
        : '';
    final msg =
        'Hi! I would like to purchase the note: *${widget.note.title}*.$emailPart';
    final uri = Uri.parse(
      'https://wa.me/$phone?text=${Uri.encodeComponent(msg)}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _launchEmail() async {
    final to = _info.email ?? SellerPaymentInfo.defaults.email!;
    final emailPart = widget.userEmail != null
        ? '\n\nMy account email is: ${widget.userEmail}'
        : '';
    final uri = Uri(
      scheme: 'mailto',
      path: to,
      queryParameters: {
        'subject': 'Purchase request for note: ${widget.note.title}',
        'body': 'Hi! I would like to purchase the note: ${widget.note.title}.$emailPart',
      },
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            spacing: 10,
            children: [
              Icon(Icons.workspace_premium, color: colors.primary),
              Expanded(
                child: Text(
                  'Premium Note • ₹${widget.note.price}',
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ],
          ),
          Text(
            widget.note.title,
            style: theme.textTheme.titleMedium,
          ),
          if (widget.userEmail == null) ...[
            Text(
              'Sign in with your NotesNav account first so your purchase can be unlocked for your email.',
              style: theme.textTheme.bodyMedium,
            ),
            FilledButton.icon(
              onPressed: widget.onOpenLogin,
              icon: const Icon(Icons.login),
              label: const Text('Sign In to NotesNav'),
            ),
          ] else if (_loading) ...[
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(),
              ),
            ),
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text('How to unlock', style: theme.textTheme.titleSmall),
                    const Text('1. Tap Pay via UPI (or pay to the UPI ID below).'),
                    const Text('2. Send your payment screenshot on WhatsApp.'),
                    const Text('3. Your note unlocks in both Web & Mobile!'),
                    const SizedBox(height: 4),
                    SelectableText(
                      'UPI ID: ${_info.upiId}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _launchUpi,
              icon: const Icon(Icons.qr_code_2),
              label: Text('Pay ₹${widget.note.price} via UPI'),
            ),
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _launchWhatsApp,
                    icon: const Icon(Icons.chat),
                    label: const Text('WhatsApp'),
                  ),
                ),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _launchEmail,
                    icon: const Icon(Icons.mail_outline),
                    label: const Text('Email'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
