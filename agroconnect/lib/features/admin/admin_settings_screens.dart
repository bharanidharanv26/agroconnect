import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/models.dart';
import '../../core/providers.dart';
import '../../core/services/repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/validators.dart';
import '../../shared/widgets/ui.dart';

class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  late Future<List<JsonMap>> _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _repo.fetchProfilesForAdmin();
  }

  void _reload() => setState(() => _future = _repo.fetchProfilesForAdmin());

  Future<void> _addPartner() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const _AddPartnerDialog(),
    );
    if (created == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Users and roles')),
        actions: [
          IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<JsonMap>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: appErrorMessage(context, snapshot.error!),
              onRetry: _reload,
            );
          }
          final users = snapshot.data ?? const [];
          return PagePadding(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: context.tr('Accounts'),
                  subtitle: context.tr(
                    'Sign-up makes customer accounts. A customer can register a farm from their dashboard. Add delivery partners here.',
                  ),
                  action: FilledButton.icon(
                    onPressed: _addPartner,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(context.tr('Delivery partner')),
                  ),
                ),
                const SizedBox(height: 16),
                if (users.isEmpty)
                  EmptyView(
                    icon: Icons.people_outline_rounded,
                    title: context.tr('No users found'),
                  )
                else
                  for (final user in users)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: AppColors.primarySoft,
                              child: Text(
                                (stringField(user, 'full_name') ?? 'A')
                                    .characters
                                    .first
                                    .toUpperCase(),
                                style: const TextStyle(
                                  color: AppColors.primaryDark,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    stringField(user, 'full_name') ?? '-',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    stringField(user, 'email') ?? '-',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: AppColors.inkMuted),
                                  ),
                                  if (stringField(user, 'phone') != null)
                                    Text(
                                      stringField(user, 'phone')!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: AppColors.inkMuted),
                                    ),
                                ],
                              ),
                            ),
                            RoleChip(role: stringField(user, 'role') ?? 'customer'),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AddPartnerDialog extends ConsumerStatefulWidget {
  const _AddPartnerDialog();

  @override
  ConsumerState<_AddPartnerDialog> createState() => _AddPartnerDialogState();
}

