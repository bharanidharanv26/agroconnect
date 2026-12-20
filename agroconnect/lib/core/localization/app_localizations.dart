import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Lightweight English and Tamil strings for the foundation screens.
///
/// Tamil text is written as natural Tamil, not word-by-word transliteration.
class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const List<Locale> supportedLocales = [Locale('en'), Locale('ta')];
  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('en'));
  }

  String get languageCode => locale.languageCode == 'ta' ? 'ta' : 'en';

  String text(String key, {Map<String, String> params = const {}}) {
    final String base = languageCode == 'ta'
        ? _taPhrases[key] ?? _strings['ta']![key] ?? key
        : _strings['en']![key] ?? key;
    var value = base;
    for (final entry in params.entries) {
      value = value.replaceAll('{${entry.key}}', entry.value);
    }
    return value;
  }

  String get appName => 'AgroConnect';
  String get tagline => text('tagline');
  String get phaseLabel => text('phaseLabel');
  String get heroTitle => text('heroTitle');
  String get heroBody => text('heroBody');
  String get checklistTitle => text('checklistTitle');
  String get checkDatabase => text('checkDatabase');
  String get checkStorage => text('checkStorage');
  String get checkRoles => text('checkRoles');
  String get checkApp => text('checkApp');
  String get statusTitle => text('statusTitle');
  String get statusConnected => text('statusConnected');
  String get statusConnectedBody => text('statusConnectedBody');
  String get statusChecking => text('statusChecking');
  String get statusNotConfigured => text('statusNotConfigured');
  String get statusNotConfiguredBody => text('statusNotConfiguredBody');
  String get statusFailed => text('statusFailed');
  String get statusFailedBody => text('statusFailedBody');
  String get retry => text('retry');
  String get languageLabel => text('languageLabel');
  String get english => text('english');
  String get tamil => text('tamil');
  String get footer => text('footer');
  String get setupDocs => text('setupDocs');
  String schemaVersion(String version) =>
      text('schemaVersion', params: {'version': version});
}

