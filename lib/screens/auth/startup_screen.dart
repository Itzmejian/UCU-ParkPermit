import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_colors.dart';
import '../../core/app_routes.dart';
import '../../models/profile_store.dart';
import '../../services/auth_service.dart';
import '../../services/guard_service.dart' show kGuardRoute;
import '../../widgets/ucu_logo.dart';

/// First screen when someone is already logged in. It shows right away, then
/// checks the account with the server. A slow or missing connection never
/// leaves the phone on a blank screen: after a short wait it shows Try again.
class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key});

  static const String route = '/startup';

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  static const Duration _limit = Duration(seconds: 12);

  String? _error;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => _error = null);
    final c = Supabase.instance.client;
    final user = c.auth.currentUser;
    if (user == null) {
      _go(AppRoutes.welcome);
      return;
    }
    try {
      final guard = await c.rpc('is_guard').timeout(_limit);
      if (guard == true) {
        _go(kGuardRoute);
        return;
      }
      // Make sure the profile can be read before deciding where to go, so a
      // bad connection is not mistaken for an unfinished profile.
      await c.from('profiles').select('id').eq('id', user.id).maybeSingle().timeout(_limit);
      await AuthService.loadProfile().timeout(const Duration(seconds: 25));
      _go(ProfileStore.instance.profileCompleted ? AppRoutes.home : AppRoutes.completeProfile);
    } on TimeoutException {
      _fail('The connection is slow. Check your internet, then try again.');
    } catch (_) {
      _fail('Cannot reach UCU ParkPermit right now. Check your internet, then try again.');
    }
  }

  void _go(String route) {
    if (!mounted) return;
    // Replace everything, so Back does not return to this screen.
    Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() => _error = message);
  }

  Future<void> _logOut() async {
    setState(() => _signingOut = true);
    try {
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(AppRoutes.welcome, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.navy, AppColors.navyDark],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                const Spacer(flex: 3),
                const UcuLogo(size: 104),
                const SizedBox(height: 18),
                const Text(
                  'UCU ParkPermit',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white),
                ),
                const SizedBox(height: 4),
                const Text(
                  'OFFICIAL PORTAL',
                  style: TextStyle(
                    fontSize: 12,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w700,
                    color: AppColors.gold,
                  ),
                ),
                const Spacer(flex: 2),
                if (error == null) ...[
                  const SizedBox(
                    width: 30,
                    height: 30,
                    child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.gold),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Checking your account...',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                ] else ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 24,
                          backgroundColor: AppColors.errorLight,
                          child: Icon(Icons.wifi_off_rounded, color: AppColors.error),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'No connection',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textDark),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          error,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 13.5, height: 1.45, color: AppColors.textMuted),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.navy,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _signingOut ? null : _check,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Try again', style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: _signingOut ? null : _logOut,
                          child: const Text('Log out instead'),
                        ),
                      ],
                    ),
                  ),
                ],
                const Spacer(flex: 3),
                const Text(
                  'Urdaneta City University Security Office',
                  style: TextStyle(color: Colors.white54, fontSize: 11.5),
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