class _AddPartnerDialogState extends ConsumerState<_AddPartnerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _vehicleType = TextEditingController();
  final _vehicleNumber = TextEditingController();
  final _district = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [
      _email,
      _name,
      _phone,
      _vehicleType,
      _vehicleNumber,
      _district,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await AppRepository(ref.read(supabaseProvider)).addDeliveryPartner(
        email: _email.text,
        fullName: _name.text,
        phone: _phone.text,
        vehicleType: _vehicleType.text,
        vehicleNumber: _vehicleNumber.text,
        serviceDistrict: _district.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('Add delivery partner')),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.tr(
                    'The person must already have an AgroConnect account with this email. Their role changes to delivery partner.',
                  ),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.inkMuted),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(labelText: context.tr('Email')),
                  validator: (v) => validateEmail(v),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _name,
                  decoration: InputDecoration(labelText: context.tr('Full name')),
                  validator: (v) => validateRequired(v, field: context.tr('Full name')),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: context.tr('Phone')),
                  validator: (v) => validateIndianPhone(v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _vehicleType,
                        decoration: InputDecoration(
                          labelText: context.tr('Vehicle type'),
                          hintText: 'Bike, Auto, Van',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _vehicleNumber,
                        decoration: InputDecoration(
                          labelText: context.tr('Vehicle number'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _district,
                  decoration: InputDecoration(
                    labelText: context.tr('Service district'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(context.tr('Cancel')),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(context.tr('Add partner')),
        ),
      ],
    );
  }
}

class AdminPincodesScreen extends ConsumerStatefulWidget {
  const AdminPincodesScreen({super.key});

  @override
  ConsumerState<AdminPincodesScreen> createState() => _AdminPincodesScreenState();
}

class _AdminPincodesScreenState extends ConsumerState<AdminPincodesScreen> {
  late Future<List<ServiceablePincode>> _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _repo.fetchAllPincodes();
  }

  void _reload() => setState(() => _future = _repo.fetchAllPincodes());

  Future<void> _edit(ServiceablePincode? existing) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PincodeDialog(pincode: existing),
    );
    if (saved == true) _reload();
  }

  Future<void> _toggle(ServiceablePincode sp, bool value) async {
    try {
      await _repo.savePincode(
        {
          'pincode': sp.pincode,
          'district': sp.district,
          'city': sp.city,
          'state': sp.state,
          'is_serviceable': value,
          'delivery_fee': sp.deliveryFee,
          'eta_min_days': sp.etaMinDays,
          'eta_max_days': sp.etaMaxDays,
          'cod_available': sp.codAvailable,
        },
        originalPincode: sp.pincode,
      );
      _reload();
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Serviceable pincodes')),
        actions: [
          IconButton(
            tooltip: context.tr('Add pincode'),
            onPressed: () => _edit(null),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<ServiceablePincode>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: appErrorMessage(context, snapshot.error!),
              onRetry: _reload,
            );
          }
          final pincodes = snapshot.data ?? const [];
          return PagePadding(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: context.tr('Delivery coverage'),
                  subtitle: context.tr(
                    'Orders are accepted only for serviceable pincodes with Cash on Delivery enabled.',
                  ),
                  action: FilledButton.icon(
                    onPressed: () => _edit(null),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(context.tr('Add')),
                  ),
                ),
                const SizedBox(height: 16),
                if (pincodes.isEmpty)
                  EmptyView(
                    icon: Icons.location_off_outlined,
                    title: context.tr('No pincodes configured'),
                  )
                else
                  for (final sp in pincodes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${sp.pincode} • ${sp.district}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    '${context.tr('Fee')}: ${formatInr(sp.deliveryFee)} • '
                                    '${sp.etaMinDays}-${sp.etaMaxDays} ${context.tr('days')} • '
                                    '${sp.codAvailable ? context.tr('COD available') : context.tr('COD off')}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: AppColors.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: context.tr('Edit'),
                              onPressed: () => _edit(sp),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            Switch(
                              value: sp.isServiceable,
                              onChanged: (value) => _toggle(sp, value),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PincodeDialog extends ConsumerStatefulWidget {
  const _PincodeDialog({this.pincode});

  final ServiceablePincode? pincode;

  @override
  ConsumerState<_PincodeDialog> createState() => _PincodeDialogState();
}

class _PincodeDialogState extends ConsumerState<_PincodeDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _pincode;
  late final TextEditingController _district;
  late final TextEditingController _city;
  late final TextEditingController _fee;
  late final TextEditingController _etaMin;
  late final TextEditingController _etaMax;
  late bool _cod;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.pincode;
    _pincode = TextEditingController(text: p?.pincode ?? '');
    _district = TextEditingController(text: p?.district ?? '');
    _city = TextEditingController(text: p?.city ?? '');
    _fee = TextEditingController(text: (p?.deliveryFee ?? 40).toString());
    _etaMin = TextEditingController(text: '${p?.etaMinDays ?? 2}');
    _etaMax = TextEditingController(text: '${p?.etaMaxDays ?? 4}');
    _cod = p?.codAvailable ?? true;
  }

  @override
  void dispose() {
    for (final c in [_pincode, _district, _city, _fee, _etaMin, _etaMax]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await AppRepository(ref.read(supabaseProvider)).savePincode(
        {
          'pincode': _pincode.text.trim(),
          'district': _district.text.trim(),
          'city': _city.text.trim().isEmpty ? null : _city.text.trim(),
          'state': 'Tamil Nadu',
          'is_serviceable': true,
          'delivery_fee': double.tryParse(_fee.text.trim()) ?? 40,
          'eta_min_days': int.tryParse(_etaMin.text.trim()) ?? 2,
          'eta_max_days': int.tryParse(_etaMax.text.trim()) ?? 4,
          'cod_available': _cod,
        },
        originalPincode: widget.pincode?.pincode,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.pincode == null
            ? context.tr('Add pincode')
            : context.tr('Edit pincode'),
      ),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _pincode,
                  keyboardType: TextInputType.number,
                  enabled: widget.pincode == null,
                  decoration: InputDecoration(labelText: context.tr('Pincode')),
                  validator: (v) => validatePincode(v),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _district,
                  decoration: InputDecoration(labelText: context.tr('District')),
                  validator: (v) =>
                      validateRequired(v, field: context.tr('District')),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _city,
                  decoration: InputDecoration(labelText: context.tr('City (optional)')),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _fee,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: context.tr('Delivery fee'),
                          prefixText: '₹ ',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _etaMin,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: context.tr('Min days')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _etaMax,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: context.tr('Max days')),
                      ),
                    ),
                  ],
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _cod,
                  onChanged: (v) => setState(() => _cod = v ?? false),
                  title: Text(context.tr('Cash on Delivery available')),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(context.tr('Cancel')),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(context.tr('Save')),
        ),
      ],
    );
  }
}

class AdminSupportScreen extends ConsumerStatefulWidget {
  const AdminSupportScreen({super.key});

