import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final languageProvider = StateNotifierProvider<LanguageNotifier, Locale>((ref) {
  return LanguageNotifier();
});

class LanguageNotifier extends StateNotifier<Locale> {
  LanguageNotifier() : super(const Locale('en')) {
    _loadLanguage();
  }

  static const String _prefKey = 'selected_language';

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final langCode = prefs.getString(_prefKey) ?? 'en';
    state = Locale(langCode);
  }

  Future<void> setLanguage(String langCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, langCode);
    state = Locale(langCode);
  }

  bool get isFilipino => state.languageCode == 'tl';
}

class L10n {
  static String translate(BuildContext context, {required String en, required String tl}) {
    final locale = Localizations.localeOf(context);
    return locale.languageCode == 'tl' ? tl : en;
  }

  // Common translations
  static String settings(BuildContext context) => translate(context, en: 'Settings', tl: 'Mga Setting');
  static String language(BuildContext context) => translate(context, en: 'Language', tl: 'Wika');
  static String distance(BuildContext context, String dist) => translate(context, 
    en: 'Your partner is $dist away', 
    tl: 'Ang iyong partner ay $dist ang layo'
  );
  static String secureTransaction(BuildContext context) => translate(context, en: 'Secure Transaction', tl: 'Ligtas na Transaksyon');
  static String enableLocation(BuildContext context) => translate(context, en: 'Enable Location', tl: 'I-on ang Lokasyon');
  static String reportUser(BuildContext context) => translate(context, en: 'Report this User', tl: 'I-ulat ang User na ito');
}
