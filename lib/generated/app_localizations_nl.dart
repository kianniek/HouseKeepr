// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Dutch Flemish (`nl`).
class AppLocalizationsNl extends AppLocalizations {
  AppLocalizationsNl([String locale = 'nl']) : super(locale);

  @override
  String get appName => 'HouseKeepr';

  @override
  String get settingsTitle => 'Instellingen';

  @override
  String get preferencesSection => 'Voorkeuren';

  @override
  String get notificationsSection => 'Meldingen';

  @override
  String get homeScreenWidgetsTitle => 'Startschermwidgets';

  @override
  String get homeScreenWidgetsSubtitle =>
      'Pas Pilherinnering-, Boodschappenlijst- en Koffiewidgets aan';

  @override
  String get themeTitle => 'Thema';

  @override
  String get selectTheme => 'Thema kiezen';

  @override
  String get themeDynamic => 'Achtergrond';

  @override
  String get language => 'Taal';

  @override
  String get languageSystemDefault => 'Systeemstandaard';

  @override
  String get languageEnglish => 'Engels';

  @override
  String get languageDutch => 'Nederlands';

  @override
  String get floatingNavTitle => 'Zwevende navigatiebalk';

  @override
  String get floatingNavSubtitle => 'Gebruik een zwevende navigatiebalkstijl';

  @override
  String get hapticsTitle => 'Voelbare feedback';

  @override
  String get hapticsSubtitle =>
      'Subtiele trillingen bij tikken, vegen en timers';

  @override
  String get dailyNotificationsTitle => 'Dagelijkse meldingen';

  @override
  String get dailyNotificationsSubtitle =>
      'Ontvang een samenvatting aan het begin en einde van de dag';

  @override
  String get startOfDayTime => 'Begin van de dag';

  @override
  String get endOfDayTime => 'Einde van de dag';

  @override
  String get profile => 'Profiel';

  @override
  String get profileSubtitle => 'Beheer je account en gegevens';

  @override
  String get accountSection => 'Account';

  @override
  String get viewAccount => 'Account bekijken';

  @override
  String get viewAccountSubtitle => 'Profielgegevens bekijken en bewerken';

  @override
  String get logout => 'Uitloggen';

  @override
  String get logoutConfirmation => 'Weet je zeker dat je wilt uitloggen?';

  @override
  String failedToLogout(String error) {
    return 'Uitloggen mislukt: $error';
  }

  @override
  String get cancel => 'Annuleren';

  @override
  String get diagnostics => 'Diagnostiek';

  @override
  String get testNotification => 'Testmelding';

  @override
  String get testNotificationSubtitle => 'Stuur nu een testmelding';

  @override
  String get shoppingList => 'Boodschappenlijst';

  @override
  String get noItemsYet => 'Nog geen items. Begin met toevoegen!';

  @override
  String get aisleMode => 'Gangenmodus';

  @override
  String get aisleModeOn => 'Gangenmodus: Aan';

  @override
  String get aisleModeOff => 'Gangenmodus: Uit';

  @override
  String get flatViewOn => 'Vlakke weergave: Aan';

  @override
  String get flatViewOff => 'Vlakke weergave: Uit';

  @override
  String get clearCheckedItems => 'Aangevinkte items wissen';

  @override
  String get forceReload => 'Forceer herladen';

  @override
  String get shoppingListReloaded => 'Boodschappenlijst herladen van server';

  @override
  String failedToReload(String error) {
    return 'Herladen mislukt: $error';
  }

  @override
  String get addItem => 'Item toevoegen...';

  @override
  String get bulkAdd => 'Bulk toevoegen';

  @override
  String get dashboard => 'Dashboard';

  @override
  String get tasks => 'Taken';

  @override
  String get shopping => 'Boodschappen';

  @override
  String get tools => 'Gereedschap';

  @override
  String get medicationReminders => 'Medicatie herinneringen';

  @override
  String get pillWidgetTitle => 'Pillen';

  @override
  String get daytimeDoses => 'Overdag';

  @override
  String get eveningDoses => 'Avond';

  @override
  String get recentlyDeleted => 'Onlangs verwijderd';

  @override
  String completedCount(int count) {
    return 'Voltooid ($count)';
  }

