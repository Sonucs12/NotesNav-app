import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import 'app_bottom_sheet.dart';
import 'messages.dart';
import 'skeleton.dart';

Future<void> showPremiumLockSheet({
  required BuildContext context,
  required PdfNote note,
  required NotesRepository repo,
  required String? userEmail,
  required VoidCallback onOpenLogin,
}) {
  return showAppBottomSheet<void>(
    context: context,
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

  String get _upiQuery {
    final shortTitle = widget.note.title.length > 30
        ? widget.note.title.substring(0, 30)
        : widget.note.title;
    return 'pa=${Uri.encodeComponent(_info.upiId)}'
        '&pn=${Uri.encodeComponent('NotesNav')}'
        '&am=${widget.note.price}'
        '&cu=INR'
        '&tn=${Uri.encodeComponent(shortTitle)}';
  }

  String get _upiUrl => 'upi://pay?$_upiQuery';

  String get _qrImageUrl {
    final customQr = _info.supportQrUrl?.trim() ?? '';
    if (customQr.isNotEmpty) return customQr;
    return 'https://api.qrserver.com/v1/create-qr-code/?size=250x250&data=${Uri.encodeComponent(_upiUrl)}';
  }

  Future<void> _launchUpi([String? scheme]) async {
    final target = scheme != null ? '$scheme?$_upiQuery' : _upiUrl;
    final launched = await launchUrl(
      Uri.parse(target),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && scheme != null) {
      final fallback = await launchUrl(
        Uri.parse(_upiUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!fallback && mounted) {
        showMessage(context, 'No UPI app found on this device.');
      }
    } else if (!launched && mounted) {
      showMessage(context, 'No UPI app found on this device.');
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
    final loggedIn = widget.userEmail != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            _NoteHeader(
              title: widget.note.title,
              price: widget.note.price,
              label: loggedIn ? 'Premium Note' : 'Login to Purchase',
              description: loggedIn
                  ? 'This note is locked. Purchase it to get full access.'
                  : 'Please log in to your NotesNav account so we can unlock this note for you.',
            ),
            if (!loggedIn) ...[
              Text(
                'All purchased notes are permanently linked to your NotesNav account library.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: widget.onOpenLogin,
                  icon: const Icon(Icons.login),
                  label: const Text('Log in to Continue'),
                ),
              ),
            ] else if (_loading) ...[
              const SkeletonCardBlock(),
            ] else ...[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Text(
                    'How to buy',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const _StepRow('Scan the QR code below or tap a UPI button to pay directly.'),
                  const _StepRow('Send us the payment screenshot on WhatsApp.'),
                  const _StepRow('We will manually unlock this note for your account!'),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  spacing: 12,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 6,
                      children: [
                        Icon(Icons.qr_code_2, size: 18, color: colors.onSurfaceVariant),
                        Text(
                          'Scan to Pay',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Image.network(
                        _qrImageUrl,
                        width: 180,
                        height: 180,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox(
                          width: 180,
                          height: 180,
                          child: Center(child: Icon(Icons.qr_code_2, size: 64)),
                        ),
                      ),
                    ),
                    Text(
                      'Note: Before making payment, please message the admin on WhatsApp.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Text(
                    'Or Pay Directly with Mobile App',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => _launchUpi(),
                      child: Text(
                        'Pay ₹${widget.note.price} with Any UPI App',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: _UpiAppButton(
                          label: 'G Pay',
                          color: const Color(0xFF4285F4),
                          onTap: () => _launchUpi('gpay://upi/pay'),
                        ),
                      ),
                      Expanded(
                        child: _UpiAppButton(
                          label: 'PhonePe',
                          color: const Color(0xFF5F259F),
                          onTap: () => _launchUpi('phonepe://pay'),
                        ),
                      ),
                      Expanded(
                        child: _UpiAppButton(
                          label: 'Paytm',
                          color: const Color(0xFF00BAF2),
                          onTap: () => _launchUpi('paytmmp://pay'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Text(
                'After payment, send the screenshot on WhatsApp or Email with your account email to unlock this note.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Container(
                height: 48,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: colors.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: _launchWhatsApp,
                        child: const Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 8,
                            children: [
                              Icon(Icons.chat, size: 18, color: Color(0xFF25D366)),
                              Text('WhatsApp', style: TextStyle(fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Container(width: 1, height: 24, color: colors.outlineVariant),
                    Expanded(
                      child: InkWell(
                        onTap: _launchEmail,
                        child: const Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 8,
                            children: [
                              Icon(Icons.mail_outline, size: 18, color: Color(0xFFEA4335)),
                              Text('Email', style: TextStyle(fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NoteHeader extends StatelessWidget {
  const _NoteHeader({
    required this.title,
    required this.price,
    required this.label,
    required this.description,
  });

  final String title;
  final int price;
  final String label;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const amber = Color(0xFFD97706);
    const emerald = Color(0xFF10B981);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: 12,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: amber.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: amber.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              const Icon(Icons.workspace_premium_outlined, size: 16, color: amber),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: amber,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Text(
          description,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            spacing: 12,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 12,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: emerald.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: emerald.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      '₹$price',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: emerald,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'One-time payment',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Access till exam time',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF22C55E)),
        ),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

class _UpiAppButton extends StatelessWidget {
  const _UpiAppButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.black12),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}
