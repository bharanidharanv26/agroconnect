import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/locale_controller.dart';
import '../../../core/services/backend_bootstrap.dart';
import '../../../core/services/health_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/app_logo.dart';

/// Phase 1 screen: shows the brand, local language switch, database health,
/// and the backend setup steps. Later phases replace `/` with the marketplace.
class SystemStatusScreen extends ConsumerStatefulWidget {
  const SystemStatusScreen({super.key, required this.backendStatus});

  final BackendStatus backendStatus;

  @override
  ConsumerState<SystemStatusScreen> createState() => _SystemStatusScreenState();
}

class _SystemStatusScreenState extends ConsumerState<SystemStatusScreen> {
  late bool _checking;
  HealthResult? _health;
  String? _healthError;

  @override
  void initState() {
    super.initState();
    _checking = widget.backendStatus.isReady;
    if (_checking) {
      _fetchHealth();
    }
  }

  Future<void> _fetchHealth() async {
    try {
      final result = await ref.read(healthCheckProvider)();
      if (!mounted) return;
      setState(() {
        _checking = false;
        _health = result;
        _healthError = result.ok ? null : 'The health check did not return ok.';
      });
    } catch (error) {
      if (!mounted) return;
      final message = error.toString();
      setState(() {
        _checking = false;
        _health = null;
        _healthError = message.length > 320
            ? '${message.substring(0, 320)}...'
            : message;
      });
    }
  }

  Future<void> _retry() async {
    setState(() {
      _checking = true;
      _health = null;
      _healthError = null;
    });
    await _fetchHealth();
  }