  @override
  String inCategory(String category) {
    return 'in $category';
  }

  @override
  String get itemDeleted => 'Item verwijderd';

  @override
  String namedItemDeleted(String name) {
    return '\"$name\" verwijderd';
  }

  @override
  String get oneItemCleared => '1 item gewist';

  @override
  String itemsCleared(int count) {
    return '$count items gewist';
  }

  @override
  String get noItemsSubMessage =>
      'Typ hierboven een item of gebruik Bulk toevoegen om te beginnen.';

  @override
  String get addProductToDatabase => 'Product toevoegen aan database';

  @override
  String get chooseSectionAndEnterProduct =>
      'Kies een sectie en voer productnamen in.';

  @override
  String get productNameEn => 'Productnaam (EN)';

  @override
  String get productNameEnHint => 'bijv. Apple';

  @override
  String get productNameNlOptional => 'Productnaam (NL) - Optioneel';

  @override
  String get productNameNlHint => 'bijv. Appel';

  @override
  String get pleaseFillRequiredFields => 'Vul alle verplichte velden in';

  @override
  String get productAdded => 'Product toegevoegd!';

  @override
  String get add => 'Toevoegen';

  @override
  String get restoreAll => 'Alles herstellen';

  @override
  String get empty => 'Legen';

  @override
  String get emptyRecentlyDeletedTitle => 'Onlangs verwijderd legen?';

  @override
  String get emptyRecentlyDeletedSingle =>
      '1 item wordt permanent verwijderd. Dit kan niet ongedaan worden gemaakt.';

  @override
  String emptyRecentlyDeletedMultiple(int count) {
    return '$count items worden permanent verwijderd. Dit kan niet ongedaan worden gemaakt.';
  }

  @override
  String get deleteForever => 'Definitief verwijderen';

  @override
  String get deleteItemForeverTitle => 'Item definitief verwijderen?';

  @override
  String deleteItemForeverMessage(String name) {
    return '\"$name\" wordt permanent verwijderd. Dit kan niet ongedaan worden gemaakt.';
  }

  @override
  String get recentlyDeletedRetentionBanner =>
      'Items worden na 7 dagen permanent verwijderd.';

  @override
  String get noRecentlyDeletedItems => 'Geen onlangs verwijderde items';

  @override
  String get noRecentlyDeletedSubMessage =>
      'Items die je van je boodschappenlijst verwijdert verschijnen hier 7 dagen.';

  @override
  String get itemRestored => 'Item hersteld';

  @override
  String namedItemRestored(String name) {
    return '\"$name\" hersteld naar je lijst';
  }

  @override
  String get oneItemRestored => '1 item hersteld';

  @override
  String itemsRestored(int count) {
    return '$count items hersteld';
  }

  @override
  String get restore => 'Herstellen';

  @override
  String get unnamedItem => '(naamloos)';

  @override
  String deletedTimeAgo(String time) {
    return 'Verwijderd: $time';
  }

  @override
  String get justNow => 'zojuist';

  @override
  String minutesAgo(int count) {
    return '$count min geleden';
  }

  @override
  String hoursAgo(int count) {
    return '$count u geleden';
  }

  @override
  String get oneDayAgo => '1 dag geleden';

  @override
  String daysAgo(int count) {
    return '$count dagen geleden';
  }

  @override
  String get oneDayLeft => 'Nog 1 dag';

  @override
  String daysLeft(int count) {
    return 'Nog $count dagen';
  }

  @override
  String hoursLeft(int count) {
    return 'Nog $count u';
  }

  @override
  String get lessThanHourLeft => 'minder dan een uur over';

  @override
  String get setQuantityAndUnit => 'Aantal en eenheid instellen';

  @override
  String get unit => 'Eenheid';

  @override
  String get none => 'Geen';

  @override
  String get ok => 'OK';

  @override
  String get changeCategory => 'Categorie wijzigen';

  @override
  String get bulkImportGroceries => 'Boodschappen bulk importeren';

  @override
  String get bulkImportHint =>
      'bijv.\n2 pakken melk\n1,5 kg appels\n2 tenen knoflook\n500g gehakt';

  @override
  String get next => 'Volgende';

