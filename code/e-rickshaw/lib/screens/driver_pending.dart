import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/widget.dart';
import 'landingpage.dart';

/// Waiting room. DriverGate holds a live listener on this driver's document,
/// so approval moves him to the ride feed without any action on his part.
class DriverPending extends StatelessWidget {
  const DriverPending({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                height: 160,
                width: 160,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.hourglass_top_rounded,
                    size: 72, color: AppColors.primary),
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                name.isEmpty ? 'Awaiting approval' : 'Thanks, $name',
                style: AppText.display,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'The estate office is reviewing your registration. This screen '
                'will move on by itself the moment you are approved — you can '
                'leave the app open.',
                style: AppText.bodyMuted,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppColors.primary),
                  ),
                  SizedBox(width: AppSpacing.sm),
                  Text('Waiting for approval…', style: AppText.bodyMuted),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              SecondaryButton(
                label: 'Sign out',
                onPressed: () async {
                  await FirebaseAuth.instance.signOut();
                  if (context.mounted) {
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const Landing()),
                      (route) => false,
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
