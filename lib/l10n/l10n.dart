import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';

/// Picks a text when the language is known: for messages after a wait, when the
/// screen may be gone, and for texts that are chosen without a context.
typedef Localized = String Function(AppLocalizations l10n);

extension LocalizedContext on BuildContext {
  /// The texts in the language of the app. English outside of the app, in tests.
  AppLocalizations get l10n =>
      AppLocalizations.of(this) ?? lookupAppLocalizations(const Locale('en'));
}
