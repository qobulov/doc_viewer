// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get theme => 'Тема';

  @override
  String get themeDay => 'Светлая';

  @override
  String get themeNight => 'Тёмная';

  @override
  String get asOnDevice => 'Как на устройстве';

  @override
  String get language => 'Язык';

  @override
  String get cancel => 'Отмена';

  @override
  String get move => 'Переместить';

  @override
  String get newFolder => 'Новая папка';

  @override
  String get create => 'Создать';

  @override
  String get cannotCreateFolder => 'Не удалось создать папку';

  @override
  String get notReplaced =>
      'Не заменено: оригинал не изменился, ваша копия — в «Недавних файлах»';

  @override
  String get originalIsNewer => 'Оригинал изменился';

  @override
  String get originalIsNewerDetail =>
      'Его изменили после того, как вы открыли его здесь. При замене эти изменения пропадут.';

  @override
  String get replaceAnyway => 'Всё равно заменить';

  @override
  String get unpackAll => 'Распаковать всё';

  @override
  String get contents => 'Содержание';

  @override
  String get fileEmpty => 'Файл пуст';

  @override
  String get fileEmptyDetail =>
      'Его размер — 0 байт. Возможно, загрузка не завершилась.';

  @override
  String get onlyStartShown => 'Файл большой: показаны только первые 20 МБ.';

  @override
  String get pdfSigned =>
      'В этом PDF есть электронная подпись, изменение её нарушит. Сохранить можно только копию.';

  @override
  String get delete => 'Удалить';

  @override
  String get rename => 'Переименовать';

  @override
  String get share => 'Поделиться';

  @override
  String get copy => 'Копировать';

  @override
  String get save => 'Сохранить';

  @override
  String get done => 'Готово';

  @override
  String get notDone => 'Не выполнено';

  @override
  String get undo => 'Отменить';

  @override
  String get edit => 'Изменить';

  @override
  String get search => 'Поиск';

  @override
  String get close => 'Закрыть';

  @override
  String get more => 'Ещё';

  @override
  String get open => 'Открыть';

  @override
  String get clear => 'Очистить';

  @override
  String get saved => 'Сохранено';

  @override
  String get password => 'Пароль';

  @override
  String get wrongPassword => 'Неверный пароль';

  @override
  String get enterPassword => 'Ввести пароль';

  @override
  String get maybeDamaged => 'Возможно, файл повреждён.';

  @override
  String get protectedWithPassword => 'Он защищён паролем.';

  @override
  String get fileProtected => 'Файл защищён';

  @override
  String get cannotOpenFile => 'Не удалось открыть файл';

  @override
  String get cannotShareFile => 'Не удалось поделиться файлом';

  @override
  String get cannotShareFiles => 'Не удалось поделиться файлами';

  @override
  String get cannotSaveFile => 'Не удалось сохранить файл';

  @override
  String get saveToPhone => 'Сохранить на устройство';

  @override
  String get archiveProtected => 'Архив защищён';

  @override
  String get archiveEmpty => 'Архив пуст';

  @override
  String get cannotOpenArchive => 'Не удалось открыть архив';

  @override
  String get cannotUnpack => 'Не удалось распаковать файл';

  @override
  String get smallerText => 'Уменьшить текст';

  @override
  String get largerText => 'Увеличить текст';

  @override
  String get cannotOpenBook => 'Не удалось открыть книгу';

  @override
  String get bookMaybeProtected =>
      'Возможно, она повреждена или защищена магазином.';

  @override
  String get previousChapter => 'Предыдущая глава';

  @override
  String get nextChapter => 'Следующая глава';

  @override
  String get unknownProtection => 'Он защищён неизвестным приложению способом.';

  @override
  String get certificateProtected => 'Сертификат защищён';

  @override
  String get needsPassword => 'Нужен пароль.';

  @override
  String get cannotOpenCertificate => 'Не удалось открыть сертификат';

  @override
  String get noCertificate => 'В этом файле нет сертификата';

  @override
  String get hasPrivateKey => 'В этом файле есть закрытый ключ';

  @override
  String get keyWarning =>
      'Им можно подписывать от имени владельца. Не отправляйте этот файл другим.';

  @override
  String get certificate => 'Сертификат';

  @override
  String get certificateNumber => 'Номер сертификата';

  @override
  String get issuedBy => 'Кем выдан';

  @override
  String get expired => 'Срок истёк';

  @override
  String get notValidYet => 'Ещё не действует';

  @override
  String get personName => 'Имя';

  @override
  String get personSurname => 'Фамилия';

  @override
  String get personGivenName => 'Собственное имя';

  @override
  String get personSerial => 'Серийный номер';

  @override
  String get personCountry => 'Страна';

  @override
  String get personCity => 'Город';

  @override
  String get personRegion => 'Регион';

  @override
  String get personAddress => 'Адрес';

  @override
  String get personOrganization => 'Организация';

  @override
  String get personDepartment => 'Отдел';

  @override
  String get personPosition => 'Должность';

  @override
  String get personActivity => 'Вид деятельности';

  @override
  String get personEmail => 'Email';

  @override
  String get personInn => 'ИНН';

  @override
  String get personDomain => 'Домен';

  @override
  String get organizationInn => 'ИНН организации';

  @override
  String get nextRight => 'Вправо';

  @override
  String get nextBelow => 'Вниз';

  @override
  String get letters => 'Буквы';

  @override
  String get shareCopy => 'Поделиться копией';

  @override
  String get shareCopyDetail => 'Отправить в Telegram или другое приложение';

  @override
  String get saveCopy => 'Сохранить копию на устройство';

  @override
  String get saveCopyDetail => 'Выберите папку и имя';

  @override
  String get replaceOriginal => 'Заменить оригинал';

  @override
  String get replaceOriginalDetail => 'Старая версия исчезнет навсегда';

  @override
  String get discardTitle => 'Отменить изменения?';

  @override
  String get discardDetail => 'Они ещё не сохранены.';

  @override
  String get discard => 'Не сохранять';

  @override
  String get keepEditing => 'Продолжить';

  @override
  String get cannotSaveChanges => 'Не удалось сохранить изменения';

  @override
  String get copyInRecent => 'Копия — в «Недавних файлах»';

  @override
  String get originalReplaced => 'Оригинал заменён';

  @override
  String get favorite => 'Избранное';

  @override
  String get addFavorite => 'Добавить в избранное';

  @override
  String get removeFavorite => 'Убрать из избранного';

  @override
  String get cannotChangeFavorites => 'Не удалось изменить избранное';

  @override
  String get deleteFolderWarning =>
      'Всё внутри папки тоже будет удалено. Это нельзя отменить.';

  @override
  String get deleteWarning => 'Это нельзя отменить.';

  @override
  String get sortName => 'Имя';

  @override
  String get sortDate => 'Дата';

  @override
  String get sortSize => 'Размер';

  @override
  String get sortType => 'Тип';

  @override
  String get enterName => 'Введите имя';

  @override
  String get nameHasBadSigns => 'Имя не может содержать / \\ : * ? \" < > |';

  @override
  String get nameTaken => 'Такое имя здесь уже есть';

  @override
  String get showAsList => 'Показать списком';

  @override
  String get showAsGrid => 'Показать сеткой';

  @override
  String get sort => 'Сортировка';

  @override
  String get clearSelection => 'Снять выделение';

  @override
  String get selectAll => 'Выбрать всё';

  @override
  String get preparing => 'Подготовка';

  @override
  String get pasteHere => 'Вставить';

  @override
  String get cannotReadFolder => 'Не удалось прочитать папку';

  @override
  String get cannotReadFolderDetail =>
      'Возможно, она перемещена или удалена. Потяните вниз, чтобы повторить, или добавьте папку заново на главном экране.';

  @override
  String get folderEmpty => 'Папка пуста';

  @override
  String get nothingFound => 'Ничего не найдено';

  @override
  String get cannotOpenSettings => 'Не удалось открыть настройки';

  @override
  String get cannotReadRecent => 'Не удалось прочитать недавние файлы';

  @override
  String get fileOptions => 'Действия с файлом';

  @override
  String get folderOptions => 'Действия с папкой';

  @override
  String get removeFromRecent => 'Убрать из недавних';

  @override
  String get removeFromList => 'Убрать из списка';

  @override
  String get myFiles => 'Мои файлы';

  @override
  String get openFile => 'Открыть файл';

  @override
  String get continueTitle => 'Продолжить';

  @override
  String get favorites => 'Избранное';

  @override
  String get folders => 'Папки';

  @override
  String get recentFiles => 'Недавние файлы';

  @override
  String get chooseFolderHint =>
      'Выберите папку для просмотра. Остальные приложение не видит.';

  @override
  String get showAllFiles => 'Показать все файлы на устройстве';

  @override
  String get showAllFilesDetail =>
      'На следующей странице включите доступ ко всем файлам. У приложения нет доступа к интернету, поэтому ничего не покинет устройство.';

  @override
  String get addFolder => 'Добавить папку';

  @override
  String get recentEmpty => 'Здесь появятся открытые файлы';

  @override
  String get categoryBooks => 'Книги';

  @override
  String get categoryImages => 'Изображения';

  @override
  String get categoryVideo => 'Видео';

  @override
  String get categoryAudio => 'Аудио';

  @override
  String get categoryText => 'Текст';

  @override
  String get categoryCode => 'Код';

  @override
  String get categoryArchives => 'Архивы';

  @override
  String get categoryFonts => 'Шрифты';

  @override
  String get categoryCertificates => 'Сертификаты';

  @override
  String get categoryOther => 'Другое';

  @override
  String get cannotPlay => 'Не удалось воспроизвести файл';

  @override
  String get cannotPlayDetail =>
      'Устройство не знает этот формат, или файл повреждён.';

  @override
  String get tenBack => '10 секунд назад';

  @override
  String get tenOn => '10 секунд вперёд';

  @override
  String get pause => 'Пауза';

  @override
  String get play => 'Воспроизвести';

  @override
  String get speed => 'Скорость';

  @override
  String get picture => 'Рисунок';

  @override
  String get chart => 'Диаграмма';

  @override
  String get officeMaybeProtected =>
      'Возможно, он повреждён или защищён паролем.';

  @override
  String get officeUnknownProtection =>
      'Он повреждён или защищён неизвестным способом.';

  @override
  String get documentProtected => 'Документ защищён';

  @override
  String get arrayFormula =>
      'Эту формулу массива можно изменить только в Excel';

  @override
  String get signatureMove => 'Подпись, перетащите, чтобы переместить';

  @override
  String get signatureRemove => 'Убрать подпись';

  @override
  String get signatureNew => 'Нарисовать новую подпись';

  @override
  String get dragResize => 'Перетащите, чтобы изменить размер';

  @override
  String get marker => 'Маркер';

  @override
  String get pen => 'Ручка';

  @override
  String get sign => 'Подпись';

  @override
  String get yourSignature => 'Ваша подпись';

  @override
  String get signatureHint =>
      'Распишитесь пальцем. Подпись останется на этом устройстве.';

  @override
  String get unknownFile => 'Файл неизвестного типа';

  @override
  String get showsBytes =>
      'Для этого типа нет просмотра, поэтому показаны байты.';

  @override
  String get cannotShowFont => 'Не удалось показать шрифт';

  @override
  String get cannotShowImage => 'Не удалось показать изображение';

  @override
  String get goToPage => 'Перейти к странице';

  @override
  String get go => 'Перейти';

  @override
  String get pdfProtected => 'PDF защищён';

  @override
  String get pdfWouldBreak =>
      'Страница бы испортилась, поэтому она не изменена';

  @override
  String get pdfTextInPicture =>
      'Этот текст — часть рисунка, его нельзя изменить';

  @override
  String get pdfPageIsPicture => 'Эта страница — рисунок без текста';

  @override
  String get pdfTextUnreadable => 'Не удалось прочитать текст страницы';

  @override
  String get pdfChangesForbidden => 'Автор запретил изменять этот PDF';

  @override
  String get changeText => 'Изменить текст';

  @override
  String get markAndSign => 'Пометить и подписать';

  @override
  String get normalColors => 'Обычные цвета';

  @override
  String get darkPages => 'Тёмные страницы';

  @override
  String get twoFingersHint => 'Страницу двигают двумя пальцами';

  @override
  String get tapLineHint => 'Коснитесь строки, чтобы изменить её';

  @override
  String get typeInTextHint => 'Печатайте прямо в тексте';

  @override
  String get tapCellHint => 'Коснитесь ячейки, чтобы изменить её';

  @override
  String get tapTextHint => 'Коснитесь текста, чтобы изменить его';

  @override
  String get cannotOpenPdf => 'Не удалось открыть PDF';

  @override
  String get lossyCharacters =>
      'В файле есть символы, которые нельзя сохранить снова';

  @override
  String get showCode => 'Показать код';

  @override
  String get showPage => 'Показать страницу';

  @override
  String get tapPageHint => 'Коснитесь страницы, чтобы увидеть кнопки';

  @override
  String get fullScreen => 'Во весь экран';

  @override
  String get leaveFullScreen => 'Выйти из полного экрана';

  @override
  String get tapFileHint => 'Коснитесь файла, чтобы открыть его здесь';

  @override
  String get closeSearch => 'Закрыть поиск';

  @override
  String get previousMatch => 'Предыдущее совпадение';

  @override
  String get nextMatch => 'Следующее совпадение';

  @override
  String get greetingNewYear => 'С Новым годом!';

  @override
  String get greetingDefenders => 'С Днём защитников Родины!';

  @override
  String get greetingWomen => 'С праздником 8 Марта!';

  @override
  String get greetingNavruz => 'С праздником Навруз!';

  @override
  String get greetingMemory => 'День памяти и почестей';

  @override
  String get greetingIndependence => 'С Днём независимости!';

  @override
  String get greetingTeachers => 'С Днём учителя и наставника!';

  @override
  String get greetingConstitution => 'С Днём Конституции!';

  @override
  String get greetingRamadan => 'С праздником Рамазан хайит!';

  @override
  String get greetingKurban => 'С праздником Курбан хайит!';

  @override
  String get splashBy => 'Автор:';

  @override
  String get getText => 'Извлечь текст';

  @override
  String get foundText => 'Текст';

  @override
  String get readingText => 'Распознаём текст…';

  @override
  String get noTextFound => 'Текст не найден';

  @override
  String get noTextFoundDetail => 'Попробуйте более чёткий или крупный снимок.';

  @override
  String get unsureText => 'Снимок трудно прочитать. Проверьте текст.';

  @override
  String get textCopied => 'Текст скопирован';

  @override
  String get cannotReadText => 'Не удалось распознать текст';

  @override
  String get pdfCopyForbidden => 'Автор этого PDF запретил копирование';

  @override
  String get settings => 'Настройки';

  @override
  String get appearance => 'Оформление';

  @override
  String get files => 'Файлы';

  @override
  String get allFilesAccess => 'Доступ ко всем файлам';

  @override
  String get accessIsOn => 'Разрешён';

  @override
  String get accessIsOff => 'Не разрешён. Нажмите, чтобы разрешить.';

  @override
  String get clearRecent => 'Очистить недавние файлы';

  @override
  String get recentIsEmpty => 'Список пуст';

  @override
  String get clearRecentTitle => 'Очистить недавние файлы?';

  @override
  String get clearRecentDetail =>
      'Файлы на устройстве останутся. Изменённые копии, которые не сохранены на телефон, будут удалены.';

  @override
  String get savedSignature => 'Сохранённая подпись';

  @override
  String get signatureNone => 'Нет. Сохраняется, когда вы подписываете PDF.';

  @override
  String get signatureDelete => 'Нажмите, чтобы удалить';

  @override
  String get deleteSignatureTitle => 'Удалить сохранённую подпись?';

  @override
  String get deleteSignatureDetail =>
      'В следующий раз подпись нужно будет нарисовать заново. Подписанные документы не изменятся.';

  @override
  String get aboutApp => 'О приложении';

  @override
  String get worksOffline => 'Работает без интернета';

  @override
  String get worksOfflineDetail => 'Ваши файлы не покидают устройство.';

  @override
  String get version => 'Версия';

  @override
  String get author => 'Автор';

  @override
  String get selectTextHint => 'Нажмите на слово или удерживайте и ведите';

  @override
  String get openAsText => 'Открыть как текст';

  @override
  String fileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count файла',
      many: '$count файлов',
      few: '$count файла',
      one: '$count файл',
    );
    return '$_temp0';
  }

  @override
  String itemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count элемента',
      many: '$count элементов',
      few: '$count элемента',
      one: '$count элемент',
    );
    return '$_temp0';
  }

  @override
  String deleteItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Удалить $count элемента?',
      many: 'Удалить $count элементов?',
      few: 'Удалить $count элемента?',
      one: 'Удалить $count элемент?',
    );
    return '$_temp0';
  }

  @override
  String deleteNamed(String name) {
    return 'Удалить «$name»?';
  }

  @override
  String daysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Действует, осталось $count дня',
      many: 'Действует, осталось $count дней',
      few: 'Действует, осталось $count дня',
      one: 'Действует, остался $count день',
    );
    return '$_temp0';
  }

  @override
  String selectedCount(int count) {
    return 'Выбрано: $count';
  }

  @override
  String partNumber(int number) {
    return 'Часть $number';
  }

  @override
  String chapterNumber(int number) {
    return 'Глава $number';
  }

  @override
  String pageNumber(int number) {
    return 'Страница $number';
  }

  @override
  String lineNumber(int number) {
    return 'Строка $number';
  }

  @override
  String colorNumber(int number) {
    return 'Цвет $number';
  }

  @override
  String pageOf(int number, int count) {
    return 'Страница $number из $count';
  }

  @override
  String pageOfGo(int number, int count) {
    return 'Страница $number из $count, перейти к странице';
  }

  @override
  String slideOf(int number, int count) {
    return 'Слайд $number из $count';
  }

  @override
  String opening(String name) {
    return 'Открывается $name';
  }

  @override
  String cannotOpenNamed(String name) {
    return 'Не удалось открыть $name';
  }

  @override
  String renamingOf(int number, int count) {
    return 'Переименование: $number из $count';
  }

  @override
  String deletingOf(int number, int count) {
    return 'Удаление: $number из $count';
  }

  @override
  String copyingOf(int number, int count) {
    return 'Копирование: $number из $count';
  }

  @override
  String renamingFailed(String names) {
    return 'Не удалось переименовать: $names';
  }

  @override
  String deletingFailed(String names) {
    return 'Не удалось удалить: $names';
  }

  @override
  String movingOf(int number, int count) {
    return 'Перемещение: $number из $count';
  }

  @override
  String movingFailed(String names) {
    return 'Не удалось переместить: $names';
  }

  @override
  String unpackedTo(String folder) {
    return 'Распаковано в $folder';
  }

  @override
  String copyingFailed(String names) {
    return 'Не удалось скопировать: $names';
  }

  @override
  String cannotUpdateFolders(String error) {
    return 'Не удалось обновить папки: $error';
  }

  @override
  String notFavoriteAnyMore(String name) {
    return '$name: убрано из избранного';
  }

  @override
  String noRecentIn(String category) {
    return '$category: нет недавних файлов';
  }

  @override
  String fileOfType(String type) {
    return 'Файл $type';
  }

  @override
  String copiedLink(String link) {
    return 'Скопировано: $link';
  }

  @override
  String get protectedNotYet =>
      'RAR и 7Z с паролем на iPhone пока не открываются';

  @override
  String get protectedNotYetDetail => 'ZIP с паролем открывается.';

  @override
  String get turnFilm => 'Повернуть';

  @override
  String get speedCorrected =>
      'В этом видео была указана неверная скорость. Теперь оно идёт с правильной.';

  @override
  String get filmLightened =>
      'Это видео слишком тяжёлое для устройства, поэтому показывается меньше кадров в секунду.';
}
