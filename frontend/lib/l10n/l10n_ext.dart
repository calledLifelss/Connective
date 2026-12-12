import 'package:flutter/widgets.dart';

import 'app_localizations.dart';
import 'app_localizations_en.dart';

/// Null-safe localization access: production MaterialApps always
/// install the delegates, but widget tests pump screens bare —
/// fall back to English instead of crashing on a null check.
extension L10nX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this) ?? AppLocalizationsEn();
}