const Map<String, Map<String, String>> _strings = {
  'en': {
    'tagline': 'Farm Fresh. Direct to You.',
    'phaseLabel': 'Phase 1 of 12',
    'heroTitle': 'A direct link between Tamil Nadu farms and your kitchen.',
    'heroBody': 'Farmers list fresh produce. Customers order directly. One simple marketplace with fair prices and fewer middlemen.',
    'checklistTitle': 'Phase 1 foundation',
    'checkDatabase': '26 PostgreSQL tables with row level security',
    'checkStorage': 'Public product images and private farmer documents',
    'checkRoles': 'Customer, farmer, delivery partner, and admin access rules',
    'checkApp': 'Responsive Flutter shell for Android, iOS, and web',
    'statusTitle': 'Backend status',
    'statusConnected': 'Connected to Supabase',
    'statusConnectedBody': 'The database responded to the health check. Login and marketplace screens arrive in the next phases.',
    'statusChecking': 'Checking the database connection...',
    'statusNotConfigured': 'Supabase is not configured',
    'statusNotConfiguredBody': 'Add SUPABASE_URL and SUPABASE_ANON_KEY to config/dev.json, then start the app with --dart-define-from-file=config/dev.json.',
    'statusFailed': 'Backend connection failed',
    'statusFailedBody':
        'Check the Supabase URL and anon key, then restart the app.',
    'retry': 'Check connection again',
    'languageLabel': 'Language',
    'english': 'English',
    'tamil': 'தமிழ்',
    'footer': 'Built for farmers and customers across Tamil Nadu.',
    'setupDocs': 'Setup steps: README.md and docs/SETUP.md',
    'schemaVersion': 'Schema version {version}',
    'unit.kg': 'kg',
    'unit.g500': '500 g',
    'unit.gram': 'gram',
    'unit.piece': 'piece',
    'unit.dozen': 'dozen',
    'unit.bundle': 'bundle',
    'unit.bag': 'bag',
    'unit.litre': 'litre',
    'role.customer': 'Customer',
    'role.farmer': 'Farmer',
    'role.delivery_partner': 'Delivery partner',
    'role.admin': 'Admin',
    'status.placed': 'Placed',
    'status.pending': 'Pending',
    'status.accepted': 'Accepted',
    'status.rejected': 'Rejected',
    'status.preparing': 'Preparing',
    'status.ready_for_pickup': 'Ready for pickup',
    'status.ready_for_delivery': 'Ready for delivery',
    'status.out_for_delivery': 'Out for delivery',
    'status.delivered': 'Delivered',
    'status.completed': 'Completed',
    'status.cancelled': 'Cancelled',
    'status.partially_cancelled': 'Partly cancelled',
    'status.failed': 'Failed',
    'status.processing': 'Processing',
    'status.awaiting_assignment': 'Awaiting assignment',
    'status.assigned': 'Assigned',
    'status.picked_up': 'Picked up',
    'status.paid': 'Paid',
    'status.refunded': 'Refunded',
    'status.partially_refunded': 'Partly refunded',
    'status.requested': 'Requested',
    'status.open': 'Open',
    'status.in_progress': 'In progress',
    'status.resolved': 'Resolved',
    'status.closed': 'Closed',
    'status.approved': 'Approved',
    'status.active': 'Active',
    'ticket.general': 'General',
    'ticket.order': 'Order',
    'ticket.payment': 'Payment',
    'ticket.delivery': 'Delivery',
    'ticket.account': 'Account',
  },
  'ta': {
    'tagline': 'பண்ணையிலிருந்து நேரடியாக உங்களுக்கு.',
    'phaseLabel': '12 இல் கட்டம் 1',
    'heroTitle':
        'தமிழ்நாட்டு பண்ணைகளுக்கும் உங்கள் சமையலறைக்கும் நேரடி இணைப்பு.',
    'heroBody': 'விவசாயிகள் புதிய விளைபொருட்களை பட்டியலிடலாம். வாடிக்கையாளர்கள் நேரடியாக ஆர்டர் செய்யலாம். நியாயமான விலை, குறைந்த இடைத்தரகர்கள் கொண்ட எளிய சந்தை.',
    'checklistTitle': 'கட்டம் 1 அடித்தளம்',
    'checkDatabase': '26 PostgreSQL அட்டவணைகள், வரிசை அளவிலான பாதுகாப்புடன்',
    'checkStorage': 'பொது பொருள் படங்கள் மற்றும் தனிப்பட்ட விவசாயி ஆவணங்கள்',
    'checkRoles': 'வாடிக்கையாளர், விவசாயி, விநியோகப் பங்காளர் மற்றும் நிர்வாகர் அணுகல் விதிகள்',
    'checkApp': 'Android, iOS மற்றும் இணையத்திற்கான தகவமைப்பு Flutter அமைப்பு',
    'statusTitle': 'பின்புல நிலை',
    'statusConnected': 'Supabase உடன் இணைக்கப்பட்டது',
    'statusConnectedBody': 'தரவுத்தளம் சரியாக பதிலளித்தது. உள்நுழைவு மற்றும் சந்தைத் திரைகள் அடுத்த கட்டங்களில் வரும்.',
    'statusChecking': 'தரவுத்தள இணைப்பை சரிபார்க்கிறது...',
    'statusNotConfigured': 'Supabase இன்னும் அமைக்கப்படவில்லை',
    'statusNotConfiguredBody': 'config/dev.json கோப்பில் SUPABASE_URL மற்றும் SUPABASE_ANON_KEY சேர்க்கவும். பிறகு --dart-define-from-file=config/dev.json உடன் செயலியை தொடங்கவும்.',
    'statusFailed': 'பின்புல இணைப்பு தோல்வியடைந்தது',
    'statusFailedBody': 'Supabase URL மற்றும் anon key ஐ சரிபார்த்து, செயலியை மீண்டும் தொடங்கவும்.',
    'retry': 'இணைப்பை மீண்டும் சரிபார்',
    'languageLabel': 'மொழி',
    'english': 'English',
    'tamil': 'தமிழ்',
    'footer': 'தமிழ்நாட்டு விவசாயிகள் மற்றும் வாடிக்கையாளர்களுக்காக உருவாக்கப்பட்டது.',
    'setupDocs': 'அமைப்பு வழிமுறைகள்: README.md மற்றும் docs/SETUP.md',
    'schemaVersion': 'திட்ட அமைப்பு பதிப்பு {version}',
    'unit.kg': 'கிலோ',
    'unit.g500': '500 கிராம்',
    'unit.gram': 'கிராம்',
    'unit.piece': 'எண்ணிக்கை',
    'unit.dozen': 'டஜன்',
    'unit.bundle': 'கட்டு',
    'unit.bag': 'மூட்டை',
    'unit.litre': 'லிட்டர்',
    'role.customer': 'வாடிக்கையாளர்',
    'role.farmer': 'விவசாயி',
    'role.delivery_partner': 'விநியோகப் பங்காளர்',
    'role.admin': 'நிர்வாகர்',
    'status.placed': 'பதிவு செய்யப்பட்டது',
    'status.pending': 'காத்திருக்கிறது',
    'status.accepted': 'ஏற்கப்பட்டது',
    'status.rejected': 'நிராகரிக்கப்பட்டது',
    'status.preparing': 'தயாராகிறது',
    'status.ready_for_pickup': 'எடுத்துச் செல்லத் தயார்',
    'status.ready_for_delivery': 'விநியோகத்திற்குத் தயார்',
    'status.out_for_delivery': 'விநியோகத்தில் உள்ளது',
    'status.delivered': 'வழங்கப்பட்டது',
    'status.completed': 'நிறைவு',
    'status.cancelled': 'ரத்து',
    'status.failed': 'தோல்வி',
    'status.awaiting_assignment': 'ஒதுக்கீட்டுக்குக் காத்திருக்கிறது',
    'status.assigned': 'ஒதுக்கப்பட்டது',
    'status.picked_up': 'எடுக்கப்பட்டது',
    'status.paid': 'செலுத்தப்பட்டது',
    'status.open': 'திறந்துள்ளது',
    'status.in_progress': 'செயல்பாட்டில்',
    'status.resolved': 'தீர்க்கப்பட்டது',
    'status.closed': 'மூடப்பட்டது',
    'status.approved': 'அனுமதிக்கப்பட்டது',
    'status.active': 'செயலில்',
  },
};

/// UI phrase translations. The key is the English phrase used in the app.
/// Tamil text is natural Tamil, not word-by-word transliteration.
const Map<String, String> _taPhrases = <String, String>{};

extension AppL10n on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);

  String tr(String key, {Map<String, String> params = const {}}) =>
      AppLocalizations.of(this).text(key, params: params);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => AppLocalizations.supportedLocales.any(
    (supported) => supported.languageCode == locale.languageCode,
  );

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(AppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
