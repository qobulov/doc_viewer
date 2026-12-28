import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_uz.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
    Locale('uz'),
  ];

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get themeDay;

  /// No description provided for @themeNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get themeNight;

  /// No description provided for @asOnDevice.
  ///
  /// In en, this message translates to:
  /// **'As on the device'**
  String get asOnDevice;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @move.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get move;

  /// No description provided for @newFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolder;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @cannotCreateFolder.
  ///
  /// In en, this message translates to:
  /// **'Cannot create the folder'**
  String get cannotCreateFolder;

  /// No description provided for @notReplaced.
  ///
  /// In en, this message translates to:
  /// **'Not replaced: the original is as it was, your edited copy is in Recent files'**
  String get notReplaced;

  /// No description provided for @originalIsNewer.
  ///
  /// In en, this message translates to:
  /// **'The original has changed'**
  String get originalIsNewer;

  /// No description provided for @originalIsNewerDetail.
  ///
  /// In en, this message translates to:
  /// **'It was changed after you opened it here. Replacing it deletes those changes.'**
  String get originalIsNewerDetail;

  /// No description provided for @replaceAnyway.
  ///
  /// In en, this message translates to:
  /// **'Replace anyway'**
  String get replaceAnyway;

  /// No description provided for @unpackAll.
  ///
  /// In en, this message translates to:
  /// **'Unpack all'**
  String get unpackAll;

  /// No description provided for @contents.
  ///
  /// In en, this message translates to:
  /// **'Contents'**
  String get contents;

  /// No description provided for @fileEmpty.
  ///
  /// In en, this message translates to:
  /// **'The file is empty'**
  String get fileEmpty;

  /// No description provided for @fileEmptyDetail.
  ///
  /// In en, this message translates to:
  /// **'It has 0 bytes. Maybe the download did not finish.'**
  String get fileEmptyDetail;

  /// No description provided for @onlyStartShown.
  ///
  /// In en, this message translates to:
  /// **'The file is large: only the first 20 MB are shown.'**
  String get onlyStartShown;

  /// No description provided for @pdfSigned.
  ///
  /// In en, this message translates to:
  /// **'This PDF has an electronic signature, which a change makes invalid. Only a copy can be saved.'**
  String get pdfSigned;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @notDone.
  ///
  /// In en, this message translates to:
  /// **'Not done'**
  String get notDone;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @wrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password'**
  String get wrongPassword;

  /// No description provided for @enterPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter the password'**
  String get enterPassword;

  /// No description provided for @maybeDamaged.
  ///
  /// In en, this message translates to:
  /// **'It may be damaged.'**
  String get maybeDamaged;

  /// No description provided for @protectedWithPassword.
  ///
  /// In en, this message translates to:
  /// **'It is protected with a password.'**
  String get protectedWithPassword;

  /// No description provided for @fileProtected.
  ///
  /// In en, this message translates to:
  /// **'This file is protected'**
  String get fileProtected;

  /// No description provided for @cannotOpenFile.
  ///
  /// In en, this message translates to:
  /// **'Cannot open this file'**
  String get cannotOpenFile;

  /// No description provided for @cannotShareFile.
  ///
  /// In en, this message translates to:
  /// **'Cannot share this file'**
  String get cannotShareFile;

  /// No description provided for @cannotShareFiles.
  ///
  /// In en, this message translates to:
  /// **'Cannot share these files'**
  String get cannotShareFiles;

  /// No description provided for @cannotSaveFile.
  ///
  /// In en, this message translates to:
  /// **'Cannot save this file'**
  String get cannotSaveFile;

  /// No description provided for @saveToPhone.
  ///
  /// In en, this message translates to:
  /// **'Save to phone'**
  String get saveToPhone;

  /// No description provided for @archiveProtected.
  ///
  /// In en, this message translates to:
  /// **'This archive is protected'**
  String get archiveProtected;

  /// No description provided for @archiveEmpty.
  ///
  /// In en, this message translates to:
  /// **'This archive is empty'**
  String get archiveEmpty;

  /// No description provided for @cannotOpenArchive.
  ///
  /// In en, this message translates to:
  /// **'Cannot open this archive'**
  String get cannotOpenArchive;

  /// No description provided for @cannotUnpack.
  ///
  /// In en, this message translates to:
  /// **'Cannot unpack this file'**
  String get cannotUnpack;

  /// No description provided for @smallerText.
  ///
  /// In en, this message translates to:
  /// **'Smaller text'**
  String get smallerText;

  /// No description provided for @largerText.
  ///
  /// In en, this message translates to:
  /// **'Larger text'**
  String get largerText;

  /// No description provided for @cannotOpenBook.
  ///
  /// In en, this message translates to:
  /// **'Cannot open this book'**
  String get cannotOpenBook;

  /// No description provided for @bookMaybeProtected.
  ///
  /// In en, this message translates to:
  /// **'It may be damaged or protected by the shop.'**
  String get bookMaybeProtected;

  /// No description provided for @previousChapter.
  ///
  /// In en, this message translates to:
  /// **'Previous chapter'**
  String get previousChapter;

  /// No description provided for @nextChapter.
  ///
  /// In en, this message translates to:
  /// **'Next chapter'**
  String get nextChapter;

  /// No description provided for @unknownProtection.
  ///
  /// In en, this message translates to:
  /// **'It is protected in a way that the app does not know.'**
  String get unknownProtection;

  /// No description provided for @certificateProtected.
  ///
  /// In en, this message translates to:
  /// **'This certificate is protected'**
  String get certificateProtected;

  /// No description provided for @needsPassword.
  ///
  /// In en, this message translates to:
  /// **'It needs a password.'**
  String get needsPassword;

  /// No description provided for @cannotOpenCertificate.
  ///
  /// In en, this message translates to:
  /// **'Cannot open this certificate'**
  String get cannotOpenCertificate;

  /// No description provided for @noCertificate.
  ///
  /// In en, this message translates to:
  /// **'There is no certificate in this file'**
  String get noCertificate;

  /// No description provided for @hasPrivateKey.
  ///
  /// In en, this message translates to:
  /// **'There is a private key in this file'**
  String get hasPrivateKey;

  /// No description provided for @keyWarning.
  ///
  /// In en, this message translates to:
  /// **'It can sign for the owner. Do not send this file to others.'**
  String get keyWarning;

  /// No description provided for @certificate.
  ///
  /// In en, this message translates to:
  /// **'Certificate'**
  String get certificate;

  /// No description provided for @certificateNumber.
  ///
  /// In en, this message translates to:
  /// **'Certificate number'**
  String get certificateNumber;

  /// No description provided for @issuedBy.
  ///
  /// In en, this message translates to:
  /// **'Issued by'**
  String get issuedBy;

  /// No description provided for @expired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get expired;

  /// No description provided for @notValidYet.
  ///
  /// In en, this message translates to:
  /// **'Not valid yet'**
  String get notValidYet;

  /// No description provided for @personName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get personName;

  /// No description provided for @personSurname.
  ///
  /// In en, this message translates to:
  /// **'Surname'**
  String get personSurname;

  /// No description provided for @personGivenName.
  ///
  /// In en, this message translates to:
  /// **'Given name'**
  String get personGivenName;

  /// No description provided for @personSerial.
  ///
  /// In en, this message translates to:
  /// **'Serial number'**
  String get personSerial;

  /// No description provided for @personCountry.
  ///
  /// In en, this message translates to:
  /// **'Country'**
  String get personCountry;

  /// No description provided for @personCity.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get personCity;

  /// No description provided for @personRegion.
  ///
  /// In en, this message translates to:
  /// **'Region'**
  String get personRegion;

  /// No description provided for @personAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get personAddress;

  /// No description provided for @personOrganization.
  ///
  /// In en, this message translates to:
  /// **'Organization'**
  String get personOrganization;

  /// No description provided for @personDepartment.
  ///
  /// In en, this message translates to:
  /// **'Department'**
  String get personDepartment;

  /// No description provided for @personPosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get personPosition;

  /// No description provided for @personActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get personActivity;

  /// No description provided for @personEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get personEmail;

  /// No description provided for @personInn.
  ///
  /// In en, this message translates to:
  /// **'User ID (INN)'**
  String get personInn;

  /// No description provided for @personDomain.
  ///
  /// In en, this message translates to:
  /// **'Domain'**
  String get personDomain;

  /// No description provided for @organizationInn.
  ///
  /// In en, this message translates to:
  /// **'Organization INN'**
  String get organizationInn;

  /// No description provided for @nextRight.
  ///
  /// In en, this message translates to:
  /// **'Next to the right'**
  String get nextRight;

  /// No description provided for @nextBelow.
  ///
  /// In en, this message translates to:
  /// **'Next below'**
  String get nextBelow;

  /// No description provided for @letters.
  ///
  /// In en, this message translates to:
  /// **'Letters'**
  String get letters;

  /// No description provided for @shareCopy.
  ///
  /// In en, this message translates to:
  /// **'Share a copy'**
  String get shareCopy;

  /// No description provided for @shareCopyDetail.
  ///
  /// In en, this message translates to:
  /// **'Send it to Telegram or another app'**
  String get shareCopyDetail;

  /// No description provided for @saveCopy.
  ///
  /// In en, this message translates to:
  /// **'Save a copy to the phone'**
  String get saveCopy;

  /// No description provided for @saveCopyDetail.
  ///
  /// In en, this message translates to:
  /// **'Choose the folder and the name'**
  String get saveCopyDetail;

  /// No description provided for @replaceOriginal.
  ///
  /// In en, this message translates to:
  /// **'Replace the original'**
  String get replaceOriginal;

  /// No description provided for @replaceOriginalDetail.
  ///
  /// In en, this message translates to:
  /// **'The old version is gone for good'**
  String get replaceOriginalDetail;

  /// No description provided for @discardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard the changes?'**
  String get discardTitle;

  /// No description provided for @discardDetail.
  ///
  /// In en, this message translates to:
  /// **'They are not saved yet.'**
  String get discardDetail;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @keepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get keepEditing;

  /// No description provided for @cannotSaveChanges.
  ///
  /// In en, this message translates to:
  /// **'Cannot save the changes'**
  String get cannotSaveChanges;

  /// No description provided for @copyInRecent.
  ///
  /// In en, this message translates to:
  /// **'The copy is in Recent files'**
  String get copyInRecent;

  /// No description provided for @originalReplaced.
  ///
  /// In en, this message translates to:
  /// **'The original is replaced'**
  String get originalReplaced;

  /// No description provided for @favorite.
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get favorite;

  /// No description provided for @addFavorite.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get addFavorite;

  /// No description provided for @removeFavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get removeFavorite;

  /// No description provided for @cannotChangeFavorites.
  ///
  /// In en, this message translates to:
  /// **'Cannot change the favorites'**
  String get cannotChangeFavorites;

  /// No description provided for @deleteFolderWarning.
  ///
  /// In en, this message translates to:
  /// **'Everything inside the folder is deleted too. This cannot be undone.'**
  String get deleteFolderWarning;

  /// No description provided for @deleteWarning.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get deleteWarning;

  /// No description provided for @sortName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortName;

  /// No description provided for @sortDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get sortDate;

  /// No description provided for @sortSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get sortSize;

  /// No description provided for @sortType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get sortType;

  /// No description provided for @enterName.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get enterName;

  /// No description provided for @nameHasBadSigns.
  ///
  /// In en, this message translates to:
  /// **'A name cannot contain / \\ : * ? \" < > |'**
  String get nameHasBadSigns;

  /// No description provided for @nameTaken.
  ///
  /// In en, this message translates to:
  /// **'This name is already used here'**
  String get nameTaken;

  /// No description provided for @showAsList.
  ///
  /// In en, this message translates to:
  /// **'Show as list'**
  String get showAsList;

  /// No description provided for @showAsGrid.
  ///
  /// In en, this message translates to:
  /// **'Show as grid'**
  String get showAsGrid;

  /// No description provided for @sort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sort;

  /// No description provided for @clearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get clearSelection;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @preparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing'**
  String get preparing;

  /// No description provided for @pasteHere.
  ///
  /// In en, this message translates to:
  /// **'Paste here'**
  String get pasteHere;

  /// No description provided for @cannotReadFolder.
  ///
  /// In en, this message translates to:
  /// **'Cannot read this folder'**
  String get cannotReadFolder;

  /// No description provided for @cannotReadFolderDetail.
  ///
  /// In en, this message translates to:
  /// **'It may have been moved or deleted. Pull down to try again, or add the folder again on the home screen.'**
  String get cannotReadFolderDetail;

  /// No description provided for @folderEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get folderEmpty;

  /// No description provided for @nothingFound.
  ///
  /// In en, this message translates to:
  /// **'Nothing found'**
  String get nothingFound;

  /// No description provided for @cannotOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Cannot open the settings'**
  String get cannotOpenSettings;

  /// No description provided for @cannotReadRecent.
  ///
  /// In en, this message translates to:
  /// **'Cannot read the recent files'**
  String get cannotReadRecent;

  /// No description provided for @fileOptions.
  ///
  /// In en, this message translates to:
  /// **'File options'**
  String get fileOptions;

  /// No description provided for @folderOptions.
  ///
  /// In en, this message translates to:
  /// **'Folder options'**
  String get folderOptions;

  /// No description provided for @removeFromRecent.
  ///
  /// In en, this message translates to:
  /// **'Remove from recent'**
  String get removeFromRecent;

  /// No description provided for @removeFromList.
  ///
  /// In en, this message translates to:
  /// **'Remove from this list'**
  String get removeFromList;

  /// No description provided for @myFiles.
  ///
  /// In en, this message translates to:
  /// **'My Files'**
  String get myFiles;

  /// No description provided for @openFile.
  ///
  /// In en, this message translates to:
  /// **'Open file'**
  String get openFile;

  /// No description provided for @continueTitle.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueTitle;

  /// No description provided for @favorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favorites;

  /// No description provided for @folders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get folders;

  /// No description provided for @recentFiles.
  ///
  /// In en, this message translates to:
  /// **'Recent files'**
  String get recentFiles;

  /// No description provided for @chooseFolderHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder to browse. The app does not see the others.'**
  String get chooseFolderHint;

  /// No description provided for @showAllFiles.
  ///
  /// In en, this message translates to:
  /// **'Show all files on this device'**
  String get showAllFiles;

  /// No description provided for @showAllFilesDetail.
  ///
  /// In en, this message translates to:
  /// **'Turn on \"Allow access to manage all files\" on the next page. The app has no internet access, so nothing leaves the device.'**
  String get showAllFilesDetail;

  /// No description provided for @addFolder.
  ///
  /// In en, this message translates to:
  /// **'Add folder'**
  String get addFolder;

  /// No description provided for @recentEmpty.
  ///
  /// In en, this message translates to:
  /// **'Files you open appear here'**
  String get recentEmpty;

  /// No description provided for @categoryBooks.
  ///
  /// In en, this message translates to:
  /// **'Books'**
  String get categoryBooks;

  /// No description provided for @categoryImages.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get categoryImages;

  /// No description provided for @categoryVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get categoryVideo;

  /// No description provided for @categoryAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get categoryAudio;

  /// No description provided for @categoryText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get categoryText;

  /// No description provided for @categoryCode.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get categoryCode;

  /// No description provided for @categoryArchives.
  ///
  /// In en, this message translates to:
  /// **'Archives'**
  String get categoryArchives;

  /// No description provided for @categoryFonts.
  ///
  /// In en, this message translates to:
  /// **'Fonts'**
  String get categoryFonts;

  /// No description provided for @categoryCertificates.
  ///
  /// In en, this message translates to:
  /// **'Certificates'**
  String get categoryCertificates;

  /// No description provided for @categoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get categoryOther;

  /// No description provided for @cannotPlay.
  ///
  /// In en, this message translates to:
  /// **'Cannot play this file'**
  String get cannotPlay;

  /// No description provided for @cannotPlayDetail.
  ///
  /// In en, this message translates to:
  /// **'This device does not know the format, or the file is damaged.'**
  String get cannotPlayDetail;

  /// No description provided for @tenBack.
  ///
  /// In en, this message translates to:
  /// **'10 seconds back'**
  String get tenBack;

  /// No description provided for @tenOn.
  ///
  /// In en, this message translates to:
  /// **'10 seconds on'**
  String get tenOn;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @speed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speed;

  /// No description provided for @picture.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get picture;

  /// No description provided for @chart.
  ///
  /// In en, this message translates to:
  /// **'Chart'**
  String get chart;

  /// No description provided for @officeMaybeProtected.
  ///
  /// In en, this message translates to:
  /// **'It may be damaged or protected with a password.'**
  String get officeMaybeProtected;

  /// No description provided for @officeUnknownProtection.
  ///
  /// In en, this message translates to:
  /// **'It is damaged or protected in an unknown way.'**
  String get officeUnknownProtection;

  /// No description provided for @documentProtected.
  ///
  /// In en, this message translates to:
  /// **'This document is protected'**
  String get documentProtected;

  /// No description provided for @arrayFormula.
  ///
  /// In en, this message translates to:
  /// **'This array formula can only be changed in Excel'**
  String get arrayFormula;

  /// No description provided for @signatureMove.
  ///
  /// In en, this message translates to:
  /// **'Signature, drag to move'**
  String get signatureMove;

  /// No description provided for @signatureRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove signature'**
  String get signatureRemove;

  /// No description provided for @signatureNew.
  ///
  /// In en, this message translates to:
  /// **'Draw a new signature'**
  String get signatureNew;

  /// No description provided for @dragResize.
  ///
  /// In en, this message translates to:
  /// **'Drag to resize'**
  String get dragResize;

  /// No description provided for @marker.
  ///
  /// In en, this message translates to:
  /// **'Marker'**
  String get marker;

  /// No description provided for @pen.
  ///
  /// In en, this message translates to:
  /// **'Pen'**
  String get pen;

  /// No description provided for @sign.
  ///
  /// In en, this message translates to:
  /// **'Sign'**
  String get sign;

  /// No description provided for @yourSignature.
  ///
  /// In en, this message translates to:
  /// **'Your signature'**
  String get yourSignature;

  /// No description provided for @signatureHint.
  ///
  /// In en, this message translates to:
  /// **'Sign with your finger. The signature stays on this phone.'**
  String get signatureHint;

  /// No description provided for @unknownFile.
  ///
  /// In en, this message translates to:
  /// **'A file of an unknown type'**
  String get unknownFile;

  /// No description provided for @showsBytes.
  ///
  /// In en, this message translates to:
  /// **'The app has no page for this type, so it shows the bytes.'**
  String get showsBytes;

  /// No description provided for @cannotShowFont.
  ///
  /// In en, this message translates to:
  /// **'Cannot show this font'**
  String get cannotShowFont;

  /// No description provided for @cannotShowImage.
  ///
  /// In en, this message translates to:
  /// **'Cannot display this image'**
  String get cannotShowImage;

  /// No description provided for @goToPage.
  ///
  /// In en, this message translates to:
  /// **'Go to page'**
  String get goToPage;

  /// No description provided for @go.
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get go;

  /// No description provided for @pdfProtected.
  ///
  /// In en, this message translates to:
  /// **'This PDF is protected'**
  String get pdfProtected;

  /// No description provided for @pdfWouldBreak.
  ///
  /// In en, this message translates to:
  /// **'This page would be damaged, so it stays as it was'**
  String get pdfWouldBreak;

  /// No description provided for @pdfTextInPicture.
  ///
  /// In en, this message translates to:
  /// **'This text is part of a picture and cannot be changed'**
  String get pdfTextInPicture;

  /// No description provided for @pdfPageIsPicture.
  ///
  /// In en, this message translates to:
  /// **'This page is a picture without text'**
  String get pdfPageIsPicture;

  /// No description provided for @pdfTextUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The text of this page cannot be read'**
  String get pdfTextUnreadable;

  /// No description provided for @pdfChangesForbidden.
  ///
  /// In en, this message translates to:
  /// **'The author does not allow changes to this PDF'**
  String get pdfChangesForbidden;

  /// No description provided for @changeText.
  ///
  /// In en, this message translates to:
  /// **'Change text'**
  String get changeText;

  /// No description provided for @markAndSign.
  ///
  /// In en, this message translates to:
  /// **'Mark and sign'**
  String get markAndSign;

  /// No description provided for @normalColors.
  ///
  /// In en, this message translates to:
  /// **'Normal colors'**
  String get normalColors;

  /// No description provided for @darkPages.
  ///
  /// In en, this message translates to:
  /// **'Dark pages'**
  String get darkPages;

  /// No description provided for @twoFingersHint.
  ///
  /// In en, this message translates to:
  /// **'Two fingers move the page'**
  String get twoFingersHint;

  /// No description provided for @tapLineHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a line to change it'**
  String get tapLineHint;

  /// No description provided for @typeInTextHint.
  ///
  /// In en, this message translates to:
  /// **'Type in the text'**
  String get typeInTextHint;

  /// No description provided for @tapCellHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a cell to change it'**
  String get tapCellHint;

  /// No description provided for @tapTextHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a text to change it'**
  String get tapTextHint;

  /// No description provided for @cannotOpenPdf.
  ///
  /// In en, this message translates to:
  /// **'Cannot open this PDF'**
  String get cannotOpenPdf;

  /// No description provided for @lossyCharacters.
  ///
  /// In en, this message translates to:
  /// **'This file has characters that cannot be saved again'**
  String get lossyCharacters;

  /// No description provided for @showCode.
  ///
  /// In en, this message translates to:
  /// **'Show the code'**
  String get showCode;

  /// No description provided for @showPage.
  ///
  /// In en, this message translates to:
  /// **'Show the page'**
  String get showPage;

  /// No description provided for @tapPageHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the page to see the buttons'**
  String get tapPageHint;

  /// No description provided for @fullScreen.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get fullScreen;

  /// No description provided for @leaveFullScreen.
  ///
  /// In en, this message translates to:
  /// **'Leave full screen'**
  String get leaveFullScreen;

  /// No description provided for @tapFileHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a file to see it here'**
  String get tapFileHint;

  /// No description provided for @closeSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get closeSearch;

  /// No description provided for @previousMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get previousMatch;

  /// No description provided for @nextMatch.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get nextMatch;

  /// No description provided for @greetingNewYear.
  ///
  /// In en, this message translates to:
  /// **'Happy New Year!'**
  String get greetingNewYear;

  /// No description provided for @greetingDefenders.
  ///
  /// In en, this message translates to:
  /// **'Happy Defenders of the Homeland Day!'**
  String get greetingDefenders;

  /// No description provided for @greetingWomen.
  ///
  /// In en, this message translates to:
  /// **'Happy Women’s Day!'**
  String get greetingWomen;

  /// No description provided for @greetingNavruz.
  ///
  /// In en, this message translates to:
  /// **'Happy Navruz!'**
  String get greetingNavruz;

  /// No description provided for @greetingMemory.
  ///
  /// In en, this message translates to:
  /// **'Day of Memory and Honor'**
  String get greetingMemory;

  /// No description provided for @greetingIndependence.
  ///
  /// In en, this message translates to:
  /// **'Happy Independence Day!'**
  String get greetingIndependence;

  /// No description provided for @greetingTeachers.
  ///
  /// In en, this message translates to:
  /// **'Happy Teachers’ Day!'**
  String get greetingTeachers;

  /// No description provided for @greetingConstitution.
  ///
  /// In en, this message translates to:
  /// **'Happy Constitution Day!'**
  String get greetingConstitution;

  /// No description provided for @greetingRamadan.
  ///
  /// In en, this message translates to:
  /// **'Happy Eid al-Fitr!'**
  String get greetingRamadan;

  /// No description provided for @greetingKurban.
  ///
  /// In en, this message translates to:
  /// **'Happy Eid al-Adha!'**
  String get greetingKurban;

  /// No description provided for @splashBy.
  ///
  /// In en, this message translates to:
  /// **'by'**
  String get splashBy;

  /// No description provided for @getText.
  ///
  /// In en, this message translates to:
  /// **'Get the text'**
  String get getText;

  /// No description provided for @foundText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get foundText;

  /// No description provided for @readingText.
  ///
  /// In en, this message translates to:
  /// **'Reading the text…'**
  String get readingText;

  /// No description provided for @noTextFound.
  ///
  /// In en, this message translates to:
  /// **'No text found'**
  String get noTextFound;

  /// No description provided for @noTextFoundDetail.
  ///
  /// In en, this message translates to:
  /// **'Try a sharper or closer picture.'**
  String get noTextFoundDetail;

  /// No description provided for @unsureText.
  ///
  /// In en, this message translates to:
  /// **'The picture is hard to read. Check the text.'**
  String get unsureText;

  /// No description provided for @textCopied.
  ///
  /// In en, this message translates to:
  /// **'Text copied'**
  String get textCopied;

  /// No description provided for @cannotReadText.
  ///
  /// In en, this message translates to:
  /// **'Cannot read the text'**
  String get cannotReadText;

  /// No description provided for @pdfCopyForbidden.
  ///
  /// In en, this message translates to:
  /// **'The author of this PDF does not allow copying'**
  String get pdfCopyForbidden;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @files.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get files;

  /// No description provided for @allFilesAccess.
  ///
  /// In en, this message translates to:
  /// **'Access to all files'**
  String get allFilesAccess;

  /// No description provided for @accessIsOn.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get accessIsOn;

  /// No description provided for @accessIsOff.
  ///
  /// In en, this message translates to:
  /// **'Not allowed. Tap to allow.'**
  String get accessIsOff;

  /// No description provided for @clearRecent.
  ///
  /// In en, this message translates to:
  /// **'Clear recent files'**
  String get clearRecent;

  /// No description provided for @recentIsEmpty.
  ///
  /// In en, this message translates to:
  /// **'The list is empty'**
  String get recentIsEmpty;

  /// No description provided for @clearRecentTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear recent files?'**
  String get clearRecentTitle;

  /// No description provided for @clearRecentDetail.
  ///
  /// In en, this message translates to:
  /// **'Your files on the device stay. Changed copies that you have not saved to the phone are deleted.'**
  String get clearRecentDetail;

  /// No description provided for @savedSignature.
  ///
  /// In en, this message translates to:
  /// **'Saved signature'**
  String get savedSignature;

  /// No description provided for @signatureNone.
  ///
  /// In en, this message translates to:
  /// **'None. It is kept when you sign a PDF.'**
  String get signatureNone;

  /// No description provided for @signatureDelete.
  ///
  /// In en, this message translates to:
  /// **'Tap to delete'**
  String get signatureDelete;

  /// No description provided for @deleteSignatureTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete the saved signature?'**
  String get deleteSignatureTitle;

  /// No description provided for @deleteSignatureDetail.
  ///
  /// In en, this message translates to:
  /// **'You draw a new one the next time you sign. Signed documents do not change.'**
  String get deleteSignatureDetail;

  /// No description provided for @aboutApp.
  ///
  /// In en, this message translates to:
  /// **'About the app'**
  String get aboutApp;

  /// No description provided for @worksOffline.
  ///
  /// In en, this message translates to:
  /// **'Works without the internet'**
  String get worksOffline;

  /// No description provided for @worksOfflineDetail.
  ///
  /// In en, this message translates to:
  /// **'Your files do not leave the device.'**
  String get worksOfflineDetail;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @author.
  ///
  /// In en, this message translates to:
  /// **'Author'**
  String get author;

  /// No description provided for @selectTextHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a word, or hold and drag'**
  String get selectTextHint;

  /// No description provided for @openAsText.
  ///
  /// In en, this message translates to:
  /// **'Open as text'**
  String get openAsText;

  /// No description provided for @fileCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 file} other{{count} files}}'**
  String fileCount(int count);

  /// No description provided for @itemCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 item} other{{count} items}}'**
  String itemCount(int count);

  /// No description provided for @deleteItems.
  ///
  /// In en, this message translates to:
  /// **'Delete {count} items?'**
  String deleteItems(int count);

  /// No description provided for @deleteNamed.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteNamed(String name);

  /// No description provided for @daysLeft.
  ///
  /// In en, this message translates to:
  /// **'Not expired, {count} days left'**
  String daysLeft(int count);

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// No description provided for @partNumber.
  ///
  /// In en, this message translates to:
  /// **'Part {number}'**
  String partNumber(int number);

  /// No description provided for @chapterNumber.
  ///
  /// In en, this message translates to:
  /// **'Chapter {number}'**
  String chapterNumber(int number);

  /// No description provided for @pageNumber.
  ///
  /// In en, this message translates to:
  /// **'Page {number}'**
  String pageNumber(int number);

  /// No description provided for @lineNumber.
  ///
  /// In en, this message translates to:
  /// **'Line {number}'**
  String lineNumber(int number);

  /// No description provided for @colorNumber.
  ///
  /// In en, this message translates to:
  /// **'Color {number}'**
  String colorNumber(int number);

  /// No description provided for @pageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {number} of {count}'**
  String pageOf(int number, int count);

  /// No description provided for @pageOfGo.
  ///
  /// In en, this message translates to:
  /// **'Page {number} of {count}, go to page'**
  String pageOfGo(int number, int count);

  /// No description provided for @slideOf.
  ///
  /// In en, this message translates to:
  /// **'Slide {number} of {count}'**
  String slideOf(int number, int count);

  /// No description provided for @opening.
  ///
  /// In en, this message translates to:
  /// **'Opening {name}'**
  String opening(String name);

  /// No description provided for @cannotOpenNamed.
  ///
  /// In en, this message translates to:
  /// **'Cannot open {name}'**
  String cannotOpenNamed(String name);

  /// No description provided for @renamingOf.
  ///
  /// In en, this message translates to:
  /// **'Renaming {number} of {count}'**
  String renamingOf(int number, int count);

  /// No description provided for @deletingOf.
  ///
  /// In en, this message translates to:
  /// **'Deleting {number} of {count}'**
  String deletingOf(int number, int count);

  /// No description provided for @copyingOf.
  ///
  /// In en, this message translates to:
  /// **'Copying {number} of {count}'**
  String copyingOf(int number, int count);

  /// No description provided for @renamingFailed.
  ///
  /// In en, this message translates to:
  /// **'Renaming failed: {names}'**
  String renamingFailed(String names);

  /// No description provided for @deletingFailed.
  ///
  /// In en, this message translates to:
  /// **'Deleting failed: {names}'**
  String deletingFailed(String names);

  /// No description provided for @movingOf.
  ///
  /// In en, this message translates to:
  /// **'Moving {number} of {count}'**
  String movingOf(int number, int count);

  /// No description provided for @movingFailed.
  ///
  /// In en, this message translates to:
  /// **'Moving failed: {names}'**
  String movingFailed(String names);

  /// No description provided for @unpackedTo.
  ///
  /// In en, this message translates to:
  /// **'Unpacked to {folder}'**
  String unpackedTo(String folder);

  /// No description provided for @copyingFailed.
  ///
  /// In en, this message translates to:
  /// **'Copying failed: {names}'**
  String copyingFailed(String names);

  /// No description provided for @cannotUpdateFolders.
  ///
  /// In en, this message translates to:
  /// **'Cannot update the folders: {error}'**
  String cannotUpdateFolders(String error);

  /// No description provided for @notFavoriteAnyMore.
  ///
  /// In en, this message translates to:
  /// **'{name} is not a favorite any more'**
  String notFavoriteAnyMore(String name);

  /// No description provided for @noRecentIn.
  ///
  /// In en, this message translates to:
  /// **'No recent files in {category}'**
  String noRecentIn(String category);

  /// No description provided for @fileOfType.
  ///
  /// In en, this message translates to:
  /// **'{type} file'**
  String fileOfType(String type);

  /// No description provided for @copiedLink.
  ///
  /// In en, this message translates to:
  /// **'Copied: {link}'**
  String copiedLink(String link);

  /// No description provided for @protectedNotYet.
  ///
  /// In en, this message translates to:
  /// **'RAR and 7Z with a password do not open on the iPhone yet'**
  String get protectedNotYet;

  /// No description provided for @protectedNotYetDetail.
  ///
  /// In en, this message translates to:
  /// **'A ZIP with a password opens.'**
  String get protectedNotYetDetail;

  /// No description provided for @turnFilm.
  ///
  /// In en, this message translates to:
  /// **'Turn'**
  String get turnFilm;

  /// No description provided for @speedCorrected.
  ///
  /// In en, this message translates to:
  /// **'The times in this film were wrong. It plays at the right speed now.'**
  String get speedCorrected;

  /// No description provided for @filmLightened.
  ///
  /// In en, this message translates to:
  /// **'This film is too heavy for this device, so it plays with fewer pictures a second.'**
  String get filmLightened;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru', 'uz'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
    case 'uz':
      return AppLocalizationsUz();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
