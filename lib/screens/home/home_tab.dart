import 'package:flutter/material.dart';
import '../../core/app_colors.dart';
import '../../core/app_routes.dart';
import '../../core/constants.dart';
import '../../models/application_draft.dart';
import '../../models/application_store.dart';
import '../../models/mock_application.dart';
import '../../models/permit_status.dart';
import '../../models/profile_store.dart';
import '../../services/auth_service.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/appeal_window.dart';
import 'home_cards.dart';

/// The Home tab shows only what the applicant needs right now: the status of
/// the permit and the next thing to do. Details are on their own screens, and
/// the 3-step guide is in Profile > Help & Support.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  PermitStatus _status = ApplicationStore.instance.status;

  @override
  void initState() {
    super.initState();
    ApplicationStore.instance.addListener(_syncFromStore);
  }

  @override
  void dispose() {
    ApplicationStore.instance.removeListener(_syncFromStore);
    super.dispose();
  }

  void _syncFromStore() {
    if (!mounted) return;
    // Always rebuild: the picked vehicle can change even when the status is the same.
    setState(() => _status = ApplicationStore.instance.status);
  }

  Future<void> _go(String route) async {
    ApplicationStore.instance.status = _status;
    var target = route;
    if (route == AppRoutes.applicationStatus &&
        _status == PermitStatus.declined) {
      target = AppRoutes.applicationDeclined;
    } else if (route == AppRoutes.permitDetails &&
        _status == PermitStatus.approved) {
      target = AppRoutes.applicationApproved;
    }
    if (route == AppRoutes.renewal && _status == PermitStatus.expired) {
      target = AppRoutes.permitExpired;
    }
    await Navigator.pushNamed(context, target);
    if (!mounted) return;
    setState(() => _status = ApplicationStore.instance.status);
  }

  Future<void> _openWizard() async {
    final store = ApplicationStore.instance;
    store.status = _status;
    await Navigator.pushNamed(context, AppRoutes.apply);
    if (!mounted) return;
    setState(() => _status = store.status);
  }

  @override
  Widget build(BuildContext context) {
    final app = MockApplication.resolve(_status);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        AnimatedBuilder(
          animation: ProfileStore.instance,
          builder: (context, child) => GreetingBanner(
            name: ProfileStore.instance.firstName,
            roleLabel: ProfileStore.instance.roleBadge,
          ),
        ),
        if (kShowDevTools && !AuthService.live) ...[
          const SizedBox(height: 12),
          _DevSwitcher(
            current: _status,
            onChanged: (s) => ApplicationStore.instance.setStatus(s),
          ),
        ],
        if (ApplicationStore.instance.vehicles.length > 1) ...[
          const SizedBox(height: 14),
          _VehiclePicker(store: ApplicationStore.instance),
        ],
        const SizedBox(height: 14),
        ..._content(app),
      ],
    );
  }

  List<Widget> _content(MockApplication app) {
    return switch (_status) {
      PermitStatus.none => [
          const StatusSummaryCard(
            icon: Icons.info_outline,
            title: 'No Active Permit',
            badgeText: 'UNREGISTERED',
            tone: BadgeTone.gold,
            message:
                'Apply for a parking permit to park in the campus parking zones.',
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Apply for Permit',
            showArrow: true,
            onPressed: _openWizard,
          ),
          const SizedBox(height: 4),
          Center(
            child: TextButton(
              onPressed: () => _go(AppRoutes.help),
              child: const Text(
                'How does it work?',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy),
              ),
            ),
          ),
        ],
      PermitStatus.draft => [
          StatusSummaryCard(
            icon: Icons.edit_note_outlined,
            title: 'Application Draft',
            badgeText: 'DRAFT',
            tone: BadgeTone.gray,
            message:
                'Your application for ${app.vehicleName} (${app.plate}) is saved. Continue where you left off.',
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Continue Application',
            showArrow: true,
            onPressed: _openWizard,
          ),
        ],
      PermitStatus.pending => [
          StatusSummaryCard(
            icon: Icons.hourglass_top_rounded,
            title: 'Application Submitted',
            badgeText: 'PENDING',
            tone: BadgeTone.gold,
            message:
                'Your application is waiting for review. We will notify you when it changes.',
            reference: app.referenceNo,
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Track Application',
            showArrow: true,
            onPressed: () => _go(AppRoutes.applicationStatus),
          ),
        ],
      PermitStatus.underReview => [
          StatusSummaryCard(
            icon: Icons.manage_search_rounded,
            title: 'Under Review',
            badgeText: 'UNDER REVIEW',
            tone: BadgeTone.gold,
            message:
                'An officer is checking your documents. This takes 24 to 48 hours.',
            reference: app.referenceNo,
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Track Application',
            showArrow: true,
            onPressed: () => _go(AppRoutes.applicationStatus),
          ),
        ],
      PermitStatus.declined => [
          StatusSummaryCard(
            icon: Icons.cancel_outlined,
            title: 'Application Declined',
            badgeText: 'DECLINED',
            tone: BadgeTone.red,
            message: 'Fix the items below, then file an appeal.',
            reference: app.referenceNo,
            footer: DeclinedDetailsCard(app: app, embedded: true),
          ),
          const SizedBox(height: 16),
          AppealButton(
            referenceNo: app.referenceNo,
            label: 'File an Appeal',
            onPressed: () => _go(AppRoutes.appeal),
          ),
        ],
      PermitStatus.appealReview => [
          ApplicationStore.instance.appealReviewStarted
              ? StatusSummaryCard(
                  icon: Icons.manage_search_rounded,
                  title: 'Appeal Under Review',
                  badgeText: 'UNDER RE-EVALUATION',
                  tone: BadgeTone.gold,
                  message: 'An officer is now checking your appeal and corrected documents.',
                  reference: app.referenceNo,
                )
              : StatusSummaryCard(
                  icon: Icons.hourglass_top_rounded,
                  title: 'Appeal Submitted',
                  badgeText: 'WAITING FOR REVIEW',
                  tone: BadgeTone.gold,
                  message: 'Your appeal was received. It is waiting for the Security Office to start the review.',
                  reference: app.referenceNo,
                ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Track Appeal',
            showArrow: true,
            onPressed: () => _go(AppRoutes.applicationStatus),
          ),
        ],
      PermitStatus.approved => [
          StatusSummaryCard(
            icon: Icons.verified_outlined,
            title: 'Permit Approved',
            badgeText: 'APPROVED',
            tone: BadgeTone.green,
            message:
                'Permit ${app.permitNo}. Your sticker is being prepared. We will notify you when it is ready.',
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'View Permit',
            showArrow: true,
            onPressed: () => _go(AppRoutes.permitDetails),
          ),
        ],
      PermitStatus.stickerReady => [
          const PickupBanner(),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'View Pickup Details',
            showArrow: true,
            onPressed: () => _go(AppRoutes.stickerPickup),
          ),
        ],
      PermitStatus.active => [
          StatusSummaryCard(
            icon: Icons.check_circle_outline,
            title: 'Permit Active',
            badgeText: 'ACTIVE',
            tone: BadgeTone.green,
            message:
                'Permit ${app.permitNo} for ${app.plate}. Valid until ${app.validUntil}.',
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'View Permit',
            showArrow: true,
            onPressed: () => _go(AppRoutes.permitDetails),
          ),
        ],
      PermitStatus.expiringSoon => [
          StatusSummaryCard(
            icon: Icons.notification_important_outlined,
            title: 'Permit Expiring Soon',
            badgeText: 'EXPIRING',
            tone: BadgeTone.gold,
            message:
                'Your permit expires on ${app.validUntil}. Renew it to keep parking on campus.',
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Renew Permit',
            showArrow: true,
            onPressed: () => _go(AppRoutes.renewal),
          ),
        ],
      PermitStatus.expired => [
          StatusSummaryCard(
            icon: Icons.event_busy_outlined,
            title: 'Permit Expired',
            badgeText: 'EXPIRED',
            tone: BadgeTone.red,
            message:
                'Your permit expired on ${app.validUntil}. Renew it to park on campus again.',
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Renew Permit',
            showArrow: true,
            onPressed: () => _go(AppRoutes.renewal),
          ),
        ],
    };
  }
}