  @override
  String get reviewItems => 'Items controleren';

  @override
  String get addAll => 'Alles toevoegen';

  @override
  String get editItem => 'Item bewerken';

  @override
  String get itemName => 'Naam';

  @override
  String get itemNameRequired => 'Voer een itemnaam in';

  @override
  String get noteOptional => 'Notitie (optioneel)';

  @override
  String get noteHint => 'bijv. biologisch, merk, enz.';

  @override
  String get category => 'Categorie';

  @override
  String get quantity => 'Aantal';

  @override
  String get save => 'Opslaan';

  @override
  String get uncheckAll => 'Alles uitvinken';

  @override
  String get oneItemUnchecked => '1 item uitgevinkt';

  @override
  String itemsUnchecked(int count) {
    return '$count items uitgevinkt';
  }

  @override
  String get shareList => 'Lijst delen';

  @override
  String get importRecipe => 'Recept importeren';

  @override
  String get recipeUrlHint =>
      'Plak een receptlink (bijv. ah.nl, jumbo.com, ...)';

  @override
  String get fetchRecipe => 'Recept ophalen';

  @override
  String get fetchingRecipe => 'Recept ophalen...';

  @override
  String get recipeTitleLabel => 'Receptnaam';

  @override
  String servingsCount(int count) {
    return '$count personen';
  }

  @override
  String get addRecipe => 'Recept toevoegen';

  @override
  String get recipesSectionTitle => 'Recepten';

  @override
  String get openRecipeLink => 'Recept openen';

  @override
  String recipeIngredientsProgress(int checked, int total) {
    return '$checked/$total';
  }

  @override
  String recipeDeleted(String name) {
    return '$name verwijderd';
  }

  @override
  String recipeImportFailed(String error) {
    return 'Kan recept niet importeren: $error';
  }

  @override
  String get selectAllIngredients => 'Alles selecteren';

  @override
  String get pasteIngredientsManually => 'Ingrediënten handmatig plakken';

  @override
  String get pasteIngredientsHint =>
      'Plak hier de ingrediënten van het recept, één per regel';

  @override
  String get parseIngredients => 'Volgende';

  @override
  String get extractRecipe => 'Recept ophalen';

  @override
  String get openInWebView => 'Openen in browserweergave';

  @override
  String get allNotificationsTitle => 'Alle meldingen';

  @override
  String get allNotificationsSubtitle =>
      'Schakel alle herinneringen en overzichten in of uit';

  @override
  String get morningBriefing => 'Ochtendoverzicht';

  @override
  String get eveningCheckIn => 'Avondcheck-in';

  @override
  String get appChannels => 'App-kanalen';

  @override
  String get notifTasksDigestTitle => 'Taken — Ochtendoverzicht';

  @override
  String get notifTasksDigestSubtitle => 'Dagelijks aantal taken voor vandaag';

  @override
  String get notifTasksRemindersTitle => 'Taken — Individuele herinneringen';

  @override
  String get notifTasksRemindersSubtitle =>
      'Meldingen voor taken met een specifieke herinneringstijd';

  @override
  String get notifTasksPileupTitle => 'Taken — Opstapeling Auto-Balans';

  @override
  String get notifTasksPileupSubtitle =>
      'Avondmelding om openstaande taken te verspreiden bij drukte';

  @override
  String get notifMedicationsTitle => 'Medicatie';

  @override
  String get notifMedicationsSubtitle =>
      'Geplande herinneringen voor overdag en \'s avonds';

  @override
  String get notifHouseholdTitle => 'Huishoudupdates';

  @override
  String get notifHouseholdSubtitle =>
      'Gedeelde lijst- en taakupdates van huisgenoten';

  @override
  String get pinShoppingList => 'Vastmaken op startscherm';

  @override
  String get pinToHomeScreen => 'Vastmaken op startscherm';

  @override
  String get shortcutPinRequested => 'Snelkoppeling vastmaken geopend';

  @override
  String get shareActionTitle => 'Gedeelde inhoud toevoegen aan HouseKeepr';

  @override
  String get shareToShoppingList => 'Toevoegen aan boodschappenlijst';

  @override
  String get shareImportRecipe => 'Recept importeren';

