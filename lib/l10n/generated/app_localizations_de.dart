// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get workoutReadPartial =>
      'Einige Trainingsdaten wurden gespeichert. Später erneut aktualisieren.';

  @override
  String get workoutReadIncomplete =>
      'Die Aktualisierung ist unvollständig. Gespeicherte Trainings bleiben erhalten.';

  @override
  String get workoutReadFailed =>
      'Trainings können derzeit nicht aktualisiert werden. Gespeicherte Daten bleiben erhalten.';

  @override
  String get savedActivity => 'Aktivitätsverlauf';

  @override
  String get activitySourceChanged =>
      'Konto oder Ring wurde gewechselt. Öffne den Aktivitätsverlauf erneut.';

  @override
  String get noSavedWorkouts => 'Noch keine Trainings gespeichert';

  @override
  String get unitsTemperature => 'Temperatur';

  @override
  String get unitKmLabel => 'Kilometer (km)';

  @override
  String get unitMilesLabel => 'Meilen (mi)';

  @override
  String get unitCelsiusLabel => 'Celsius (°C)';

  @override
  String get unitFahrenheitLabel => 'Fahrenheit (°F)';

  @override
  String get deviceSearchHelpTitle => 'Ring nicht gefunden?';

  @override
  String get deviceSearchHelpPower =>
      'Laden Sie den Ring zum Aufwecken auf, legen Sie ihn neben das Smartphone und suchen Sie erneut.';

  @override
  String get deviceSearchHelpAccess =>
      'Aktivieren Sie Bluetooth und erlauben Sie Say Ring den Zugriff auf Bluetooth oder Geräte in der Nähe. Aktivieren Sie den Standort nur, wenn das System Sie dazu auffordert.';

  @override
  String get deviceSearchHelpOtherPhone =>
      'Ist der Ring mit einem anderen Smartphone oder einer Ring-App verbunden, trennen Sie dort zuerst die Verbindung und suchen Sie dann hier erneut.';

  @override
  String get deviceSearchHelpRebindIos =>
      'Bereits verbunden gewesen? Versuchen Sie zuerst auf der Geräteseite, die Verbindung wiederherzustellen. Nur wenn die Bindung aufgehoben wurde, Sie den Ring erneut hinzufügen möchten und er weiterhin fehlt: Wählen Sie ihn unter Einstellungen → Bluetooth aus, tippen Sie auf Dieses Gerät ignorieren und suchen Sie hier erneut. Suchen Sie beim ersten Hinzufügen direkt in der App.';

  @override
  String get deviceSearchHelpRebindAndroid =>
      'Bereits verbunden gewesen? Versuchen Sie zuerst auf der Geräteseite, die Verbindung wiederherzustellen. Nur wenn die Bindung aufgehoben wurde, Sie den Ring erneut hinzufügen möchten und er weiterhin fehlt: Wählen Sie ihn unter Einstellungen → Bluetooth aus, tippen Sie auf Entkoppeln und suchen Sie hier erneut. Suchen Sie beim ersten Hinzufügen direkt in der App.';

  @override
  String get careMemberIdLabel => 'Mitglieds-ID';

  @override
  String get careContactLabel => 'Telefon / E-Mail';

  @override
  String get careMemberIdHint =>
      'Die Mitglieds-ID steht auf der Profilseite der Person.';

  @override
  String get careInvalidMemberId => 'Gültige Mitglieds-ID eingeben';

  @override
  String get careRequestSubmitted =>
      'Anfrage übermittelt. Bestätigung steht aus.';

  @override
  String get careAwaitingYourReview => 'Deine Bestätigung steht aus';

  @override
  String get careAwaitingTheirReview => 'Bestätigung steht aus';

  @override
  String get careCancelInvitation => 'Einladung zurückziehen';

  @override
  String get careNoFollowing => 'Noch niemand hinzugefügt';

  @override
  String get careNoFollowers => 'Noch keine Follower';

  @override
  String get careFollowing => 'Ich folge';

  @override
  String get careFollowers => 'Folgen mir';

  @override
  String get careSummaryHint =>
      'Nur freigegebene Gesundheitsdaten sind sichtbar.';

  @override
  String get careViewHealth => 'Gesundheitsdaten ansehen';

  @override
  String get scanLocationTitle => 'Standort einschalten';

  @override
  String get scanLocationHint =>
      'Aktiviere die Standortdienste deines Telefons und kehre zurück, um Ringe in der Nähe zu finden.';

  @override
  String get scanPermissionTitle => 'Gerätezugriff erlauben';

  @override
  String get scanPermissionHint =>
      'Erlaube die erforderlichen Berechtigungen in den Einstellungen und kehre zurück, um deinen Ring zu finden.';

  @override
  String get loginProtectionTitle => 'Anmeldeschutz';

  @override
  String get verifyContactToReset =>
      'Bestätigen Sie Ihre E-Mail-Adresse oder Telefonnummer, um das Passwort zurückzusetzen.';

  @override
  String get workoutStartOnWatch =>
      'Dieser Ring kann derzeit kein Training über die App starten. Synchronisierte Aktivitäten und Trainings bleiben sichtbar.';

  @override
  String get showMoreSports => 'Mehr anzeigen';

  @override
  String get allSports => 'Alle Trainings';

  @override
  String get collapseSports => 'Weniger anzeigen';

  @override
  String get wearRingPhoneStart => 'Ring tragen · Am Telefon starten';

  @override
  String get startWorkoutToday => 'Heutiges Training starten';

  @override
  String get selectWorkoutPhoneHint =>
      'Training am Telefon wählen und den Ring verbunden lassen';

  @override
  String get finishWorkoutConfirm => 'Dieses Training beenden?';

  @override
  String get finishLeaveWorkoutHint =>
      'Vor dem Verlassen wird das Training auf dem Ring beendet. Die erfasste Dauer und Route werden gespeichert.';

  @override
  String get finishAndLeave => 'Beenden und verlassen';

  @override
  String get workoutRouteMissing =>
      'Für diese Einheit ist keine vom Telefon aufgezeichnete Route verfügbar. Die Trainingsdaten des Rings bleiben gespeichert.';

  @override
  String get workoutDuration => 'Trainingsdauer';

  @override
  String get workoutWatchHeartRate => 'Herzfrequenz des Rings';

  @override
  String get messageSendFailed =>
      'Senden fehlgeschlagen. Prüfen Sie Ihre Verbindung und versuchen Sie es erneut.';

  @override
  String get noWatchShopHint =>
      'Ein weiteres Gerät? Besuchen Sie den Say Ring-Shop.';

  @override
  String get notificationInAppHint =>
      'Nachrichten und Ungelesen-Markierungen bleiben in der App verfügbar. Aktivieren Sie Mitteilungen für zeitnahe Betreuungseinladungen und Gesundheitswarnungen.';

  @override
  String get healthAlertSafetyHint =>
      'Gesundheitswarnungen dienen der rechtzeitigen Information, nicht der medizinischen Diagnose. Suchen Sie bei deutlichen Beschwerden umgehend medizinische Hilfe.';

  @override
  String get afterSalesService => 'Kundendienst nach dem Kauf';

  @override
  String get afterSalesApplyHint =>
      'Wählen Sie den Artikel aus und geben Sie Grund und beantragten Betrag an. Nach dem Absenden finden Sie den Status unter Ihren Bestellungen.';

  @override
  String get afterSalesAlreadySubmitted =>
      'Für diesen Artikel wurde bereits eine Kundendienstanfrage gestellt. Bitte warten Sie auf die Bearbeitung durch das Shop-Team.';

  @override
  String get afterSalesType => 'Art der Anfrage';

  @override
  String get requestedAmount => 'Beantragter Betrag';

  @override
  String get afterSalesReason => 'Grund der Anfrage';

  @override
  String get describeProblem => 'Beschreiben Sie das Problem';

  @override
  String get amountPaid => 'Gezahlter Betrag';

  @override
  String get orderDetailsLoadFailed =>
      'Die Bestelldetails konnten nicht geladen werden. Bitte versuchen Sie es später erneut.';

  @override
  String get confirmItemReceived => 'Haben Sie die Artikel erhalten?';

  @override
  String get confirmReceiptHint =>
      'Mit der Empfangsbestätigung wird die Bestellung abgeschlossen. Bestätigen Sie erst, wenn Sie die Artikel erhalten haben.';

  @override
  String get notConfirmYet => 'Noch nicht';

  @override
  String get unitChangesHint =>
      'Änderungen der Einheiten gelten sofort. Nach einer Neuinstallation müssen Sie sie möglicherweise erneut einstellen.';

  @override
  String get goalSettingsTitle => 'Zieleinstellungen';

  @override
  String get dailyStepGoalField => 'Tägliches Schrittziel (Schritte)';

  @override
  String get dailyDistanceGoalField => 'Tägliches Distanzziel (km)';

  @override
  String get dailyCalorieGoalField => 'Tägliches Kalorienziel (kcal)';

  @override
  String get saveGoals => 'Ziele speichern';

  @override
  String get viewAccountAddresses => 'Lieferadressen in Ihrem Konto ansehen';

  @override
  String get loadingProfile => 'Profil wird geladen …';

  @override
  String get profileSaveExplanation =>
      'Foto und Profil werden beim Tippen auf Speichern in Ihrem Konto gespeichert. Sie dienen zur Erkennung in Ihrem Profil und für Betreuungskontakte.';

  @override
  String get contactPhoneLabel => 'Kontakttelefon';

  @override
  String get wechatOfficialAccount => 'Offizielles WeChat-Konto';

  @override
  String get addSupportContact => 'Supportkontakt hinzufügen';

  @override
  String get contactPreparationHint =>
      'Halten Sie vor der Kontaktaufnahme das Gerätemodell und den Zeitpunkt des Problems bereit.';

  @override
  String get supportPrivacyWarning =>
      'Senden Sie keine Bestätigungscodes, Passwörter oder vollständigen Gesundheitsaufzeichnungen an inoffizielle Konten.';

  @override
  String get brandHealthTitle => 'Say Ring Gesundheit';

  @override
  String get accountAndSecurity => 'Konto und Sicherheit';

  @override
  String get cityNameLabel => 'Stadtname';

  @override
  String get cityNameExample => 'Zum Beispiel: Berlin';

  @override
  String get visitStoreHint =>
      'Besuchen Sie den Shop und wählen Sie ein passendes Gerät.';

  @override
  String get selectReportPlan => 'Berichtsangebot wählen';

  @override
  String get reportPaidContentHint =>
      'Warnungen bei deutlichen Auffälligkeiten bleiben kostenlos. Kostenpflichtige Inhalte umfassen ausführlichere Trendübersichten und Alltagstipps zum Wohlbefinden.';

  @override
  String get wechatPayLabel => 'WeChat Pay';

  @override
  String get alipayLabel => 'Alipay';

  @override
  String get reportPurchaseTerms =>
      'Prüfen Sie Angebot und Preis vor dem Kauf. Die Gesundheitsmitgliedschaft verlängert sich nicht automatisch. Ungenutzte Kontingente verfallen am Ablaufdatum.';

  @override
  String get detailedHealthReport => 'Ausführlicher Gesundheitsbericht';

  @override
  String get reportInsufficientDataHint =>
      'Bei unzureichenden Daten wird kein Zahlungsauftrag erstellt. Tragen Sie Ihren Ring wie gewohnt, synchronisieren Sie die Daten und versuchen Sie es erneut.';

  @override
  String get waitingPaymentConfirmation => 'Warten auf Zahlungsbestätigung';

  @override
  String get paymentReturnRefreshHint =>
      'Kehren Sie nach der Zahlung auf diese Seite zurück und aktualisieren Sie sie. Nach Prüfung der Zahlung wird Ihr verfügbares Kontingent aktualisiert.';

  @override
  String get reportPurchaseDataMissing =>
      'Es liegen noch nicht genügend Daten vor. Ein Kauf ist daher derzeit nicht möglich.';

  @override
  String get heartRateUpperLimit => 'Herzfrequenz-Obergrenze';

  @override
  String get systolicUpperLimit => 'Systolische Obergrenze';

  @override
  String get diastolicUpperLimit => 'Diastolische Obergrenze';

  @override
  String get temperatureUpperLimit => 'Temperatur-Obergrenze';

  @override
  String get calibrateOnWatchHint =>
      'Folgen Sie den Anweisungen auf Ihrem Ring, um die Kalibrierung abzuschließen.';

  @override
  String get spotCheckCuffHint =>
      'Dies ist eine Einzelmessung in Ruhe, nur zur Orientierung. Für eine genauere Messung verwenden Sie ein validiertes Oberarm-Blutdruckmessgerät.';

  @override
  String get setHealthUpperLimits =>
      'Obergrenzen für Gesundheitswarnungen festlegen';

  @override
  String get healthUpperLimitHint =>
      'Sie erhalten eine Warnung, wenn ein Wert die gewählte Grenze überschreitet.';

  @override
  String get heartRateAlertLabel => 'Herzfrequenzwarnung';

  @override
  String get heartRateAlertHint =>
      'Warnung bei Überschreitung der eingestellten Herzfrequenz';

  @override
  String get bloodPressureAlertLabel => 'Blutdruckwarnung';

  @override
  String get bloodPressureAlertHint =>
      'Warnung, wenn der systolische oder diastolische Druck die eingestellte Grenze überschreitet';

  @override
  String get temperatureAlertLabel => 'Temperaturwarnung';

  @override
  String get temperatureAlertHint =>
      'Warnung bei Überschreitung der eingestellten Temperatur';

  @override
  String get saveHealthAlerts => 'Warneinstellungen speichern';

  @override
  String get healthAlertHistory => 'Warnungsverlauf';

  @override
  String get seekProfessionalCare =>
      'Wenn Sie sich deutlich unwohl fühlen, wenden Sie sich umgehend an medizinisches Fachpersonal.';

  @override
  String get watchHealthReference =>
      'Ringmessungen dienen der Orientierung im täglichen Gesundheitsmanagement.';

  @override
  String get calibrationReferenceHint =>
      'Verwenden Sie einen soeben mit einem professionellen Gerät gemessenen Wert.';

  @override
  String get calibrationWearerHint =>
      'Die Kalibrierung gilt nur für die aktuelle tragende Person. Deaktivieren oder wiederholen Sie sie bei einem Wechsel.';

  @override
  String get enableCalibration => 'Kalibrierung aktivieren';

  @override
  String get calibrationDisabledHint =>
      'Durch Deaktivieren wird der allgemeine Messmodus des Rings wiederhergestellt.';

  @override
  String get diastolicLowerLabel => 'Diastolischer Druck (unterer Wert)';

  @override
  String get longTermTrendHint =>
      'Langfristige Trends bieten mehr Orientierung.';

  @override
  String get measurementVariationHint =>
      'Einzelmessungen können durch Sitz, Bewegung und Umgebung beeinflusst werden. Wenden Sie sich bei Beschwerden an medizinisches Fachpersonal.';

  @override
  String get ecgDetailTitle => 'EKG-Details';

  @override
  String get viewFullReport => 'Vollständigen Bericht ansehen';

  @override
  String get ecgReferenceHint =>
      'EKG-Ergebnisse dienen ausschließlich der Gesundheitsorientierung.';

  @override
  String get ecgVariationSafety =>
      'Einzelmessungen werden durch Sitz, Bewegung und Umgebung beeinflusst und ersetzen keine ärztliche Diagnose. Suchen Sie bei Beschwerden zeitnah medizinische Hilfe.';

  @override
  String get ecgBasicOnly =>
      'Für diese Messung wurden nur grundlegende EKG-Daten zurückgegeben.';

  @override
  String get measurementIndicators => 'Messindikatoren';

  @override
  String get riskIndicatorsMissing =>
      'Der Ring hat für diese Messung keine Risikoindikatoren zurückgegeben.';

  @override
  String get riskAnalysisTitle => 'Risikoanalyse';

  @override
  String get watchAlgorithmReference =>
      'Die folgenden Werte stammen aus dem Algorithmus des Rings und dienen nur zur Orientierung bei Gesundheitstrends.';

  @override
  String get ecgHealthReport => 'EKG-Gesundheitsbericht';

  @override
  String get brandedEcgReport => 'Say Ring · EKG-Gesundheitsbericht';

  @override
  String get ecgReportSafety =>
      'Hinweis: Dieser Bericht basiert auf Messdaten des Rings. Er dient nur zur Gesundheitsorientierung und ersetzt keine ärztliche Diagnose.';

  @override
  String get installedWatchFaces => 'Installierte Anzeigestile';

  @override
  String get switchInstalledWatchFace =>
      'Wechseln Sie zwischen den bereits auf Ihrem Ring gespeicherten Anzeigestilen.';

  @override
  String get useSelectedWatchFace => 'Verwenden';

  @override
  String get downloadUseWatchFace => 'Zum Herunterladen und Verwenden antippen';

  @override
  String get photoWatchFaceHint =>
      'Wählen Sie ein scharfes Foto, prüfen Sie die Vorschau und übertragen Sie es dann auf Ihren Ring.';

  @override
  String get timeDisplayPosition => 'Position der Uhrzeit';

  @override
  String get transferSetWatchFace => 'Übertragen und als Anzeigestil festlegen';

  @override
  String get watchTransferKeepNear =>
      'Halten Sie den Ring während der Übertragung nahe am Telefon und bleiben Sie auf dieser Seite.';

  @override
  String get callMediaAudio => 'Anruf- und Medienaudio';

  @override
  String get useCelsius => 'Celsius verwenden';

  @override
  String get sosContactHint =>
      'Wird SOS auf dem Ring ausgelöst, wird zuerst die hier ausgewählte Person kontaktiert. Wählen Sie ein Familienmitglied, mit dem Sie regelmäßig Kontakt haben.';

  @override
  String get noHealthAssessments =>
      'Für diesen Ring sind keine einstellbaren ergänzenden Gesundheitsbewertungen verfügbar.';

  @override
  String get modelFeaturesVary =>
      'Die unterstützten Funktionen unterscheiden sich je nach Modell. Die App zeigt nur Funktionen an, die für den verbundenen Ring verfügbar sind.';

  @override
  String get assessmentEnabledHint =>
      'Nach dem Aktivieren liefert der Ring Informationen zu täglichen Trends.';

  @override
  String get assessmentSafety =>
      'Ergänzende Bewertungen dienen der täglichen Gesundheitsorientierung, nicht der Diagnose oder Behandlung.';

  @override
  String get autoMonitorIntervalHint =>
      'Nach dem Aktivieren misst der Ring automatisch im eingestellten Intervall.';

  @override
  String get watchHeartRateAlert => 'Herzfrequenzwarnung des Rings';

  @override
  String get sustainedLimitWatchAlert =>
      'Der Ring warnt Sie, wenn der Wert länger über der Grenze bleibt.';

  @override
  String get ecgWaveformTitle => 'EKG-Kurve';

  @override
  String get ecgWaveformMissing =>
      'Für diese Messung wurde keine gültige EKG-Kurve zurückgegeben.';

  @override
  String get ecgElectrodeHint =>
      'Herzfrequenz- und HRV-Ergebnisse bleiben verfügbar. Berühren Sie bei der nächsten Messung durchgehend die Elektrode des Rings.';

  @override
  String get screenAutoTimeHint =>
      'Der Ring passt dies automatisch an die Uhrzeit an.';

  @override
  String get raiseWristScreenHint =>
      'Das Display leuchtet auf, wenn Sie das Handgelenk anheben.';

  @override
  String get watchHighHeartRate => 'Warnung bei hoher Herzfrequenz';

  @override
  String get watchThresholdHint =>
      'Der Ring warnt Sie, sobald die Grenze erreicht wird.';

  @override
  String get watchMeasurementSafety =>
      'Messungen dienen nur der Gesundheitsorientierung, nicht der Diagnose oder Behandlung.';

  @override
  String get healthDataExplanation => 'Informationen zu Gesundheitsdaten';

  @override
  String get trendUnavailable => 'Trends sind vorübergehend nicht verfügbar.';

  @override
  String get recentData => 'Aktuelle Daten';

  @override
  String get trendReferenceOnly =>
      'Trends dienen nur der täglichen Gesundheitsorientierung.';

  @override
  String get trendVariationSafety =>
      'Einzelne und zeitliche Veränderungen können durch Sitz, Bewegung und Umgebung beeinflusst werden und ersetzen keine ärztliche Diagnose.';

  @override
  String get watchFaceDownloadHint =>
      'Nach dem Download wird der Anzeigestil auf Ihren Ring übertragen. Halten Sie den Ring dabei nahe am Telefon und bleiben Sie auf dieser Seite.';

  @override
  String get refreshWatchFaces => 'Anzeigestile aktualisieren';

  @override
  String get openTestFlight => 'TestFlight öffnen';

  @override
  String get articlesEmpty =>
      'In dieser Kategorie sind noch keine Artikel verfügbar.';

  @override
  String get articlesUnavailable =>
      'Die Gesundheitsbibliothek konnte nicht geladen werden.';

  @override
  String get articleContentUnavailable =>
      'Der Artikelinhalt ist noch nicht verfügbar.';

  @override
  String get imageUnavailable => 'Das Bild konnte nicht geladen werden.';

  @override
  String get allowNotifications => 'Mitteilungen erlauben';

  @override
  String get updateNow => 'Jetzt aktualisieren';

  @override
  String get analysisConsentUnavailable =>
      'Die Gesundheitsanalyse ist noch nicht verfügbar. Vorhandene Berichte bleiben zugänglich.';

  @override
  String get analysisReadAgree =>
      'Ich habe die obigen Informationen zur Gesundheitsanalyse gelesen und stimme zu.';

  @override
  String get agreeContinue => 'Zustimmen und fortfahren';

  @override
  String get notGrantNow => 'Jetzt nicht';

  @override
  String get analysisConsentSaved =>
      'Einwilligung zur Gesundheitsanalyse gespeichert.';

  @override
  String get withdrawAnalysisConsent =>
      'Einwilligung zur Gesundheitsanalyse widerrufen?';

  @override
  String get withdrawAnalysisExplanation =>
      'Es werden keine neuen ausführlichen Berichte erstellt. Vorhandene, nicht erstattete Berichte bleiben zugänglich.';

  @override
  String get confirmWithdraw => 'Widerruf bestätigen';

  @override
  String get analysisConsentWithdrawn =>
      'Einwilligung zur Gesundheitsanalyse widerrufen.';

  @override
  String get consentGrantedHint =>
      'Einwilligung erteilt. Sie können sie jederzeit widerrufen.';

  @override
  String get consentNeededHint =>
      'Vor einem ausführlichen Bericht ist eine gesonderte Einwilligung erforderlich.';

  @override
  String get withdraw => 'Widerrufen';

  @override
  String get reportHistory => 'Berichtsverlauf';

  @override
  String get saving => 'Wird gespeichert …';

  @override
  String get pauseWorkout => 'Training pausieren';

  @override
  String get resumeWorkout => 'Training fortsetzen';

  @override
  String get finishWorkout => 'Training beenden';

  @override
  String get watchDistance => 'Distanz des Rings';

  @override
  String get watchSteps => 'Schritte des Rings';

  @override
  String get liveHeartRate => 'Aktuelle Herzfrequenz';

  @override
  String get watchCalories => 'Kalorien des Rings';

  @override
  String get connectForWorkout =>
      'Verbinden Sie zuerst Ihren Ring auf der Geräteseite. Ihr Ring zeichnet das Training auf.';

  @override
  String latestVersion(String version) {
    return 'Sie verwenden die neueste Version: V$version';
  }

  @override
  String workoutPaused(String mode) {
    return '$mode pausiert';
  }

  @override
  String workoutInProgress(String mode) {
    return '$mode läuft';
  }

  @override
  String workoutReady(String mode) {
    return 'Bereit für $mode';
  }

  @override
  String startWorkout(String mode) {
    return '$mode starten';
  }

  @override
  String finishOtherWorkout(String mode) {
    return 'Beenden Sie zuerst $mode';
  }

  @override
  String workoutDetails(String mode) {
    return 'Details zu $mode';
  }

  @override
  String stepCount(int count) {
    return '$count Schritte';
  }

  @override
  String get globalShopPricePending => 'Preis noch nicht bestätigt';

  @override
  String get shopPlaceAndPay => 'Kostenpflichtig bestellen';

  @override
  String get shopUseAddress => 'Speichern und verwenden';

  @override
  String get shopPasteAddress => 'Adresse einfügen';

  @override
  String get shopPasteHelp =>
      'Kopieren Sie Name, Mobilnummer und vollständige Adresse zusammen oder geben Sie sie unten ein.';

  @override
  String get shopRegion => 'Provinz / Stadt / Bezirk';

  @override
  String get shopRegionManual => 'Manuell eingeben';

  @override
  String get shopRegionSearch => 'Stadt oder Bezirk suchen';

  @override
  String get shopStreetHint => 'Straße, Haus- und Wohnungsnummer';

  @override
  String get shopIntlPhone => 'Nummer mit Landesvorwahl eingeben';

  @override
  String get shopNoMatches => 'Keine passenden Produkte';

  @override
  String get shopResetFilters => 'Filter löschen';

  @override
  String get shopSoldOut => 'Ausverkauft';

  @override
  String get shopDecrease => 'Menge verringern';

  @override
  String get shopIncrease => 'Menge erhöhen';

  @override
  String get shopContinuePayment => 'Weiter zur Zahlung';

  @override
  String get shopInvalidPoints =>
      'Gib einen nicht negativen Betrag mit bis zu zwei Nachkommastellen ein.';

  @override
  String get shopSubtotal => 'Zwischensumme';

  @override
  String get shopOptions => 'Gutscheine, Punkte und Notiz';

  @override
  String get globalShopLoadMore => 'Mehr laden';

  @override
  String get globalShopReadOnly =>
      'Hier können Sie Produkte ansehen. Bestellungen sind in dieser Region noch nicht möglich.';

  @override
  String get appName => 'Say Ring';

  @override
  String get searchingNearby => 'Ringe in der Nähe werden gesucht';

  @override
  String get noDevices => 'Keine Geräte gefunden';

  @override
  String get selectWatch => 'Name und Signal prüfen, dann den Ring auswählen';

  @override
  String get searchingHint =>
      'Suche läuft. Die Signalstärke wird aktualisiert, die Liste bleibt stabil.';

  @override
  String get activateWatch =>
      'Ring zum Aktivieren laden und neben das Telefon legen';

  @override
  String get checkWatchConnection =>
      'Halten Sie den Ring wach und in der Nähe und erlauben Sie den Bluetooth-Zugriff. Ist er mit einem anderen Smartphone oder einer Ring-App verbunden, trennen Sie dort die Verbindung und suchen Sie erneut.';

  @override
  String get running => 'Laufen';

  @override
  String get indoorRunning => 'Indoor-Laufen';

  @override
  String get walking => 'Gehen';

  @override
  String get cycling => 'Radfahren';

  @override
  String get indoorCycling => 'Indoor-Radfahren';

  @override
  String get basketball => 'Basketball';

  @override
  String get football => 'Fußball';

  @override
  String get badminton => 'Badminton';

  @override
  String get swimming => 'Schwimmen';

  @override
  String get jumpRope => 'Seilspringen';

  @override
  String get yoga => 'Yoga';

  @override
  String get hiking => 'Wandern';

  @override
  String get mountaineering => 'Bergsteigen';

  @override
  String get todayActivity => 'Heutige Aktivität';

  @override
  String get dailyActivityGoalHint =>
      'Bleiben Sie auf dem Weg zu Ihren Tageszielen';

  @override
  String metricAnalysis(String metric) {
    return '$metric-Analyse';
  }

  @override
  String metricAllData(String metric) {
    return 'Alle $metric-Daten';
  }

  @override
  String metricMeasurement(String metric) {
    return '$metric messen';
  }

  @override
  String metricCalibration(String metric) {
    return '$metric kalibrieren';
  }

  @override
  String metricDetails(String metric) {
    return '$metric-Details';
  }

  @override
  String get add => 'Hinzufügen';

  @override
  String get endTime => 'Endzeit';

  @override
  String get reminderInterval => 'Erinnerungsintervall';

  @override
  String get reminderName => 'Name der Erinnerung';

  @override
  String get repeat => 'Wiederholen';

  @override
  String get addAlarm => 'Wecker hinzufügen';

  @override
  String get alarmTime => 'Alarmzeit';

  @override
  String get enableAlarm => 'Wecker aktivieren';

  @override
  String get emergencyContact => 'SOS-Notfallkontakt';

  @override
  String get selectEmergencyContact => 'SOS-Kontakt auswählen';

  @override
  String get confirmEmergencyContact => 'Als SOS-Kontakt festlegen';

  @override
  String get addWorldClock => 'Weltuhr hinzufügen';

  @override
  String get autoBrightness => 'Automatische Helligkeit';

  @override
  String get raiseToWake => 'Zum Aktivieren anheben';

  @override
  String get activeTime => 'Aktive Zeit';

  @override
  String get saveSettings => 'Einstellungen speichern';

  @override
  String get helpFeedback => 'Hilfe und Feedback';

  @override
  String get issueType => 'Problemtyp';

  @override
  String get issueDescription => 'Beschreibung';

  @override
  String get describeIssue =>
      'Beschreiben Sie das Problem und die Schritte zum Wiederholen';

  @override
  String get contactOptional => 'Kontaktangaben (optional)';

  @override
  String get phoneOrEmail => 'Telefonnummer oder E-Mail';

  @override
  String get call => 'Anrufen';

  @override
  String get addContact => 'Kontakt hinzufügen';

  @override
  String get contactName => 'Name';

  @override
  String get contactPhone => 'Telefonnummer';

  @override
  String get cart => 'Warenkorb';

  @override
  String get searchProducts => 'Produkte suchen';

  @override
  String get selectVariant => 'Option auswählen';

  @override
  String get variant => 'Optionen';

  @override
  String get buyNow => 'Jetzt kaufen';

  @override
  String get cartEmpty => 'Ihr Warenkorb ist leer';

  @override
  String get returnShop => 'Zurück zum Shop';

  @override
  String get selectAll => 'Alle auswählen';

  @override
  String get checkout => 'Zur Kasse';

  @override
  String get clearCart => 'Warenkorb leeren?';

  @override
  String get clearCartHint => 'Alle Artikel im Warenkorb werden entfernt.';

  @override
  String get viewOrder => 'Bestellung ansehen';

  @override
  String get confirmOrder => 'Bestellung bestätigen';

  @override
  String get productInfo => 'Produktinformationen';

  @override
  String get orderNote => 'Anmerkung';

  @override
  String get noteToSeller => 'Nachricht an den Verkäufer';

  @override
  String get paymentCheckout => 'Zahlung';

  @override
  String get orderTotal => 'Bestellsumme';

  @override
  String get selectPayment => 'Zahlungsart auswählen';

  @override
  String get refreshOrder => 'Bestellstatus aktualisieren';

  @override
  String get viewMyOrders => 'Meine Bestellungen ansehen';

  @override
  String get backToProduct => 'Zurück zum Produkt';

  @override
  String get newAddress => 'Adresse hinzufügen';

  @override
  String get recipient => 'Empfänger';

  @override
  String get province => 'Bundesland / Provinz';

  @override
  String get district => 'Bezirk / Landkreis';

  @override
  String get streetAddress => 'Straße und Hausnummer';

  @override
  String get defaultAddress => 'Als Standardadresse festlegen';

  @override
  String get shippingInfo => 'Versandinformationen';

  @override
  String get restorePurchases => 'Käufe wiederherstellen';

  @override
  String get paymentMethod => 'Zahlungsart';

  @override
  String get refresh => 'Aktualisieren';

  @override
  String get useWatchFace => 'Diesen Anzeigestil verwenden?';

  @override
  String get downloadAndUse => 'Herunterladen und verwenden';

  @override
  String get watchFaceFailed => 'Anzeigestil konnte nicht eingestellt werden';

  @override
  String get statusNormal => 'Normal';

  @override
  String get statusRecorded => 'Erfasst';

  @override
  String get statusAttention => 'Wert prüfen';

  @override
  String get statusOutOfRange => 'Außerhalb Referenz';

  @override
  String get statusLow => 'Niedrig';

  @override
  String get statusHigh => 'Hoch';

  @override
  String get careInviteHint =>
      'Laden Sie ein Say Ring-Konto per E-Mail oder internationaler Telefonnummer ein.';

  @override
  String get careSharingHint =>
      'Nur ausgewählte Messwerte werden geteilt. Sie können die Freigabe jederzeit beenden.';

  @override
  String get carePending => 'Ausstehend';

  @override
  String get careActive => 'Aktiv';

  @override
  String get careClosed => 'Beendet';

  @override
  String get accept => 'Annehmen';

  @override
  String get decline => 'Ablehnen';

  @override
  String get stopSharing => 'Freigabe beenden';

  @override
  String get sharedMeasurements => 'Geteilte Messwerte';

  @override
  String get invitationSent => 'Einladung gesendet';

  @override
  String get invalidCareContact =>
      'Geben Sie eine E-Mail-Adresse oder Telefonnummer mit Ländervorwahl ein.';

  @override
  String get carePermissionDenied =>
      'Dieser Messwert wurde nicht für Sie freigegeben.';

  @override
  String get reload => 'Neu laden';

  @override
  String get applyAfterSales => 'Kundendienst anfordern';

  @override
  String get analysisConsent => 'Einwilligung zur Gesundheitsanalyse';

  @override
  String get workoutRecords => 'Trainingsverlauf';

  @override
  String get startTime => 'Startzeit';

  @override
  String get addCare => 'Angehörigen hinzufügen';

  @override
  String get confirmReceipt => 'Erhalt bestätigen';

  @override
  String get personalInfo => 'Persönliche Angaben';

  @override
  String get deliveryAddresses => 'Lieferadressen';

  @override
  String get readAgain => 'Erneut lesen';

  @override
  String get smsCode => 'SMS-Bestätigungscode';

  @override
  String get watchFaceShop => 'Shop für Anzeigestile';

  @override
  String get selectCity => 'Stadt auswählen';

  @override
  String get city => 'Stadt';

  @override
  String get confirm => 'Bestätigen';

  @override
  String get productDetails => 'Produktdetails';

  @override
  String get clear => 'Leeren';

  @override
  String get settings => 'Einstellungen';

  @override
  String get goals => 'Ziele';

  @override
  String get send => 'Senden';

  @override
  String get typeMessage => 'Nachricht eingeben…';

  @override
  String get devicesFound => 'Geräte gefunden';

  @override
  String get connect => 'Verbinden';

  @override
  String get searchAgain => 'Erneut suchen';

  @override
  String get searchRecovery =>
      'Ring in der Nähe, aber nicht gefunden? Wiederherstellbare Ringe anzeigen.';

  @override
  String get findSystemPairedRings => 'Wiederherstellbare Ringe';

  @override
  String get findSystemPairedRingsHint =>
      'Wähle einen gekoppelten oder zuvor verbundenen Ring.';

  @override
  String get systemPairedDevice => 'Wiederherstellbar';

  @override
  String get deviceName => 'Gerätename';

  @override
  String get deviceModel => 'Gerätemodell';

  @override
  String get connectionStatus => 'Verbindungsstatus';

  @override
  String get firmwareVersion => 'Firmware-Version';

  @override
  String get watchBattery => 'Ringakku';

  @override
  String get chargingStatus => 'Ladestatus';

  @override
  String get messageDetails => 'Nachrichtendetails';

  @override
  String get dailySummary => 'Tagesübersicht';

  @override
  String get remoteMemberData => 'Daten des Angehörigen';

  @override
  String get ecgWaveformUnavailable => 'Keine EKG-Kurve verfügbar';

  @override
  String get orderDetails => 'Bestelldetails';

  @override
  String get viewShipping => 'Sendung verfolgen';

  @override
  String get measureAgain => 'Erneut messen';

  @override
  String get checkPaymentStatus => 'Zahlungsstatus prüfen';

  @override
  String get deleteAccount => 'Konto löschen';

  @override
  String get confirmDeleteAccountTitle => 'Konto wirklich löschen?';

  @override
  String get deleteAccountHint =>
      'Ihr Konto wird sofort deaktiviert und Sie werden abgemeldet. Zugehörige Daten sollen nach 7 Tagen gelöscht werden, soweit keine gesetzliche Aufbewahrungspflicht besteht.';

  @override
  String get confirmDelete => 'Löschung bestätigen';

  @override
  String get exit => 'Beenden';

  @override
  String get nickname => 'Spitzname';

  @override
  String get gender => 'Geschlecht';

  @override
  String get birthDate => 'Geburtsdatum';

  @override
  String get heightCm => 'Größe (cm)';

  @override
  String get weightKg => 'Gewicht (kg)';

  @override
  String get choose => 'Auswählen';

  @override
  String get connectWatchToUse => 'Zur Nutzung einen Ring verbinden';

  @override
  String get selectPhoto => 'Foto auswählen';

  @override
  String get saved => 'Gespeichert';

  @override
  String get saveChanges => 'Änderungen speichern';

  @override
  String get notificationsOff => 'Systemmitteilungen sind deaktiviert';

  @override
  String get privacyAgreement => 'Datenschutzrichtlinie';

  @override
  String get appPermissions => 'App-Berechtigungen';

  @override
  String get openSystemSettings => 'System-App-Einstellungen öffnen';

  @override
  String get monitoringHint =>
      'Nach dem Verbinden werden die für diesen Ring verfügbaren Einstellungen angezeigt.';

  @override
  String get previewUnavailable => 'Vorschau nicht verfügbar';

  @override
  String get distance => 'Entfernung';

  @override
  String get calories => 'Kalorien';

  @override
  String get healthProfile => 'Gesundheitsprofil';

  @override
  String get photoWatchFace => 'Fotoanzeige';

  @override
  String get cameraRemote => 'Kamera-Fernbedienung';

  @override
  String get phoneCalls => 'Anrufe';

  @override
  String get contacts => 'Kontakte';

  @override
  String get notifications => 'Mitteilungen';

  @override
  String get alarms => 'Wecker';

  @override
  String get weather => 'Wetter';

  @override
  String get worldClock => 'Weltuhr';

  @override
  String get healthReminders => 'Gesundheitserinnerungen';

  @override
  String get healthMonitoring => 'Gesundheitsüberwachung';

  @override
  String get healthAssessment => 'Gesundheitseinschätzung';

  @override
  String get screenDisplay => 'Anzeige';

  @override
  String get scanning => 'Suchen…';

  @override
  String get connecting => 'Verbinden…';

  @override
  String get waitingConfirmation => 'Warten auf Bestätigung';

  @override
  String get syncing => 'Synchronisieren…';

  @override
  String get measuring => 'Messung…';

  @override
  String get needsAttention => 'Aktion erforderlich';

  @override
  String get tapToOpen => 'Zum Öffnen tippen';

  @override
  String get deviceInfoHint => 'Geräteinformationen ansehen';

  @override
  String get connectionInstructions =>
      '1. Bluetooth aktivieren und Gerätezugriff erlauben.\n2. Ring laden und neben das Telefon legen.\n3. Geräte suchen antippen und Ihren Ring wählen.\n4. Den Ring in Telefonnähe lassen und warten, bis die App die Verbindung bestätigt.';

  @override
  String get syncNearbyHint =>
      'Ring beim Verbinden oder Synchronisieren ausreichend laden und nahe am Telefon halten.';

  @override
  String get invalidCode => 'Code prüfen und erneut versuchen';

  @override
  String get codeExpired =>
      'Dieser Code ist abgelaufen. Fordern Sie einen neuen an.';

  @override
  String get tooManyAttempts =>
      'Zu viele Versuche. Bitte warten und erneut versuchen.';

  @override
  String get readTerms =>
      'Lesen Sie zum Fortfahren die Nutzungsbedingungen und die Datenschutzrichtlinie';

  @override
  String verificationSentTo(String contact) {
    return 'Code gesendet an $contact';
  }

  @override
  String get addSmartDevice => 'Smart-Gerät hinzufügen';

  @override
  String get watchNearbyHint =>
      'Bluetooth aktivieren und Ring in die Nähe des Telefons bringen';

  @override
  String get startSearch => 'Geräte suchen';

  @override
  String get readingData => 'Daten werden gelesen…';

  @override
  String get readingCapabilities => 'Ringfunktionen werden geprüft…';

  @override
  String get capabilitiesHint =>
      'Es werden nur verfügbare Funktionen dieses Rings angezeigt';

  @override
  String get capabilitiesFailed =>
      'Ringfunktionen konnten nicht gelesen werden';

  @override
  String get keepWatchNear =>
      'Ring nahe am Telefon halten und erneut versuchen';

  @override
  String get personalizeWatch => 'Anzeige & Personalisierung';

  @override
  String get signInCloudHint => 'Für Cloud-Gesundheitsdienste anmelden';

  @override
  String get aiQuestion => 'Frage stellen';

  @override
  String get aiQuestionHint => 'Fragen zum Wohlbefinden';

  @override
  String get language => 'Sprache';

  @override
  String get signIn => 'Anmelden';

  @override
  String get signUp => 'Registrieren';

  @override
  String get signOut => 'Abmelden';

  @override
  String get email => 'E-Mail';

  @override
  String get phoneNumber => 'Telefonnummer';

  @override
  String get countryRegion => 'Land oder Region';

  @override
  String get password => 'Passwort';

  @override
  String get confirmPassword => 'Passwort bestätigen';

  @override
  String get verificationCode => 'Bestätigungscode';

  @override
  String get sendCode => 'Code senden';

  @override
  String get forgotPassword => 'Passwort vergessen?';

  @override
  String get resetPassword => 'Passwort zurücksetzen';

  @override
  String get createAccount => 'Konto erstellen';

  @override
  String get continueAction => 'Weiter';

  @override
  String get back => 'Zurück';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get save => 'Speichern';

  @override
  String get retry => 'Erneut versuchen';

  @override
  String get loading => 'Wird geladen…';

  @override
  String get pleaseWait => 'Bitte warten…';

  @override
  String get emailOrPhone => 'E-Mail oder Telefonnummer';

  @override
  String get enterEmail => 'E-Mail-Adresse eingeben';

  @override
  String get enterPhone => 'Telefonnummer eingeben';

  @override
  String get enterPassword => 'Passwort eingeben';

  @override
  String get passwordRequirement =>
      'Mindestens 8 Zeichen. Bis zu 72 englische Buchstaben oder Ziffern; bei anderen Zeichen weniger.';

  @override
  String get passwordMismatch => 'Passwörter stimmen nicht überein';

  @override
  String get invalidEmail => 'Gültige E-Mail-Adresse eingeben';

  @override
  String get invalidPhone => 'Ländervorwahl und Telefonnummer prüfen';

  @override
  String get codeSent => 'Code gesendet. Bitte Nachrichten prüfen.';

  @override
  String get codeRequired => 'Bestätigungscode eingeben';

  @override
  String get consentRequired =>
      'Bitte Nutzungsbedingungen und Datenschutzrichtlinie lesen und akzeptieren';

  @override
  String get agreeToTerms => 'Ich habe gelesen und akzeptiere';

  @override
  String get termsOfService => 'Nutzungsbedingungen';

  @override
  String get privacyPolicy => 'Datenschutzrichtlinie';

  @override
  String get registrationUnavailable =>
      'Registrierung derzeit nicht verfügbar. Bitte später erneut versuchen.';

  @override
  String get loginFailed =>
      'Anmeldung fehlgeschlagen. Bitte Angaben prüfen und erneut versuchen.';

  @override
  String get accountAlreadyExists =>
      'Dieses Konto besteht bereits. Bitte anmelden.';

  @override
  String get networkUnavailable =>
      'Internetverbindung prüfen und erneut versuchen';

  @override
  String get serviceUnavailable =>
      'Diese Funktion ist vorübergehend nicht verfügbar. Bitte später erneut versuchen.';

  @override
  String get accountCreated => 'Ihr Konto ist bereit';

  @override
  String get passwordReset => 'Passwort aktualisiert';

  @override
  String get haveAccount => 'Bereits ein Konto?';

  @override
  String get noAccount => 'Neu bei Say Ring?';

  @override
  String get showPassword => 'Passwort anzeigen';

  @override
  String get hidePassword => 'Passwort ausblenden';

  @override
  String get selectCountry => 'Land oder Region auswählen';

  @override
  String get registrationMethod => 'Registrieren mit';

  @override
  String get changeLanguageFailed =>
      'Sprache konnte nicht gespeichert werden. Bitte erneut versuchen.';

  @override
  String get health => 'Gesundheit';

  @override
  String get device => 'Gerät';

  @override
  String get profile => 'Ich';

  @override
  String get healthData => 'Gesundheitsdaten';

  @override
  String get allData => 'Alle Daten';

  @override
  String get healthRecords => 'Gesundheitsverlauf';

  @override
  String get workoutsAndRecords => 'Training und Verlauf';

  @override
  String get healthDisclaimer =>
      'Messwerte dienen nur der allgemeinen Gesundheitsorientierung. Wenden Sie sich bei Beschwerden an medizinisches Fachpersonal.';

  @override
  String get healthSafetyAdvice =>
      'Bei Brustbeschwerden, starker Atemnot oder Ohnmacht sofort den Rettungsdienst rufen. Nicht auf eine weitere Messung warten.';

  @override
  String get defaultUser => 'Say Ring-Nutzer';

  @override
  String get messages => 'Nachrichten';

  @override
  String get aiAssistant => 'Gesundheitsfragen';

  @override
  String get askNow => 'Jetzt fragen';

  @override
  String get remoteCare => 'Fürsorge für Angehörige';

  @override
  String get healthLibrary => 'Gesundheitswissen';

  @override
  String get healthAlerts => 'Gesundheitshinweise';

  @override
  String get shop => 'Shop';

  @override
  String get connectWatch => 'Ring verbinden';

  @override
  String get addDevice => 'Gerät hinzufügen';

  @override
  String get connectWatchForData =>
      'Verbinden Sie Ihren Ring, um unterstützte Gesundheitsdaten zu sehen';

  @override
  String get noHealthData => 'Noch keine Gesundheitsdaten vorhanden';

  @override
  String get noData => 'Noch keine Daten';

  @override
  String get connected => 'Verbunden';

  @override
  String get notConnected => 'Nicht verbunden';

  @override
  String get online => 'Online';

  @override
  String get syncData => 'Daten synchronisieren';

  @override
  String get syncComplete => 'Daten synchronisiert';

  @override
  String get syncUpToDate => 'Aktuell, keine neuen Daten';

  @override
  String get syncFailedTryAgain =>
      'Synchronisierung fehlgeschlagen. Halten Sie den Ring nah am Telefon und versuchen Sie es erneut.';

  @override
  String get disconnect => 'Trennen';

  @override
  String get findWatch => 'Ring suchen';

  @override
  String get watchFaces => 'Anzeigestile';

  @override
  String get deviceFeatures => 'Gerätefunktionen';

  @override
  String get aboutDevice => 'Über das Gerät';

  @override
  String get connectionHelp => 'Hilfe zur Verbindung';

  @override
  String get searchNearbyWatch => 'Say Ring in der Nähe suchen und verbinden';

  @override
  String get useWatch =>
      'Dieser Ring unterstützt diese Einstellung derzeit nicht in der App';

  @override
  String get myOrders => 'Meine Bestellungen';

  @override
  String get all => 'Alle';

  @override
  String get awaitingPayment => 'Zu bezahlen';

  @override
  String get awaitingShipment => 'Zu versenden';

  @override
  String get awaitingDelivery => 'Zu erhalten';

  @override
  String get afterSales => 'Rückgabe & Hilfe';

  @override
  String get careMembers => 'Angehörige';

  @override
  String get unitSettings => 'Einheiten';

  @override
  String get unitSettingsHint =>
      'Einheiten für Entfernung, Temperatur und mehr wählen';

  @override
  String get myServices => 'Meine Dienste';

  @override
  String get accountSettings => 'Kontoeinstellungen';

  @override
  String get editProfile => 'Profil bearbeiten';

  @override
  String get permissions => 'Berechtigungen';

  @override
  String get feedback => 'Feedback';

  @override
  String get customerService => 'Kundenservice';

  @override
  String get aboutApp => 'Über Say Ring';

  @override
  String get security => 'Kontosicherheit';

  @override
  String get goToSettings => 'Einstellungen öffnen';

  @override
  String get close => 'Schließen';

  @override
  String get view => 'Ansehen';

  @override
  String get checkUpdates => 'Nach Updates suchen';

  @override
  String get onlineUpdate => 'App-Update';

  @override
  String get updateRequired => 'Zum Fortfahren aktualisieren';

  @override
  String get updateReady => 'Ein Update ist verfügbar';

  @override
  String get preparingUpdate => 'Sicheres Update wird vorbereitet…';

  @override
  String get openingUpdate => 'Systemaktualisierung wird geöffnet…';

  @override
  String get updateAppStore => 'Im App Store aktualisieren';

  @override
  String get updateStore => 'Im App-Store aktualisieren';

  @override
  String get downloadAndInstall => 'Sicher herunterladen und installieren';

  @override
  String get gettingReady => 'Wird geladen…';

  @override
  String get enableNotifications => 'Say Ring-Mitteilungen aktivieren';

  @override
  String get notificationExplanation =>
      'Erhalten Sie Gesundheitshinweise und Einladungen. Gesundheitswerte erscheinen nicht auf dem Sperrbildschirm. Mitteilungen lassen sich in den Systemeinstellungen deaktivieren.';

  @override
  String get notNow => 'Nicht jetzt';

  @override
  String get enable => 'Aktivieren';

  @override
  String get newCareRequest => 'Neue Anfrage zur Fürsorge';

  @override
  String get dismissHealthAlert => 'Gesundheitshinweis schließen';

  @override
  String get dismissCareAlert => 'Fürsorgehinweis schließen';

  @override
  String get bloodPressure => 'Blutdruck';

  @override
  String get heartRate => 'Herzfrequenz';

  @override
  String get bloodOxygen => 'Blutsauerstoff';

  @override
  String get bloodGlucose => 'Blutzucker';

  @override
  String get bodyTemperature => 'Hauttemperatur';

  @override
  String get ecg => 'EKG';

  @override
  String get hrv => 'HRV';

  @override
  String get stress => 'Stress';

  @override
  String get bodyComposition => 'Körperzusammensetzung';

  @override
  String get bloodComposition => 'Blutzusammensetzung';

  @override
  String get sleep => 'Schlaf';

  @override
  String get steps => 'Schritte';

  @override
  String get workouts => 'Training';

  @override
  String welcome(String name) {
    return 'Hallo, $name';
  }

  @override
  String resendCode(int seconds) {
    return 'Erneut senden in ${seconds}s';
  }

  @override
  String memberId(String id) {
    return 'Mitglieds-ID: $id';
  }

  @override
  String unreadMessages(int count) {
    return 'Nachrichten, $count ungelesen';
  }

  @override
  String recordCount(int count) {
    return '$count Einträge';
  }

  @override
  String memberCount(int count) {
    return '$count Mitglieder';
  }

  @override
  String versionBuild(String version, int build) {
    return 'V$version · Build $build';
  }

  @override
  String get globalShopBrowseNotice =>
      'Sie können weiter stöbern. Bestellungen sind verfügbar, sobald Lieferung und Zahlung für Ihren Markt angeboten werden.';

  @override
  String get shopAccount => 'Shop-Konto';

  @override
  String get addToCart => 'In den Warenkorb';

  @override
  String get addedToCart => 'Zum Warenkorb hinzugefügt';

  @override
  String get quantity => 'Menge';

  @override
  String get inStock => 'Auf Lager';

  @override
  String get outOfStock => 'Ausverkauft oder nicht verfügbar';

  @override
  String get favorites => 'Favoriten';

  @override
  String get coupons => 'Gutscheine';

  @override
  String get points => 'Punkte';

  @override
  String get helpCenter => 'Hilfe';

  @override
  String get chooseDeliveryAddress => 'Lieferadresse auswählen';

  @override
  String get editAddress => 'Adresse bearbeiten';

  @override
  String get delete => 'Löschen';

  @override
  String get deleteAddressPrompt => 'Diese Adresse löschen?';

  @override
  String get postalCode => 'Postleitzahl';

  @override
  String get itemsSubtotal => 'Zwischensumme';

  @override
  String get discount => 'Rabatt';

  @override
  String get shippingFee => 'Versand';

  @override
  String get amountDue => 'Zu zahlender Betrag';

  @override
  String get placeOrder => 'Bestellung aufgeben';

  @override
  String get orderPlaced => 'Bestellung aufgegeben';

  @override
  String get orderSubmissionUncertain =>
      'Das Ergebnis ist noch nicht bestätigt. Prüfen Sie Meine Bestellungen, bevor Sie es erneut versuchen.';

  @override
  String get availableCoupons => 'Verfügbare Gutscheine';

  @override
  String get ownedCoupons => 'Meine Gutscheine';

  @override
  String get couponCode => 'Gutscheincode';

  @override
  String get redeem => 'Einlösen';

  @override
  String get claim => 'Abrufen';

  @override
  String get claimed => 'Abgerufen';

  @override
  String get pointsBalance => 'Punktestand';

  @override
  String get pointsUnavailable => 'Punktestand noch nicht verfügbar';

  @override
  String get marketUnavailable =>
      'Bestellungen sind für den gewählten Liefermarkt noch nicht verfügbar.';

  @override
  String get paymentUnavailable =>
      'Die Zahlung ist in der App derzeit nicht verfügbar. Warenkorb und bestehende Bestellungen bleiben erhalten.';

  @override
  String get orderNumber => 'Bestellung';

  @override
  String get orderDate => 'Erstellt';

  @override
  String get cancelOrder => 'Bestellung stornieren';

  @override
  String get cancelOrderPrompt => 'Diese unbezahlte Bestellung stornieren?';

  @override
  String get refundOnly => 'Nur Erstattung';

  @override
  String get returnRefund => 'Rücksendung und Erstattung';

  @override
  String get exchange => 'Umtausch';

  @override
  String get submitRequest => 'Anfrage senden';

  @override
  String get requestSubmitted => 'Anfrage gesendet';

  @override
  String get writeReview => 'Bewertung schreiben';

  @override
  String get submitReview => 'Bewertung senden';

  @override
  String get defaultVariant => 'Standardoption';

  @override
  String selectedItems(int count) {
    return '$count ausgewählt';
  }

  @override
  String get signInToShopHint =>
      'Melden Sie sich an, um Warenkorb, Adressen und Bestellungen zu verwalten.';

  @override
  String get checkoutPriceChanged =>
      'Der Gesamtbetrag hat sich geändert. Prüfen Sie den aktualisierten Betrag, bevor Sie fortfahren.';

  @override
  String get shopHelpIntro =>
      'Bestell-, Liefer- und Serviceoptionen richten sich nach den für Ihren Markt verfügbaren Diensten.';

  @override
  String get shopHelpOrdering => 'Warum kann ich nicht bestellen?';

  @override
  String get shopHelpOrderingAnswer =>
      'Bestellungen sind erst möglich, wenn Liefer- und Marktdienste verfügbar sind. Sie können Produkte im Warenkorb behalten und es später erneut versuchen.';

  @override
  String get shopHelpPayment => 'Wie wird die Zahlung bestätigt?';

  @override
  String get shopHelpPaymentAnswer =>
      'Eine Bestellung gilt erst als bezahlt, wenn der Zahlungsanbieter dies bestätigt. Geben Sie während der Bestätigung keine weitere Bestellung auf.';

  @override
  String get shopHelpAfterSales =>
      'Wie beantrage ich Unterstützung nach dem Kauf?';

  @override
  String get shopHelpAfterSalesAnswer =>
      'Öffnen Sie eine berechtigte Bestellung, wählen Sie Support anfordern, prüfen Sie den Erstattungsbetrag und senden Sie Ihren Grund.';

  @override
  String get noOrders => 'Noch keine Bestellungen';

  @override
  String get noFavorites => 'Noch keine Favoriten';

  @override
  String get noCoupons => 'Keine Gutscheine verfügbar';

  @override
  String get selectItemsToContinue =>
      'Wählen Sie mindestens einen verfügbaren Artikel aus.';

  @override
  String get noCoupon => 'Keinen Gutschein verwenden';

  @override
  String get pointsToUse => 'Einzulösender Punktewert';

  @override
  String get refreshOrderTotal => 'Gesamtbetrag aktualisieren';

  @override
  String get chooseAddressForTotal =>
      'Wählen Sie eine Adresse, um den aktuellen Gesamtbetrag zu erhalten.';

  @override
  String get requiredField => 'Dieses Feld ist erforderlich.';

  @override
  String get invalidInternationalPhone =>
      'Geben Sie eine gültige Telefonnummer mit Landesvorwahl ein.';

  @override
  String get invalidCouponCode =>
      'Geben Sie einen gültigen Code mit 4–32 Buchstaben, Zahlen, Bindestrichen oder Unterstrichen ein.';

  @override
  String get unavailable => 'Nicht verfügbar';

  @override
  String get orderItemsUnavailable =>
      'Artikelangaben sind für diese ältere Bestellung nicht verfügbar.';

  @override
  String get orderCompleted => 'Abgeschlossen';

  @override
  String get orderCancelled => 'Storniert';

  @override
  String get orderRefunded => 'Erstattet';

  @override
  String get orderStatusPending => 'In Bearbeitung';

  @override
  String get legacyOrderReadOnly =>
      'Diese ältere Bestellung kann hier angesehen werden. Wenden Sie sich für Änderungen an den Support.';

  @override
  String get returnLogistics => 'Rücksendung';

  @override
  String get carrier => 'Versanddienstleister';

  @override
  String get trackingNumber => 'Sendungsnummer';

  @override
  String get noShippingUpdates => 'Noch keine Versandaktualisierungen';

  @override
  String get waitingForReturn => 'Warten auf Rücksendung';

  @override
  String get requestRejected => 'Anfrage abgelehnt';

  @override
  String get requestProcessing => 'Anfrage wird bearbeitet';

  @override
  String get afterSalesUnavailable =>
      'Kein Artikel dieser Bestellung ist für Unterstützung nach dem Kauf berechtigt.';

  @override
  String get previewRequest => 'Anfragebetrag prüfen';

  @override
  String get problemPhotos => 'Problemfotos';

  @override
  String get afterSalePhotoHint =>
      'Optional. Bis zu 9 JPG-, PNG- oder WebP-Bilder mit je höchstens 10 MB.';

  @override
  String get addProblemPhotos => 'Fotos hinzufügen';

  @override
  String get chooseFromGallery => 'Aus Galerie auswählen';

  @override
  String get takePhoto => 'Foto aufnehmen';

  @override
  String get photoUploading => 'Wird hochgeladen…';

  @override
  String get photoUploaded => 'Hochgeladen';

  @override
  String get photoUploadFailed =>
      'Upload fehlgeschlagen. Erneut versuchen oder Foto entfernen.';

  @override
  String get photoServiceUnavailable =>
      'Fotos können derzeit nicht hinzugefügt werden. Sie können weiterhin eine Beschreibung senden.';

  @override
  String get removePhoto => 'Foto entfernen';

  @override
  String get photoTooLarge => 'Jedes Foto darf höchstens 10 MB groß sein.';

  @override
  String get photoFormatUnsupported =>
      'Wählen Sie ein JPG-, PNG- oder WebP-Bild.';

  @override
  String get photoReadFailed =>
      'Das Foto konnte nicht geladen werden. Bitte erneut versuchen.';

  @override
  String get afterSaleSubmissionUncertain =>
      'Das Ergebnis ist noch nicht bestätigt. Prüfen Sie den Bestellstatus oder wiederholen Sie dieselbe Anfrage.';

  @override
  String get requestDetails => 'Anfragedetails';

  @override
  String get afterSaleItems => 'Artikel in dieser Anfrage';

  @override
  String get afterSaleItemsUnavailable =>
      'Artikeldetails sind für diese Anfrage nicht verfügbar.';

  @override
  String get refundProgress => 'Erstattungsstatus';

  @override
  String get refundResultPending => 'Das Erstattungsergebnis wird bestätigt.';

  @override
  String get afterSaleItem => 'Serviceartikel';

  @override
  String get shareProduct => 'Produkt teilen';

  @override
  String get customerReviews => 'Kundenbewertungen';

  @override
  String stockCount(int count) {
    return '$count auf Lager';
  }

  @override
  String get articleFontSize => 'Textgröße';

  @override
  String get articleReadingSettings => 'Schriftgröße beim Lesen';

  @override
  String get articleTextStandard => 'Standard';

  @override
  String get articleTextLarge => 'Groß';

  @override
  String get articleTextExtraLarge => 'Sehr groß';

  @override
  String get articleReadingPreview =>
      'Wählen Sie eine angenehme Textgröße. Ihre Auswahl wird gespeichert.';

  @override
  String get articleBackToTop => 'Nach oben';

  @override
  String get articleViewImage => 'Bild vergrößern';

  @override
  String get articleImageZoomHint =>
      'Mit zwei Fingern zoomen und das Bild zum Verschieben ziehen.';

  @override
  String get articleFontSaveFailed =>
      'Die Textgröße wurde geändert, konnte aber nicht gespeichert werden.';

  @override
  String get articleTableHint =>
      'Zum Lesen der Tabelle nach links oder rechts wischen.';
}
