import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_colors.dart';

const String _supportEmail = 'ecommerce@carsonlogistics.net';
const String _supportPhone = '+974 4423 1115';

void showSupportDialog() {
  Get.dialog<void>(
    AlertDialog(
      backgroundColor: AppColors.backgroundColorLight,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text(
        'Contact Support',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'We’re here to help. Choose how you’d like to contact us.',
              style: TextStyle(color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 18),
            _SupportContactRow(
              icon: Icons.email_outlined,
              label: 'Email',
              value: _supportEmail,
              onTap: () => _launchContact(
                Uri(scheme: 'mailto', path: _supportEmail),
                unavailableMessage: 'No email app is available on this device.',
              ),
            ),
            const SizedBox(height: 12),
            _SupportContactRow(
              icon: Icons.phone_outlined,
              label: 'Phone',
              value: _supportPhone,
              onTap: () => _launchContact(
                Uri(scheme: 'tel', path: '+97444231115'),
                unavailableMessage: 'No phone app is available on this device.',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: const Text(
            'Close',
            style: TextStyle(color: AppColors.primaryThemeColor),
          ),
        ),
      ],
    ),
    barrierDismissible: true,
  );
}

Future<void> _launchContact(
  Uri uri, {
  required String unavailableMessage,
}) async {
  try {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) _showLaunchError(unavailableMessage);
  } catch (_) {
    _showLaunchError(unavailableMessage);
  }
}

void _showLaunchError(String message) {
  Get.snackbar(
    'Unable to open app',
    message,
    snackPosition: SnackPosition.BOTTOM,
    backgroundColor: AppColors.backgroundColorMain,
    colorText: Colors.white,
    margin: const EdgeInsets.all(16),
  );
}

class _SupportContactRow extends StatelessWidget {
  const _SupportContactRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withOpacity(0.07),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primaryThemeColor, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                    const SizedBox(height: 3),
                    SelectableText(
                      value,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