  @override
  String get shareCreateTask => 'Taak aanmaken';

  @override
  String get welcomeToHouseKeepr => 'Welkom bij HouseKeepr';

  @override
  String get signInWithGoogle => 'Inloggen met Google';

  @override
  String get themeModeSystem => 'Systeem';

  @override
  String get themeModeLight => 'Licht';

  @override
  String get themeModeDark => 'Donker';

  @override
  String get pickCustomColor => 'Kies aangepaste kleur';

  @override
  String get chooseColor => 'Kies kleur';

  @override
  String get chooseLayerColor => 'Kies laagkleur';

  @override
  String get select => 'Selecteren';

  @override
  String get cropPhoto => 'Foto bijsnijden';

  @override
  String get changePhoto => 'Foto wijzigen';

  @override
  String get displayName => 'Weergavenaam';

  @override
  String get deleteAccount => 'Account verwijderen';

  @override
  String get deleteAccountConfirm =>
      'Weet je zeker dat je je account en alle bijbehorende gegevens permanent wilt verwijderen? Dit kan niet ongedaan worden gemaakt.';

  @override
  String get delete => 'Verwijderen';

  @override
  String get selectPersonalColor => 'Kies je persoonlijke kleur';

  @override
  String get aboutHousehold => 'Over huishouden';

  @override
  String membersCount(int count) {
    return 'Leden: $count';
  }

  @override
  String get memberList => 'Ledenlijst:';

  @override
  String createdDate(String date) {
    return 'Aangemaakt: $date';
  }

  @override
  String get inviteCodeLabel => 'Uitnodigingscode: ';

  @override
  String get copyInviteCode => 'Uitnodigingscode kopiëren';

  @override
  String get inviteCodeCopied => 'Uitnodigingscode gekopieerd';

  @override
  String get shareInvite => 'Uitnodiging delen';

  @override
  String get shareDialogFailed => 'Delen mislukt';

  @override
  String get scanQrHint =>
      'Scan deze QR-code op het scherm Deelnemen om de uitnodiging te accepteren';

  @override
  String get noInviteCodeAvailable =>
      'Geen uitnodigingscode beschikbaar voor dit huishouden.';

  @override
  String get refresh => 'Vernieuwen';

  @override
  String get deleteMedicationTitle => 'Medicatie verwijderen?';

  @override
  String deleteMedicationConfirm(String name) {
    return 'Weet je zeker dat je \"$name\" wilt verwijderen? Alle aankomende herinneringen worden geannuleerd.';
  }

  @override
  String get widgetSettings => 'Widgetinstellingen';

  @override
  String get syncWidget => 'Widget synchroniseren';

  @override
  String get widgetRefreshed => 'Widget vernieuwd!';

  @override
  String get testNotificationAction => 'Testmelding';

  @override
  String get addMedication => 'Medicatie toevoegen';

  @override
  String get editMedication => 'Medicatie bewerken';

  @override
  String get todaysSchedule => 'Planning van vandaag';

  @override
  String get medicationsTab => 'Medicijnen';

  @override
  String get medicationNameLabel => 'Naam van medicatie *';

  @override
  String get medicationNameHint => 'bijv. Vitamine D, Metformine';

  @override
  String get medicationNameRequired => 'Naam is verplicht';

  @override
  String get dosageOptionalLabel => 'Dosering (optioneel)';

  @override
  String get dosageHint => 'bijv. 1 pil, 500mg, 2 druppels';

  @override
  String get scheduleAndRecurrence => 'Schema & herhaling';

  @override
  String get recurrenceDaily => 'Dagelijks';

  @override
  String get recurrenceDaysOfWeek => 'Dagen van de week';

  @override
  String get recurrenceInterval => 'Interval';

  @override
  String get notificationTimes => 'Meldingstijden';

  @override
  String get addTime => 'Tijd toevoegen';

  @override
  String get testButton => 'Testen';

  @override
  String get testNotificationSent => 'Testmelding verzonden';

  @override
  String get saveChanges => 'Wijzigingen opslaan';

  @override
  String get addNotificationTimeError => 'Voeg minimaal één meldingstijd toe.';

