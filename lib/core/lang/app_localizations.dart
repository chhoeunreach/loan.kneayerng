import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class AppLocale {
  static const en = Locale('en');
  static const km = Locale('km');
}

class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations)!;

  static const _en = <String, String>{
    'appName': 'KNEAYERNG LOAN',
    'staffLogin': 'Staff Login',
    'customerLogin': 'Customer Login',
    'selectLoginType': 'Select Login Type',
    'emailOrUsername': 'Email / Username',
    'phoneOrId': 'Phone / Customer ID',
    'password': 'Password',
    'login': 'Login',
    'logout': 'Logout',
  };

  static const _km = <String, String>{
    'appName': 'គ្នាយើង ឥណទាន',
    'staffLogin': 'ចូល Staff',
    'customerLogin': 'ចូល អតិថិជន',
    'selectLoginType': 'ជ្រើសរើសប្រភេទចូល',
    'emailOrUsername': 'អ៊ីមែល / ឈ្មោះអ្នកប្រើ',
    'phoneOrId': 'លេខទូរស័ព្ទ / លេខអតិថិជន',
    'password': 'ពាក្យសម្ងាត់',
    'login': 'ចូល',
    'logout': 'ចាកចេញ',
  };

  String t(String key) {
    final map = switch (locale.languageCode) { 'km' => _km, _ => _en };
    return map[key] ?? key;
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'en' || locale.languageCode == 'km';

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(AppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
