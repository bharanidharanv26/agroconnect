import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/models.dart';
import '../../core/providers.dart';
import '../../core/services/repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/app_helpers.dart';
import '../../shared/widgets/ui.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  late Future<List<AppNotification>> _future;
  bool _marking = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<AppNotification>> _load() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return const [];
    final rows = await AppRepository(ref.read(supabaseProvider)).fetchNotifications(userId);
    return rows.map((r) => AppNotification.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  void _reload() {
    setState(() => _future = _load());
    ref.invalidate(unreadNotificationsProvider);
  }

  Future<void> _markAll() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    setState(() => _marking = true);
    try {
      await AppRepository(ref.read(supabaseProvider)).markAllNotificationsRead(userId);
      _reload();
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _marking = false);
    }
  }

  Future<void> _open(AppNotification n) async {
    if (!n.isRead) {
      try {
        await AppRepository(ref.read(supabaseProvider)).markNotificationRead(n.id);
        ref.invalidate(unreadNotificationsProvider);
        setState(() => _future = _load());
      } catch (_) {
        // Navigation should still work if marking read fails.
      }
    }
    if (!mounted) return;
    final profile = ref.read(currentProfileProvider).value;
    final farmerOrderId = stringField(n.data, 'farmer_order_id');
    final orderId = stringField(n.data, 'order_id');
    if (profile?.isFarmer == true && farmerOrderId != null) {
      context.push('/farmer/orders/$farmerOrderId');
    } else if (orderId != null && !(profile?.isFarmer ?? false)) {
      context.push('/customer/orders/$orderId');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Notifications')),
        actions: [
          IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<AppNotification>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(message: appErrorMessage(context, snapshot.error!), onRetry: _reload);
          }
          final items = snapshot.data ?? const [];
          if (items.isEmpty) {
            return EmptyView(
              icon: Icons.notifications_none_rounded,
              title: context.tr('No notifications yet'),
              message: context.tr('Order, delivery, and verification updates will appear here.'),
            );
          }
          final hasUnread = items.any((n) => !n.isRead);
          return PagePadding(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasUnread)
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: _marking ? null : _markAll,
                      icon: const Icon(Icons.done_all_rounded, size: 18),
                      label: Text(context.tr('Mark all as read')),
                    ),
                  ),
                if (hasUnread) const SizedBox(height: 8),
                for (final n in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      onTap: () => _open(n),
                      child: AppCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: n.isRead ? AppColors.canvas : AppColors.primarySoft,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _iconFor(n.type),
                                size: 20,
                                color: n.isRead ? AppColors.inkMuted : AppColors.primaryDark,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          n.title,
                                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                            fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      if (!n.isRead)
                                        Container(
                                          width: 9,
                                          height: 9,
                                          decoration: const BoxDecoration(color: AppColors.harvest, shape: BoxShape.circle),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(n.body, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted, height: 1.4)),
                                  const SizedBox(height: 5),
                                  Text(formatDateTime(n.createdAt), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted)),
                                ],
                              ),
                            ),
                          ],
                        ),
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

  IconData _iconFor(String type) {
    if (type.contains('order')) return Icons.receipt_long_outlined;
    if (type.contains('delivery')) return Icons.local_shipping_outlined;
    if (type.contains('farmer')) return Icons.agriculture_outlined;
    if (type.contains('payout')) return Icons.payments_outlined;
    return Icons.notifications_outlined;
  }
}

class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  late Future<List<SupportTicket>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<SupportTicket>> _load() async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return const [];
    final rows = await AppRepository(ref.read(supabaseProvider)).fetchSupportTickets(userId: userId);
    return rows.map((r) => SupportTicket.fromMap(Map<String, dynamic>.from(r))).toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _newTicket() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _NewTicketDialog(userId: ref.read(currentUserProvider)!.id),
    );
    if (created == true) {
      _reload();
      if (mounted) showAppSnack(context, context.tr('Support ticket created.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Support')),
        actions: [
          IconButton(onPressed: _reload, tooltip: context.tr('Refresh'), icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: FutureBuilder<List<SupportTicket>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const LoadingView();
          if (snapshot.hasError) return ErrorView(message: appErrorMessage(context, snapshot.error!), onRetry: _reload);
          final tickets = snapshot.data ?? const [];
          return PagePadding(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: context.tr('Help and support'),
                  subtitle: context.tr('Send us a question about orders, payments, delivery, or your account.'),
                  action: FilledButton.icon(
                    onPressed: _newTicket,
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: Text(context.tr('New ticket')),
                  ),
                ),
                const SizedBox(height: 16),
                if (tickets.isEmpty)
                  EmptyView(
                    icon: Icons.support_agent_rounded,
                    title: context.tr('No support tickets'),
                    message: context.tr('Create a ticket if you need help from the AgroConnect team.'),
                    action: FilledButton(onPressed: _newTicket, child: Text(context.tr('New ticket'))),
                  )
                else
                  for (final t in tickets)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(t.subject, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                                ),
                                StatusChip(status: t.status),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(t.description, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4)),
                            if (t.resolution != null && t.resolution!.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(AppRadius.sm)),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(context.tr('Resolution'), style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
                                    const SizedBox(height: 4),
                                    Text(t.resolution!),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(t.ticketNumber, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted)),
                                Text('• ${formatDateTime(t.createdAt)}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted)),
                                Text('• ${context.tr('Priority')}: ${t.priority}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted)),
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

class _NewTicketDialog extends ConsumerStatefulWidget {
  const _NewTicketDialog({required this.userId});

  final String userId;

  @override
  ConsumerState<_NewTicketDialog> createState() => _NewTicketDialogState();
}

class _NewTicketDialogState extends ConsumerState<_NewTicketDialog> {
  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _description = TextEditingController();
  String _category = 'general';
  bool _busy = false;

  @override
  void dispose() {
    _subject.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await AppRepository(ref.read(supabaseProvider)).createSupportTicket(
        userId: widget.userId,
        subject: _subject.text,
        description: _description.text,
        category: _category,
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
      title: Text(context.tr('New support ticket')),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _subject,
                  decoration: InputDecoration(labelText: context.tr('Subject')),
                  validator: (v) => (v == null || v.trim().length < 3) ? context.tr('Enter a subject') : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: InputDecoration(labelText: context.tr('Category')),
                  items: [
                    for (final c in ['general', 'order', 'payment', 'delivery', 'account'])
                      DropdownMenuItem(value: c, child: Text(context.tr('ticket.$c'))),
                  ],
                  onChanged: (v) => setState(() => _category = v ?? 'general'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  maxLines: 4,
                  decoration: InputDecoration(labelText: context.tr('Describe the issue')),
                  validator: (v) => (v == null || v.trim().length < 10) ? context.tr('Please write at least 10 characters') : null,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: Text(context.tr('Cancel'))),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(context.tr('Submit ticket')),
        ),
      ],
    );
  }
}