  @override
  String get pillWidgetTitleLabel => 'Titel pillenwidget';

  @override
  String get titleLabel => 'Titel';

  @override
  String get pillWidgetTitleHint => 'Laat leeg om koptekst te verbergen';

  @override
  String get hideUnusedToggles => 'Ongebruikte schakelaars verbergen';

  @override
  String get hideUnusedTogglesSubtitle =>
      'Toon alleen Overdag of Avond als er doses gepland staan';

  @override
  String get widgetTitleSetting => 'Widgettitel';

  @override
  String get hiddenLabel => 'Verborgen';

  @override
  String get showDoseCount => 'Aantal doses tonen';

  @override
  String get showDoseCountSubtitle =>
      'Toon het geplande aantal doses naast elke schakelaar';

  @override
  String get bulkImportMode => 'Bulk importmodus';

  @override
  String get bulkImportTasksHint => 'Plak een JSON-array met taakobjecten.';

  @override
  String get copyTemplate => 'Sjabloon kopiëren';

  @override
  String get templateCopied => 'Sjabloon gekopieerd naar klembord';

  @override
  String get taskJsonArrayLabel => 'Taak JSON-array';

  @override
  String get confirmAndPreview => 'Bevestigen & voorbeeld';

  @override
  String get searchForCity => 'Zoek een stad';

  @override
  String get useCurrentLocation => 'Huidige locatie gebruiken';

  @override
  String get forecastTimes => 'Voorspellingstijden';

  @override
  String get showMultipleUpcomingTimes => 'Meerdere aankomende tijden tonen';

  @override
  String get showMultipleUpcomingTimesSubtitle =>
      'Toon tot drie voorspellingen op de kaart';

  @override
  String get noTargetTimesSelected => 'Geen doeltijden geselecteerd.';

  @override
  String get apply => 'Toepassen';

  @override
  String refreshFailed(String error) {
    return 'Vernieuwen mislukt: $error';
  }

  @override
  String get couldNotOpenRecipeLink => 'Kon receptlink niet openen.';

  @override
  String get checkRecipe => 'Recept aanvinken';

  @override
  String get uncheckRecipe => 'Recept uitvinken';

  @override
  String get invalidRecipeUrl => 'Voer een geldige http(s) recept-URL in.';

  @override
  String get noRecipeExtracted =>
      'Er kon geen recept uit de pagina worden gehaald.';

  @override
  String get recipeImportGenericError =>
      'Er is iets misgegaan bij het importeren van dit recept. Probeer het opnieuw of plak de ingrediënten handmatig.';

  @override
  String get couldNotReadPageContent => 'Kon de pagina-inhoud nog niet lezen.';

  @override
  String get retry => 'Opnieuw proberen';

  @override
  String get back => 'Terug';

  @override
  String get forward => 'Vooruit';

  @override
  String get reload => 'Herladen';

  @override
  String checkedOffItem(String name) {
    return '\"$name\" afgevinkt';
  }

  @override
  String checkOffItem(String name) {
    return 'Vink $name af';
  }

  @override
  String get allCaughtUp => 'Alles is bijgewerkt';

  @override
  String get tapToAddItems => 'Tik om items toe te voegen';

  @override
  String moreItemsCount(int count) {
    return '+$count meer';
  }

  @override
  String get shoppingListWidgetTitle => 'Boodschappenlijstwidget';

  @override
  String get hideCheckedItems => 'Aangevinkte items verbergen';

  @override
  String get hideCheckedItemsSubtitle =>
      'Toon alleen niet-aangevinkte items op het startscherm';

  @override
  String get showItemCount => 'Aantal items tonen';

  @override
  String get showItemCountSubtitle =>
      'Toon het resterende aantal items op compacte widgets';

  @override
  String get saveAndReturnHome => 'Opslaan en terug naar start';

  @override
  String get couldNotLoadWidgetSettings => 'Kon widgetinstellingen niet laden.';

  @override
  String get couldNotUpdateWidgetSettings =>
      'Kon widgetinstellingen niet bijwerken. Probeer het opnieuw.';

  @override
  String get couldNotSaveWidgetSettings =>
      'Kon widgetinstellingen niet opslaan. Probeer het opnieuw.';
}
