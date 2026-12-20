import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/models.dart';
import '../../core/providers.dart';
import '../../core/services/repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/validators.dart';
import '../../shared/widgets/ui.dart';

/// Edit name, phone, and profile photo for the signed-in account.
class ProfileSettingsCard extends ConsumerStatefulWidget {
  const ProfileSettingsCard({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<ProfileSettingsCard> createState() => _ProfileSettingsCardState();
}

class _ProfileSettingsCardState extends ConsumerState<ProfileSettingsCard> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  final _formKey = GlobalKey<FormState>();
  bool _busy = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.profile.fullName);
    _phone = TextEditingController(text: widget.profile.phone ?? '');
  }

  @override
  void didUpdateWidget(covariant ProfileSettingsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id) {
      _name.text = widget.profile.fullName;
      _phone.text = widget.profile.phone ?? '';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final phone = _phone.text.trim().isEmpty ? null : normalizeIndianPhone(_phone.text);
      await AppRepository(ref.read(supabaseProvider)).updateProfile(widget.profile.id, {
        'full_name': _name.text.trim(),
        'phone': phone,
      });
      ref.invalidate(currentProfileProvider);
      if (mounted) showAppSnack(context, context.tr('Profile saved.'));
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 80,
    );
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await picked.readAsBytes();
      final url = await AppRepository(ref.read(supabaseProvider))
          .uploadAvatar(widget.profile.id, bytes, picked.name);
      await AppRepository(ref.read(supabaseProvider))
          .updateProfile(widget.profile.id, {'avatar_url': url});
      ref.invalidate(currentProfileProvider);
      if (mounted) showAppSnack(context, context.tr('Photo updated.'));
    } catch (error) {
      if (mounted) showActionError(context, error);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return AppCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: AppColors.primarySoft,
                  backgroundImage: p.avatarUrl != null ? NetworkImage(p.avatarUrl!) : null,
                  child: p.avatarUrl == null
                      ? Text(
                          p.fullName.isNotEmpty ? p.fullName[0].toUpperCase() : 'A',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.fullName, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(p.email ?? '-', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          RoleChip(role: p.role),
                          OutlinedButton.icon(
                            onPressed: _uploading ? null : _changePhoto,
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 12)),
                            icon: _uploading
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.photo_camera_outlined, size: 18),
                            label: Text(context.tr('Change photo')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                labelText: context.tr('Full name'),
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
              validator: (v) => validateRequired(v, field: context.tr('Full name')),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: context.tr('Mobile number'),
                prefixIcon: const Icon(Icons.phone_outlined),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? null : validateIndianPhone(v),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : Text(context.tr('Save profile')),
            ),
          ],
        ),
      ),
    );
  }
}

class AddressDialog extends ConsumerStatefulWidget {
  const AddressDialog({
    super.key,
    required this.customerId,
    this.address,
    this.makeDefault = false,
  });

  final String customerId;
  final Address? address;
  final bool makeDefault;

  @override
  ConsumerState<AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends ConsumerState<AddressDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _label;
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _line1;
  late final TextEditingController _line2;
  late final TextEditingController _city;
  late final TextEditingController _district;
  late final TextEditingController _taluk;
  late final TextEditingController _village;
  late final TextEditingController _pincode;
  late bool _isDefault;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final a = widget.address;
    _label = TextEditingController(text: a?.label ?? 'Home');
    _name = TextEditingController(text: a?.recipientName ?? '');
    _phone = TextEditingController(text: a?.phone ?? '');
    _line1 = TextEditingController(text: a?.line1 ?? '');
    _line2 = TextEditingController(text: a?.line2 ?? '');
    _city = TextEditingController(text: a?.city ?? '');
    _district = TextEditingController(text: a?.district ?? '');
    _taluk = TextEditingController(text: a?.taluk ?? '');
    _village = TextEditingController(text: a?.village ?? '');
    _pincode = TextEditingController(text: a?.pincode ?? '');
    _isDefault = a?.isDefault ?? widget.makeDefault;
  }

  @override
  void dispose() {
    for (final c in [_label, _name, _phone, _line1, _line2, _city, _district, _taluk, _village, _pincode]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final phone = normalizeIndianPhone(_phone.text);
      await AppRepository(ref.read(supabaseProvider)).saveAddress(
        widget.customerId,
        {
          'label': _label.text.trim(),
          'recipient_name': _name.text.trim(),
          'phone': phone,
          'line1': _line1.text.trim(),
          'line2': _line2.text.trim().isEmpty ? null : _line2.text.trim(),
          'city': _city.text.trim(),
          'district': _district.text.trim(),
          'state': 'Tamil Nadu',
          'taluk': _taluk.text.trim().isEmpty ? null : _taluk.text.trim(),
          'village': _village.text.trim().isEmpty ? null : _village.text.trim(),
          'pincode': _pincode.text.trim(),
          'is_default': _isDefault,
        },
        id: widget.address?.id,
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
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.address == null ? context.tr('Add delivery address') : context.tr('Edit delivery address'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _label,
                          decoration: InputDecoration(labelText: context.tr('Label (Home, Shop)')),
                          validator: (v) => validateRequired(v, field: context.tr('Label')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(labelText: context.tr('Phone')),
                          validator: validateIndianPhone,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _name,
                    decoration: InputDecoration(labelText: context.tr('Recipient name')),
                    validator: (v) => validateRequired(v, field: context.tr('Recipient name')),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _line1,
                    decoration: InputDecoration(labelText: context.tr('House / street')),
                    validator: (v) => validateRequired(v, field: context.tr('House / street')),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _line2,
                    decoration: InputDecoration(labelText: context.tr('Area / landmark (optional)')),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _village,
                          decoration: InputDecoration(labelText: context.tr('Village (optional)')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _taluk,
                          decoration: InputDecoration(labelText: context.tr('Taluk (optional)')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _city,
                          decoration: InputDecoration(labelText: context.tr('City / town')),
                          validator: (v) => validateRequired(v, field: context.tr('City / town')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _district,
                          decoration: InputDecoration(labelText: context.tr('District')),
                          validator: (v) => validateRequired(v, field: context.tr('District')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _pincode,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: context.tr('Pincode'), helperText: context.tr('Tamil Nadu')),
                    validator: validatePincode,
                  ),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _isDefault,
                    onChanged: (v) => setState(() => _isDefault = v ?? false),
                    title: Text(context.tr('Set as default address')),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                        child: Text(context.tr('Cancel')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _busy ? null : _save,
                        child: _busy
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text(context.tr('Save address')),
                      ),
                    ],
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

class AddressListCard extends StatelessWidget {
  const AddressListCard({super.key, required this.address, this.trailing});

  final Address address;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_on_outlined, color: AppColors.primaryDark),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(address.label, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    if (address.isDefault)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(AppRadius.pill)),
                        child: Text(context.tr('Default'), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AppColors.primaryDark, fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(address.recipientName, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                Text(address.singleLine, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted, height: 1.4)),
                Text(address.phone, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted)),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
