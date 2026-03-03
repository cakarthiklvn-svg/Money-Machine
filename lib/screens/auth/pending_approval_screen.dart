import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../config/routes.dart';
import '../../providers/auth_provider.dart';

/// Shown to users whose account is pending admin approval.
class PendingApprovalScreen extends StatelessWidget {
  const PendingApprovalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRejected = auth.userStatus == 'rejected';

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: isDark
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF0D1117),
                    Color(0xFF161B22),
                    Color(0xFF0F3460),
                  ],
                )
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFF5F7FA),
                    Color(0xFFE8ECEF),
                    Color(0xFFD5D9E2),
                  ],
                ),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Icon
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(25),
                      color: isRejected
                          ? AppColors.lossBg
                          : AppColors.neutralBg,
                    ),
                    child: Icon(
                      isRejected
                          ? Icons.block_rounded
                          : Icons.hourglass_top_rounded,
                      size: 50,
                      color: isRejected ? AppColors.loss : AppColors.neutral,
                    ),
                  ),
                  const SizedBox(height: 30),

                  Text(
                    isRejected ? 'Access Denied' : 'Pending Approval',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: isRejected ? AppColors.loss : null,
                    ),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    isRejected
                        ? 'Your access request was rejected by the admin.\nPlease contact the admin for assistance.'
                        : 'Your account is pending admin approval.\nYou will be able to access the app once approved.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      color: isDark
                          ? AppColors.darkSubtext
                          : AppColors.lightSubtext,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // User email
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkCard : AppColors.lightCard,
                      borderRadius: BorderRadius.circular(12),
                      border: isDark
                          ? Border.all(color: AppColors.darkCardBorder)
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.person_outline, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          auth.email ?? 'Unknown',
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),

                  // Refresh button
                  SizedBox(
                    width: 220,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        await auth.refreshProfile();
                        if (context.mounted && auth.isApproved) {
                          Navigator.pushReplacementNamed(
                              context, AppRoutes.home);
                        }
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Check Status'),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Sign out
                  TextButton.icon(
                    onPressed: () async {
                      await auth.signOut();
                      if (context.mounted) {
                        Navigator.pushReplacementNamed(
                            context, AppRoutes.login);
                      }
                    },
                    icon: const Icon(Icons.logout, color: AppColors.loss,
                        size: 16),
                    label: const Text(
                      'Sign Out',
                      style: TextStyle(color: AppColors.loss),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