  _StatusVisual _visual(AppLocalizations l10n) {
    switch (widget.backendStatus.state) {
      case BackendState.notConfigured:
        return _StatusVisual(
          icon: Icons.cloud_off_rounded,
          color: AppColors.warning,
          softColor: AppColors.warningSoft,
          title: l10n.statusNotConfigured,
          body: l10n.statusNotConfiguredBody,
        );
      case BackendState.failed:
        return _StatusVisual(
          icon: Icons.error_outline_rounded,
          color: AppColors.danger,
          softColor: AppColors.dangerSoft,
          title: l10n.statusFailed,
          body: l10n.statusFailedBody,
          detail: widget.backendStatus.message,
        );
      case BackendState.ready:
        if (_checking) {
          return _StatusVisual(
            icon: Icons.sync_rounded,
            color: AppColors.info,
            softColor: AppColors.infoSoft,
            title: l10n.statusChecking,
            body: '',
          );
        }
        if (_healthError != null || _health?.ok != true) {
          return _StatusVisual(
            icon: Icons.cloud_off_rounded,
            color: AppColors.danger,
            softColor: AppColors.dangerSoft,
            title: l10n.statusFailed,
            body: l10n.statusFailedBody,
            detail: _healthError,
          );
        }
        return _StatusVisual(
          icon: Icons.task_alt_rounded,
          color: AppColors.success,
          softColor: AppColors.successSoft,
          title: l10n.statusConnected,
          body: l10n.statusConnectedBody,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final visual = _visual(l10n);
    final showRetry = widget.backendStatus.isReady;
    final schemaLabel = _health?.ok == true && _health?.schemaVersion != null
        ? l10n.schemaVersion(_health!.schemaVersion!)
        : null;

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF0F7EE), AppColors.canvas, Color(0xFFFCF8F0)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 960;
              final horizontal = constraints.maxWidth >= 600 ? 32.0 : 20.0;
              final hero = _HeroPanel(l10n: l10n);
              final status = _StatusPanel(
                l10n: l10n,
                visual: visual,
                checking: _checking,
                showRetry: showRetry,
                onRetry: _retry,
                schemaLabel: schemaLabel,
              );

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TopBar(l10n: l10n),
                        const SizedBox(height: 28),
                        if (isWide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 11, child: hero),
                              const SizedBox(width: 28),
                              Expanded(flex: 9, child: status),
                            ],
                          )
                        else ...[
                          hero,
                          const SizedBox(height: 20),
                          status,
                        ],
                        const SizedBox(height: 28),
                        _Footer(l10n: l10n),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StatusVisual {
  const _StatusVisual({
    required this.icon,
    required this.color,
    required this.softColor,
    required this.title,
    required this.body,
    this.detail,
  });

  final IconData icon;
  final Color color;
  final Color softColor;
  final String title;
  final String body;
  final String? detail;
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final languageCode = Localizations.localeOf(context).languageCode;
    final currentLanguage = languageCode == 'ta' ? l10n.tamil : l10n.english;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        AppLogo(size: 42, showTagline: true, tagline: l10n.tagline),
        PopupMenuButton<String>(
          tooltip: l10n.languageLabel,
          initialValue: languageCode,
          onSelected: (code) =>
              ref.read(localeControllerProvider.notifier).setLanguage(code),
          itemBuilder: (context) => [
            PopupMenuItem<String>(value: 'en', child: Text(l10n.english)),
            PopupMenuItem<String>(value: 'ta', child: Text(l10n.tamil)),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.translate_rounded,
                    size: 19,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    currentLanguage,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 22,
                    color: AppColors.inkMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final checks = [
      l10n.checkDatabase,
      l10n.checkStorage,
      l10n.checkRoles,
      l10n.checkApp,
    ];

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primaryDark, AppColors.primary],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -70,
              top: -70,
              child: _DecorativeCircle(size: 220, opacity: 0.07),
            ),
            Positioned(
              right: 80,
              bottom: -90,
              child: _DecorativeCircle(size: 180, opacity: 0.05),
            ),
            Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Text(
                      l10n.phaseLabel,
                      style: textTheme.labelMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    l10n.heroTitle,
                    style: textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.heroBody,
                    style: textTheme.bodyLarge?.copyWith(
                      color: Colors.white.withValues(alpha: 0.9),
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Divider(color: Colors.white.withValues(alpha: 0.18)),
                  const SizedBox(height: 18),
                  Text(
                    l10n.checklistTitle,
                    style: textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final item in checks) _ChecklistRow(text: item),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DecorativeCircle extends StatelessWidget {
  const _DecorativeCircle({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: opacity),
        ),
      ),
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.check_circle_rounded,
              size: 20,
              color: Color(0xFFFFD08A),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white.withValues(alpha: 0.95),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.l10n,
    required this.visual,
    required this.checking,
    required this.showRetry,
    required this.onRetry,
    required this.schemaLabel,
  });

  final AppLocalizations l10n;
  final _StatusVisual visual;
  final bool checking;
  final bool showRetry;
  final VoidCallback onRetry;
  final String? schemaLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final schema = schemaLabel;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.05),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(AppRadius.sm + 2),
                ),
                child: const Icon(
                  Icons.cloud_done_rounded,
                  color: AppColors.primaryDark,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.statusTitle,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: visual.softColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: checking
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.6),
                      )
                    : Icon(visual.icon, color: visual.color, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      visual.title,
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    if (visual.body.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        visual.body,
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.inkMuted,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (visual.detail != null && visual.detail!.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(AppRadius.sm + 2),
                border: Border.all(
                  color: AppColors.danger.withValues(alpha: 0.22),
                ),
              ),
              child: SelectableText(
                visual.detail!,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.danger,
                  height: 1.45,
                ),
              ),
            ),
          ],
          if (schema != null) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  schema,
                  style: textTheme.labelMedium?.copyWith(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          if (showRetry) ...[
            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: checking ? null : onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: Text(l10n.retry),
            ),
          ],
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(AppRadius.sm + 2),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.menu_book_rounded,
                    size: 18,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.setupDocs,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.inkMuted,
                      height: 1.45,
                    ),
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

class _Footer extends StatelessWidget {
  const _Footer({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.inkMuted, height: 1.45);

    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.agriculture_rounded,
              size: 18,
              color: AppColors.primaryDark,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                l10n.footer,
                textAlign: TextAlign.center,
                style: style,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(l10n.setupDocs, textAlign: TextAlign.center, style: style),
      ],
    );
  }
}