/// TESTING ONLY: lets you preview every status. Controlled by kShowDevTools.
class _DevSwitcher extends StatelessWidget {
  const _DevSwitcher({required this.current, required this.onChanged});

  final PermitStatus current;
  final ValueChanged<PermitStatus> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: AppColors.goldLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TESTING ONLY: preview a status',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: AppColors.goldDark,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final s in PermitStatus.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(s.label),
                      selected: s == current,
                      showCheckmark: false,
                      selectedColor: AppColors.navy,
                      backgroundColor: Colors.white,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: s == current ? Colors.white : AppColors.textDark,
                      ),
                      onSelected: (_) => onChanged(s),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// With two vehicles, Home shows one at a time. This row picks which one.
class _VehiclePicker extends StatelessWidget {
  const _VehiclePicker({required this.store});

  final ApplicationStore store;

  @override
  Widget build(BuildContext context) {
    final vehicles = store.vehicles;
    final focusId = store.focus?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'YOUR VEHICLES',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: AppColors.textHint,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (int i = 0; i < vehicles.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: _VehicleChip(
                  vehicle: vehicles[i],
                  selected: vehicles[i].id == focusId,
                  onTap: () => store.focusVehicle(vehicles[i].id),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _VehicleChip extends StatelessWidget {
  const _VehicleChip({required this.vehicle, required this.selected, required this.onTap});

  final VehicleRecord vehicle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.navy;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Show ${vehicle.plate}',
      child: Material(
        color: selected ? AppColors.navy : AppColors.inputFill,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: selected ? null : onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? AppColors.navy : AppColors.border),
            ),
            child: Row(
              children: [
                Icon(
                  vehicle.type == VehicleType.motorcycle
                      ? Icons.two_wheeler_rounded
                      : Icons.directions_car_rounded,
                  size: 20,
                  color: selected ? AppColors.gold : AppColors.navy,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        vehicle.plate.isEmpty ? '-' : vehicle.plate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: fg),
                      ),
                      Text(
                        vehicle.status.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: selected ? const Color(0xFFB7C6EC) : AppColors.textMuted,
                        ),
                      ),
                    ],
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