  @override
  ConsumerState<AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends ConsumerState<AdminSupportScreen> {
  late Future<List<SupportTicket>> _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<SupportTicket>> _load() async {
    final rows = await _repo.fetchSupportTickets(admin: true);
    return rows.map((r) => SupportTicket.fromMap(r)).toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _update(SupportTicket ticket, String status) async {
    String? resolution;
    if (status == 'resolved' || status == 'closed') {
      resolution = await showReasonDialog(
        context,
        title: context.tr('Resolution note'),
        confirmLabel: context.tr('Save'),
        hint: context.tr('Tell the customer how this was solved'),
      );
      if (resolution == null) return;
    }
    try {
      await _repo.updateSupportTicket(ticket.id, {
        'status': status,
        if (resolution != null) 'resolution': resolution,
      });
      if (mounted) {
        showAppSnack(context, context.tr('Ticket updated.'));
        _reload();
      }
    } catch (error) {
      if (mounted) showActionError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Support tickets')),
        actions: [
          IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<SupportTicket>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: appErrorMessage(context, snapshot.error!),
              onRetry: _reload,
            );
          }
          final tickets = snapshot.data ?? const [];
          if (tickets.isEmpty) {
            return EmptyView(
              icon: Icons.support_agent_rounded,
              title: context.tr('No support tickets'),
            );
          }
          return PagePadding(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final ticket in tickets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ticket.subject,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              StatusChip(status: ticket.status),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${ticket.userName ?? '-'} • ${ticket.ticketNumber} • ${formatDateTime(ticket.createdAt)}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: AppColors.inkMuted),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            ticket.description,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(height: 1.4),
                          ),
                          if (ticket.resolution != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              '${context.tr('Resolution')}: ${ticket.resolution}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (ticket.status == 'open')
                                FilledButton(
                                  onPressed: () => _update(ticket, 'in_progress'),
                                  child: Text(context.tr('Start working')),
                                ),
                              if (ticket.status != 'resolved' &&
                                  ticket.status != 'closed')
                                OutlinedButton(
                                  onPressed: () => _update(ticket, 'resolved'),
                                  child: Text(context.tr('Resolve')),
                                ),
                              if (ticket.status == 'resolved')
                                OutlinedButton(
                                  onPressed: () => _update(ticket, 'closed'),
                                  child: Text(context.tr('Close')),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class AdminPaymentsScreen extends ConsumerStatefulWidget {
  const AdminPaymentsScreen({super.key});

  @override
  ConsumerState<AdminPaymentsScreen> createState() => _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends ConsumerState<AdminPaymentsScreen> {
  late Future<(List<JsonMap>, List<JsonMap>, List<CommissionSetting>)> _future;

  AppRepository get _repo => AppRepository(ref.read(supabaseProvider));

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<(List<JsonMap>, List<JsonMap>, List<CommissionSetting>)> _load() async {
    final results = await Future.wait([
      _repo.fetchPayments(),
      _repo.fetchPayouts(),
      _repo.fetchCommissionSettings(),
    ]);
    return (
      results[0] as List<JsonMap>,
      results[1] as List<JsonMap>,
      results[2] as List<CommissionSetting>,
    );
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _recordPayout() async {
    final farmers = await _repo.fetchFarmersForAdmin();
    if (!mounted) return;
    if (farmers.isEmpty) {
      showAppSnack(context, context.tr('No farmers yet.'), error: true);
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PayoutDialog(farmers: farmers),
    );
    if (saved == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Payments and payouts')),
        actions: [
          IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<(List<JsonMap>, List<JsonMap>, List<CommissionSetting>)>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: appErrorMessage(context, snapshot.error!),
              onRetry: _reload,
            );
          }
          final payments = snapshot.data?.$1 ?? const [];
          final payouts = snapshot.data?.$2 ?? const [];
          final commissions = snapshot.data?.$3 ?? const [];
          return PagePadding(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: context.tr('Commission'),
                  subtitle: context.tr(
                    'Commission is applied by the server when an order is placed.',
                  ),
                ),
                const SizedBox(height: 10),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (commissions.isEmpty)
                        Text(context.tr('No commission settings found.'))
                      else
                        for (final rate in commissions)
                          InfoRow(
                            label: rate.categoryName ?? context.tr('All categories'),
                            value: '${rate.ratePercent}%',
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SectionHeader(
                  title: context.tr('Farmer payouts'),
                  subtitle: context.tr('Record a manual payout after a bank transfer.'),
                  action: FilledButton.icon(
                    onPressed: _recordPayout,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(context.tr('Record payout')),
                  ),
                ),
                const SizedBox(height: 10),
                if (payouts.isEmpty)
                  AppCard(child: Text(context.tr('No payouts recorded yet.')))
                else
                  for (final payout in payouts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (payout['farmer_profiles'] is Map
                                            ? (payout['farmer_profiles'] as Map)['farm_name']
                                            : null)
                                        ?.toString() ??
                                        context.tr('Farmer'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    '${formatDateTime(stringField(payout, 'created_at'))} • ${stringField(payout, 'reference_no') ?? '-'}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: AppColors.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  formatInr(
                                    (payout['amount'] as num?)?.toDouble() ?? 0,
                                  ),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  stringField(payout, 'status') ?? '',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                const SizedBox(height: 20),
                SectionHeader(
                  title: context.tr('Payments'),
                  subtitle: context.tr('Cash on Delivery payments are marked paid by the server.'),
                ),
                const SizedBox(height: 10),
                if (payments.isEmpty)
                  AppCard(child: Text(context.tr('No payments recorded yet.')))
                else
                  for (final payment in payments)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    stringField(payment, 'order_number') ??
                                        (payment['orders'] is Map
                                            ? (payment['orders'] as Map)['order_number']
                                                    ?.toString() ??
                                                '-'
                                            : '-'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    '${stringField(payment, 'method') ?? ''} • ${formatDateTime(stringField(payment, 'created_at'))}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: AppColors.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  formatInr(
                                    (payment['amount'] as num?)?.toDouble() ?? 0,
                                  ),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                StatusChip(
                                  status: stringField(payment, 'status') ?? 'pending',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PayoutDialog extends ConsumerStatefulWidget {
  const _PayoutDialog({required this.farmers});

  final List<FarmerProfile> farmers;

  @override
  ConsumerState<_PayoutDialog> createState() => _PayoutDialogState();
}

class _PayoutDialogState extends ConsumerState<_PayoutDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _note = TextEditingController();
  String? _farmerId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _farmerId = widget.farmers.first.id;
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0 || _farmerId == null) {
      showAppSnack(context, context.tr('Enter a valid amount.'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await AppRepository(ref.read(supabaseProvider)).recordPayout(
        farmerId: _farmerId!,
        amount: amount,
        referenceNo: _reference.text,
        note: _note.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('Record farmer payout')),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _farmerId,
                decoration: InputDecoration(labelText: context.tr('Farmer')),
                items: [
                  for (final farmer in widget.farmers)
                    DropdownMenuItem(
                      value: farmer.id,
                      child: Text(farmer.farmName),
                    ),
                ],
                onChanged: (value) => setState(() => _farmerId = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.tr('Amount'),
                  prefixText: '₹ ',
                ),
                validator: (v) {
                  final n = double.tryParse(v?.trim() ?? '');
                  return (n == null || n <= 0)
                      ? context.tr('Enter a valid amount')
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reference,
                decoration: InputDecoration(
                  labelText: context.tr('Bank reference (optional)'),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                maxLines: 2,
                decoration: InputDecoration(labelText: context.tr('Note (optional)')),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(context.tr('Cancel')),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(context.tr('Save payout')),
        ),
      ],
    );
  }
}

class AdminAuditScreen extends ConsumerStatefulWidget {
  const AdminAuditScreen({super.key});

  @override
  ConsumerState<AdminAuditScreen> createState() => _AdminAuditScreenState();
}

class _AdminAuditScreenState extends ConsumerState<AdminAuditScreen> {
  late Future<List<JsonMap>> _future;

  @override
  void initState() {
    super.initState();
    _future = AppRepository(ref.read(supabaseProvider)).fetchAuditLogs();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Audit log'))),
      body: FutureBuilder<List<JsonMap>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: appErrorMessage(context, snapshot.error!),
              onRetry: () => setState(() {
                _future = AppRepository(ref.read(supabaseProvider)).fetchAuditLogs();
              }),
            );
          }
          final logs = snapshot.data ?? const [];
          if (logs.isEmpty) {
            return EmptyView(
              icon: Icons.policy_outlined,
              title: context.tr('No audit entries yet'),
            );
          }
          return PagePadding(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final log in logs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${stringField(log, 'action') ?? '-'} • ${stringField(log, 'entity_type') ?? ''}',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${(log['profiles'] is Map ? (log['profiles'] as Map)['full_name'] : null) ?? context.tr('System')} • ${formatDateTime(stringField(log, 'created_at'))}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: AppColors.inkMuted),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
