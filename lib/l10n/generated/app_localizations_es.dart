// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get workoutReadPartial =>
      'Se guardaron algunos entrenamientos. Actualiza más tarde para buscar el resto.';

  @override
  String get workoutReadIncomplete =>
      'La actualización no se completó. Tus entrenamientos guardados no se han modificado.';

  @override
  String get workoutReadFailed =>
      'No se pudieron actualizar los entrenamientos. Tus registros guardados no se han modificado.';

  @override
  String get savedActivity => 'Historial de actividad';

  @override
  String get activitySourceChanged =>
      'La cuenta o el anillo ha cambiado. Vuelve a abrir el historial.';

  @override
  String get noSavedWorkouts => 'Aún no hay entrenamientos guardados';

  @override
  String get unitsTemperature => 'Temperatura';

  @override
  String get unitKmLabel => 'Kilómetros (km)';

  @override
  String get unitMilesLabel => 'Millas (mi)';

  @override
  String get unitCelsiusLabel => 'Celsius (°C)';

  @override
  String get unitFahrenheitLabel => 'Fahrenheit (°F)';

  @override
  String get deviceSearchHelpTitle => '¿No encuentras el anillo?';

  @override
  String get deviceSearchHelpPower =>
      'Carga el anillo para activarlo, colócalo junto al teléfono y vuelve a buscar.';

  @override
  String get deviceSearchHelpAccess =>
      'Activa el Bluetooth y permite que Say Ring acceda al Bluetooth o a dispositivos cercanos. Activa la ubicación solo si el sistema lo solicita.';

  @override
  String get deviceSearchHelpOtherPhone =>
      'Si el anillo está conectado a otro teléfono o aplicación, desconéctalo allí antes de volver a buscar aquí.';

  @override
  String get deviceSearchHelpRebindIos =>
      '¿Ya estaba vinculado? Primero intenta reconectarlo desde Dispositivos. Solo si lo has desvinculado, necesitas añadirlo otra vez y sigue sin aparecer: selecciónalo en Ajustes → Bluetooth, pulsa Omitir dispositivo y vuelve a buscar aquí. Para la primera conexión, busca directamente en la aplicación.';

  @override
  String get deviceSearchHelpRebindAndroid =>
      '¿Ya estaba vinculado? Primero intenta reconectarlo desde Dispositivos. Solo si lo has desvinculado, necesitas añadirlo otra vez y sigue sin aparecer: selecciónalo en Ajustes → Bluetooth, pulsa Desvincular y vuelve a buscar aquí. Para la primera conexión, busca directamente en la aplicación.';

  @override
  String get careMemberIdLabel => 'ID de miembro';

  @override
  String get careContactLabel => 'Teléfono / correo';

  @override
  String get careMemberIdHint =>
      'Consulta el ID en la página de perfil de la otra persona.';

  @override
  String get careInvalidMemberId => 'Introduce un ID de miembro válido';

  @override
  String get careRequestSubmitted =>
      'Solicitud enviada. Pendiente de confirmación.';

  @override
  String get careAwaitingYourReview => 'Pendiente de tu confirmación';

  @override
  String get careAwaitingTheirReview => 'Pendiente de su confirmación';

  @override
  String get careCancelInvitation => 'Cancelar invitación';

  @override
  String get careNoFollowing => 'Aún no has añadido a nadie';

  @override
  String get careNoFollowers => 'Aún no tienes seguidores';

  @override
  String get careFollowing => 'Sigo a';

  @override
  String get careFollowers => 'Me siguen';

  @override
  String get careSummaryHint =>
      'Solo se muestran los datos de salud autorizados.';

  @override
  String get careViewHealth => 'Ver datos de salud';

  @override
  String get scanLocationTitle => 'Activa la ubicación';

  @override
  String get scanLocationHint =>
      'Activa la ubicación del teléfono y vuelve a esta página para buscar anillos cercanos.';

  @override
  String get scanPermissionTitle => 'Permite el acceso a dispositivos';

  @override
  String get scanPermissionHint =>
      'Concede los permisos necesarios en Ajustes y vuelve para buscar tu anillo.';

  @override
  String get loginProtectionTitle => 'Protección del inicio de sesión';

  @override
  String get verifyContactToReset =>
      'Verifica tu correo o teléfono para restablecer la contraseña.';

  @override
  String get workoutStartOnWatch =>
      'Este anillo aún no permite iniciar entrenamientos desde la app. Puedes seguir viendo la actividad y los entrenamientos sincronizados.';

  @override
  String get showMoreSports => 'Ver más';

  @override
  String get allSports => 'Todos los entrenamientos';

  @override
  String get collapseSports => 'Mostrar menos';

  @override
  String get wearRingPhoneStart => 'Ponte el anillo · Inicia en el teléfono';

  @override
  String get startWorkoutToday => 'Iniciar el entrenamiento de hoy';

  @override
  String get selectWorkoutPhoneHint =>
      'Elige el entrenamiento en el teléfono y mantén el anillo conectado';

  @override
  String get finishWorkoutConfirm => '¿Finalizar este entrenamiento?';

  @override
  String get finishLeaveWorkoutHint =>
      'Antes de salir, se detendrá el entrenamiento del anillo y se guardarán la duración y la ruta registradas.';

  @override
  String get finishAndLeave => 'Finalizar y salir';

  @override
  String get workoutRouteMissing =>
      'Esta sesión no tiene una ruta registrada por el teléfono. Los datos de entrenamiento del anillo siguen guardados.';

  @override
  String get workoutDuration => 'Duración del entrenamiento';

  @override
  String get workoutWatchHeartRate => 'Frecuencia cardíaca del anillo';

  @override
  String get messageSendFailed =>
      'No se pudo enviar. Comprueba tu conexión e inténtalo de nuevo.';

  @override
  String get noWatchShopHint =>
      '¿Necesitas otro dispositivo? Visita la tienda Say Ring.';

  @override
  String get notificationInAppHint =>
      'Los mensajes y avisos de no leídos siguen disponibles en la app. Activa las notificaciones para recibir a tiempo invitaciones de cuidado y alertas de salud.';

  @override
  String get healthAlertSafetyHint =>
      'Las alertas de salud ofrecen avisos oportunos, no diagnósticos médicos. Si sientes un malestar importante, busca atención médica pronto.';

  @override
  String get afterSalesService => 'Servicio posventa';

  @override
  String get afterSalesApplyHint =>
      'Selecciona el artículo e indica el motivo y el importe solicitado. Tras enviarlo, consulta el estado en tus pedidos.';

  @override
  String get afterSalesAlreadySubmitted =>
      'Ya se ha enviado una solicitud posventa para este artículo. Espera a que la revise el equipo de la tienda.';

  @override
  String get afterSalesType => 'Tipo de solicitud';

  @override
  String get requestedAmount => 'Importe solicitado';

  @override
  String get afterSalesReason => 'Motivo de la solicitud';

  @override
  String get describeProblem => 'Describe el problema';

  @override
  String get amountPaid => 'Importe pagado';

  @override
  String get orderDetailsLoadFailed =>
      'No se pudieron cargar los detalles del pedido. Inténtalo más tarde.';

  @override
  String get confirmItemReceived => '¿Has recibido los artículos?';

  @override
  String get confirmReceiptHint =>
      'Confirmar la recepción completará el pedido. No confirmes si aún no has recibido los artículos.';

  @override
  String get notConfirmYet => 'Todavía no';

  @override
  String get unitChangesHint =>
      'Los cambios de unidades se aplican de inmediato. Puede que tengas que configurarlas otra vez tras reinstalar la app.';

  @override
  String get goalSettingsTitle => 'Ajustes de objetivos';

  @override
  String get dailyStepGoalField => 'Objetivo diario de pasos (pasos)';

  @override
  String get dailyDistanceGoalField => 'Objetivo diario de distancia (km)';

  @override
  String get dailyCalorieGoalField => 'Objetivo diario de calorías (kcal)';

  @override
  String get saveGoals => 'Guardar objetivos';

  @override
  String get viewAccountAddresses => 'Ver direcciones de entrega de tu cuenta';

  @override
  String get loadingProfile => 'Cargando tu perfil…';

  @override
  String get profileSaveExplanation =>
      'Tu foto y perfil se guardan en tu cuenta al pulsar Guardar. Sirven para identificarte en tu perfil y ante los miembros de cuidado.';

  @override
  String get contactPhoneLabel => 'Teléfono de contacto';

  @override
  String get wechatOfficialAccount => 'Cuenta oficial de WeChat';

  @override
  String get addSupportContact => 'Añadir contacto de asistencia';

  @override
  String get contactPreparationHint =>
      'Ten a mano el modelo del dispositivo y la hora del problema antes de contactar con asistencia.';

  @override
  String get supportPrivacyWarning =>
      'No envíes códigos de verificación, contraseñas ni registros de salud completos a cuentas no oficiales.';

  @override
  String get brandHealthTitle => 'Say Ring Salud';

  @override
  String get accountAndSecurity => 'Cuenta y seguridad';

  @override
  String get cityNameLabel => 'Nombre de la ciudad';

  @override
  String get cityNameExample => 'Por ejemplo: Madrid';

  @override
  String get visitStoreHint =>
      'Visita la tienda para elegir un dispositivo adecuado para ti.';

  @override
  String get selectReportPlan => 'Elegir un plan de informes';

  @override
  String get reportPaidContentHint =>
      'Las alertas de anomalías claras siguen siendo gratuitas. El contenido de pago incluye resúmenes de tendencias más detallados y sugerencias de bienestar diario.';

  @override
  String get wechatPayLabel => 'WeChat Pay';

  @override
  String get alipayLabel => 'Alipay';

  @override
  String get reportPurchaseTerms =>
      'Comprueba el plan y el precio antes de comprar. La membresía de salud no se renueva automáticamente y los créditos sin usar no se acumulan tras caducar.';

  @override
  String get detailedHealthReport => 'Informe de salud detallado';

  @override
  String get reportInsufficientDataHint =>
      'No se crea una orden de pago si faltan datos. Usa el anillo con normalidad, sincroniza sus datos y vuelve a intentarlo.';

  @override
  String get waitingPaymentConfirmation => 'Esperando confirmación del pago';

  @override
  String get paymentReturnRefreshHint =>
      'Después de pagar, vuelve a esta página y actualízala. Los créditos disponibles se actualizarán al verificar el pago.';

  @override
  String get reportPurchaseDataMissing =>
      'Aún no hay suficientes datos, por lo que la compra no está disponible.';

  @override
  String get heartRateUpperLimit => 'Límite superior de frecuencia cardíaca';

  @override
  String get systolicUpperLimit => 'Límite superior de presión sistólica';

  @override
  String get diastolicUpperLimit => 'Límite superior de presión diastólica';

  @override
  String get temperatureUpperLimit => 'Límite superior de temperatura';

  @override
  String get calibrateOnWatchHint =>
      'Sigue las instrucciones del anillo para completar la calibración.';

  @override
  String get spotCheckCuffHint =>
      'Esta es una medición puntual en reposo y solo orientativa. Para una lectura más precisa, utiliza un tensiómetro de brazo validado.';

  @override
  String get setHealthUpperLimits =>
      'Configurar alertas de límites superiores de salud';

  @override
  String get healthUpperLimitHint =>
      'Recibe una alerta cuando un valor supere el límite elegido.';

  @override
  String get heartRateAlertLabel => 'Alerta de frecuencia cardíaca';

  @override
  String get heartRateAlertHint =>
      'Avisa si la frecuencia cardíaca supera el límite configurado';

  @override
  String get bloodPressureAlertLabel => 'Alerta de presión arterial';

  @override
  String get bloodPressureAlertHint =>
      'Avisa si la presión sistólica o diastólica supera el límite configurado';

  @override
  String get temperatureAlertLabel => 'Alerta de temperatura';

  @override
  String get temperatureAlertHint =>
      'Avisa si la temperatura supera el límite configurado';

  @override
  String get saveHealthAlerts => 'Guardar ajustes de alertas';

  @override
  String get healthAlertHistory => 'Historial de alertas';

  @override
  String get seekProfessionalCare =>
      'Si sientes un malestar importante, consulta pronto a un profesional sanitario.';

  @override
  String get watchHealthReference =>
      'Las mediciones del anillo sirven de referencia para el bienestar diario.';

  @override
  String get calibrationReferenceHint =>
      'Utiliza un valor recién medido con un equipo profesional.';

  @override
  String get calibrationWearerHint =>
      'La calibración solo sirve para la persona que lleva el anillo. Desactívala o repítela si cambia de usuario.';

  @override
  String get enableCalibration => 'Activar calibración';

  @override
  String get calibrationDisabledHint =>
      'Al desactivarla, se restablece el modo de medición general del anillo.';

  @override
  String get diastolicLowerLabel => 'Presión diastólica (valor inferior)';

  @override
  String get longTermTrendHint =>
      'Las tendencias a largo plazo ofrecen un contexto más útil.';

  @override
  String get measurementVariationHint =>
      'Una medición aislada puede verse afectada por el ajuste, la actividad y el entorno. Si te encuentras mal, consulta a un profesional sanitario.';

  @override
  String get ecgDetailTitle => 'Detalles de ECG';

  @override
  String get viewFullReport => 'Ver informe completo';

  @override
  String get ecgReferenceHint =>
      'Los resultados de ECG son solo orientativos para el bienestar.';

  @override
  String get ecgVariationSafety =>
      'Las mediciones individuales dependen del ajuste, la actividad y el entorno y no sustituyen un diagnóstico médico. Si te encuentras mal, busca atención médica pronto.';

  @override
  String get ecgBasicOnly =>
      'Solo se recibieron datos básicos de ECG en esta medición.';

  @override
  String get measurementIndicators => 'Indicadores de medición';

  @override
  String get riskIndicatorsMissing =>
      'El anillo no devolvió indicadores de riesgo para esta medición.';

  @override
  String get riskAnalysisTitle => 'Análisis de riesgos';

  @override
  String get watchAlgorithmReference =>
      'Los valores siguientes proceden del algoritmo del anillo y solo sirven de referencia para tendencias de salud.';

  @override
  String get ecgHealthReport => 'Informe de salud ECG';

  @override
  String get brandedEcgReport => 'Say Ring · Informe de salud ECG';

  @override
  String get ecgReportSafety =>
      'Nota: este informe usa datos medidos por el anillo. Es solo una referencia para el bienestar y no sustituye el diagnóstico de un médico.';

  @override
  String get installedWatchFaces => 'Estilos de pantalla instalados';

  @override
  String get switchInstalledWatchFace =>
      'Cambia entre los estilos de pantalla guardados en el anillo.';

  @override
  String get useSelectedWatchFace => 'Usar';

  @override
  String get downloadUseWatchFace => 'Toca para descargar y usar';

  @override
  String get photoWatchFaceHint =>
      'Elige una foto nítida, revisa la vista previa y envíala al anillo.';

  @override
  String get timeDisplayPosition => 'Posición de la hora';

  @override
  String get transferSetWatchFace =>
      'Enviar y establecer como estilo de pantalla';

  @override
  String get watchTransferKeepNear =>
      'Mantén el anillo cerca del teléfono durante la transferencia y no salgas de esta página.';

  @override
  String get callMediaAudio => 'Audio de llamadas y multimedia';

  @override
  String get useCelsius => 'Usar grados Celsius';

  @override
  String get sosContactHint =>
      'Cuando se active SOS en el anillo, se contactará primero con la persona elegida aquí. Elige a un familiar con quien hables habitualmente.';

  @override
  String get noHealthAssessments =>
      'Este anillo no tiene evaluaciones de salud configurables.';

  @override
  String get modelFeaturesVary =>
      'Las funciones compatibles varían según el modelo. La app muestra solo las disponibles para el anillo conectado.';

  @override
  String get assessmentEnabledHint =>
      'Al activarlo, el anillo ofrece información sobre tendencias diarias.';

  @override
  String get assessmentSafety =>
      'Las evaluaciones complementarias son una referencia para el bienestar diario, no para diagnóstico ni tratamiento.';

  @override
  String get autoMonitorIntervalHint =>
      'Al activarlo, el anillo mide automáticamente según el intervalo configurado.';

  @override
  String get watchHeartRateAlert => 'Alerta de frecuencia cardíaca del anillo';

  @override
  String get sustainedLimitWatchAlert =>
      'El anillo avisa si el valor se mantiene por encima del límite.';

  @override
  String get ecgWaveformTitle => 'Onda ECG';

  @override
  String get ecgWaveformMissing =>
      'No se recibió una onda ECG válida para esta medición.';

  @override
  String get ecgElectrodeHint =>
      'Los resultados de frecuencia cardíaca y VFC siguen disponibles. Mantén el contacto con el electrodo del anillo durante toda la próxima medición.';

  @override
  String get screenAutoTimeHint =>
      'El anillo se ajusta automáticamente según la hora.';

  @override
  String get raiseWristScreenHint =>
      'La pantalla se enciende cuando levantas la muñeca.';

  @override
  String get watchHighHeartRate => 'Alerta de frecuencia cardíaca alta';

  @override
  String get watchThresholdHint =>
      'El anillo avisa cuando se alcanza el límite.';

  @override
  String get watchMeasurementSafety =>
      'Las mediciones son solo una referencia para el bienestar, no para diagnóstico ni tratamiento.';

  @override
  String get healthDataExplanation => 'Acerca de los datos de salud';

  @override
  String get trendUnavailable =>
      'Las tendencias no están disponibles temporalmente.';

  @override
  String get recentData => 'Datos recientes';

  @override
  String get trendReferenceOnly =>
      'Las tendencias son solo una referencia para el bienestar diario.';

  @override
  String get trendVariationSafety =>
      'Los cambios puntuales y entre periodos pueden verse afectados por el ajuste, la actividad y el entorno y no sustituyen un diagnóstico médico.';

  @override
  String get watchFaceDownloadHint =>
      'Tras descargarse, el estilo de pantalla se enviará al anillo. Mantén el anillo cerca del teléfono y quédate en esta página durante la transferencia.';

  @override
  String get refreshWatchFaces => 'Actualizar estilos de pantalla';

  @override
  String get openTestFlight => 'Abrir TestFlight';

  @override
  String get articlesEmpty => 'Todavía no hay artículos en esta categoría.';

  @override
  String get articlesUnavailable => 'No se pudo cargar la biblioteca de salud.';

  @override
  String get articleContentUnavailable =>
      'El contenido del artículo aún no está disponible.';

  @override
  String get imageUnavailable => 'No se pudo cargar la imagen.';

  @override
  String get allowNotifications => 'Permitir notificaciones';

  @override
  String get updateNow => 'Actualizar ahora';

  @override
  String get analysisConsentUnavailable =>
      'El análisis de salud aún no está disponible. Puedes consultar los informes existentes.';

  @override
  String get analysisReadAgree =>
      'He leído y acepto la información anterior sobre el análisis de salud.';

  @override
  String get agreeContinue => 'Aceptar y continuar';

  @override
  String get notGrantNow => 'Ahora no';

  @override
  String get analysisConsentSaved =>
      'Consentimiento para el análisis de salud guardado.';

  @override
  String get withdrawAnalysisConsent =>
      '¿Retirar el consentimiento para el análisis de salud?';

  @override
  String get withdrawAnalysisExplanation =>
      'No se generarán nuevos informes detallados. Los informes existentes no reembolsados seguirán disponibles.';

  @override
  String get confirmWithdraw => 'Confirmar retirada';

  @override
  String get analysisConsentWithdrawn =>
      'Consentimiento para el análisis de salud retirado.';

  @override
  String get consentGrantedHint =>
      'Has dado tu consentimiento. Puedes retirarlo cuando quieras.';

  @override
  String get consentNeededHint =>
      'Se necesita un consentimiento independiente antes de generar un informe detallado.';

  @override
  String get withdraw => 'Retirar';

  @override
  String get reportHistory => 'Historial de informes';

  @override
  String get saving => 'Guardando…';

  @override
  String get pauseWorkout => 'Pausar entrenamiento';

  @override
  String get resumeWorkout => 'Reanudar entrenamiento';

  @override
  String get finishWorkout => 'Finalizar entrenamiento';

  @override
  String get watchDistance => 'Distancia del anillo';

  @override
  String get watchSteps => 'Pasos del anillo';

  @override
  String get liveHeartRate => 'Frecuencia cardíaca actual';

  @override
  String get watchCalories => 'Calorías del anillo';

  @override
  String get connectForWorkout =>
      'Primero conecta tu anillo en la página Dispositivo. El anillo registrará el entrenamiento.';

  @override
  String latestVersion(String version) {
    return 'Ya tienes la última versión: V$version';
  }

  @override
  String workoutPaused(String mode) {
    return '$mode en pausa';
  }

  @override
  String workoutInProgress(String mode) {
    return '$mode en curso';
  }

  @override
  String workoutReady(String mode) {
    return 'Listo para empezar: $mode';
  }

  @override
  String startWorkout(String mode) {
    return 'Empezar: $mode';
  }

  @override
  String finishOtherWorkout(String mode) {
    return 'Primero termina: $mode';
  }

  @override
  String workoutDetails(String mode) {
    return 'Detalles de $mode';
  }

  @override
  String stepCount(int count) {
    return '$count pasos';
  }

  @override
  String get globalShopPricePending => 'Precio por confirmar';

  @override
  String get shopPlaceAndPay => 'Pedir y pagar';

  @override
  String get shopUseAddress => 'Guardar y usar';

  @override
  String get shopPasteAddress => 'Pegar dirección';

  @override
  String get shopPasteHelp =>
      'Copia juntos el nombre, el móvil y la dirección completa o introdúcelos abajo.';

  @override
  String get shopRegion => 'Provincia / ciudad / distrito';

  @override
  String get shopRegionManual => 'Escribir a mano';

  @override
  String get shopRegionSearch => 'Buscar ciudad o distrito';

  @override
  String get shopStreetHint => 'Calle, número, edificio y piso';

  @override
  String get shopIntlPhone => 'Introduce el teléfono con el prefijo del país';

  @override
  String get shopNoMatches => 'No hay productos que coincidan';

  @override
  String get shopResetFilters => 'Borrar filtros';

  @override
  String get shopSoldOut => 'Agotado';

  @override
  String get shopDecrease => 'Reducir cantidad';

  @override
  String get shopIncrease => 'Aumentar cantidad';

  @override
  String get shopContinuePayment => 'Continuar con el pago';

  @override
  String get shopInvalidPoints =>
      'Introduce un importe no negativo con un máximo de dos decimales.';

  @override
  String get shopSubtotal => 'Subtotal';

  @override
  String get shopOptions => 'Cupones, puntos y nota';

  @override
  String get globalShopLoadMore => 'Cargar más';

  @override
  String get globalShopReadOnly =>
      'Aquí puede consultar los productos. Los pedidos aún no están disponibles en esta región.';

  @override
  String get appName => 'Say Ring';

  @override
  String get searchingNearby => 'Buscando anillos cercanos';

  @override
  String get noDevices => 'No se encontraron dispositivos';

  @override
  String get selectWatch =>
      'Comprueba el nombre y la señal y selecciona tu anillo';

  @override
  String get searchingHint =>
      'Buscando. La señal se actualiza sin mover la lista.';

  @override
  String get activateWatch =>
      'Carga el anillo para activarlo y acércalo al teléfono';

  @override
  String get checkWatchConnection =>
      'Mantén el anillo activo y cerca, y permite el acceso a Bluetooth. Si está conectado a otro teléfono o aplicación, desconéctalo allí y vuelve a buscar.';

  @override
  String get running => 'Correr';

  @override
  String get indoorRunning => 'Carrera en interior';

  @override
  String get walking => 'Caminar';

  @override
  String get cycling => 'Ciclismo';

  @override
  String get indoorCycling => 'Ciclismo en interior';

  @override
  String get basketball => 'Baloncesto';

  @override
  String get football => 'Fútbol';

  @override
  String get badminton => 'Bádminton';

  @override
  String get swimming => 'Natación';

  @override
  String get jumpRope => 'Saltar a la comba';

  @override
  String get yoga => 'Yoga';

  @override
  String get hiking => 'Senderismo';

  @override
  String get mountaineering => 'Montañismo';

  @override
  String get todayActivity => 'Actividad de hoy';

  @override
  String get dailyActivityGoalHint =>
      'Sigue avanzando hacia tus objetivos diarios';

  @override
  String metricAnalysis(String metric) {
    return 'Análisis de $metric';
  }

  @override
  String metricAllData(String metric) {
    return 'Todos los datos de $metric';
  }

  @override
  String metricMeasurement(String metric) {
    return 'Medir $metric';
  }

  @override
  String metricCalibration(String metric) {
    return 'Calibrar $metric';
  }

  @override
  String metricDetails(String metric) {
    return 'Detalles de $metric';
  }

  @override
  String get add => 'Añadir';

  @override
  String get endTime => 'Hora de fin';

  @override
  String get reminderInterval => 'Intervalo de recordatorio';

  @override
  String get reminderName => 'Nombre del recordatorio';

  @override
  String get repeat => 'Repetir';

  @override
  String get addAlarm => 'Añadir alarma';

  @override
  String get alarmTime => 'Hora del recordatorio';

  @override
  String get enableAlarm => 'Activar alarma';

  @override
  String get emergencyContact => 'Contacto de emergencia SOS';

  @override
  String get selectEmergencyContact => 'Seleccionar contacto SOS';

  @override
  String get confirmEmergencyContact => 'Establecer como contacto SOS';

  @override
  String get addWorldClock => 'Añadir reloj mundial';

  @override
  String get autoBrightness => 'Brillo automático';

  @override
  String get raiseToWake => 'Levantar para activar';

  @override
  String get activeTime => 'Horario activo';

  @override
  String get saveSettings => 'Guardar ajustes';

  @override
  String get helpFeedback => 'Ayuda y comentarios';

  @override
  String get issueType => 'Tipo de problema';

  @override
  String get issueDescription => 'Descripción';

  @override
  String get describeIssue =>
      'Describe el problema y los pasos para reproducirlo';

  @override
  String get contactOptional => 'Contacto (opcional)';

  @override
  String get phoneOrEmail => 'Teléfono o correo';

  @override
  String get call => 'Llamar';

  @override
  String get addContact => 'Añadir contacto';

  @override
  String get contactName => 'Nombre';

  @override
  String get contactPhone => 'Número de teléfono';

  @override
  String get cart => 'Carrito';

  @override
  String get searchProducts => 'Buscar productos';

  @override
  String get selectVariant => 'Selecciona una opción';

  @override
  String get variant => 'Opciones';

  @override
  String get buyNow => 'Comprar ahora';

  @override
  String get cartEmpty => 'Tu carrito está vacío';

  @override
  String get returnShop => 'Volver a la tienda';

  @override
  String get selectAll => 'Seleccionar todo';

  @override
  String get checkout => 'Finalizar compra';

  @override
  String get clearCart => '¿Vaciar el carrito?';

  @override
  String get clearCartHint => 'Se eliminarán todos los artículos del carrito.';

  @override
  String get viewOrder => 'Ver pedido';

  @override
  String get confirmOrder => 'Confirmar pedido';

  @override
  String get productInfo => 'Información del producto';

  @override
  String get orderNote => 'Nota';

  @override
  String get noteToSeller => 'Dejar una nota al vendedor';

  @override
  String get paymentCheckout => 'Pago';

  @override
  String get orderTotal => 'Total del pedido';

  @override
  String get selectPayment => 'Seleccionar forma de pago';

  @override
  String get refreshOrder => 'Actualizar estado del pedido';

  @override
  String get viewMyOrders => 'Ver mis pedidos';

  @override
  String get backToProduct => 'Volver al producto';

  @override
  String get newAddress => 'Añadir dirección';

  @override
  String get recipient => 'Destinatario';

  @override
  String get province => 'Estado / provincia';

  @override
  String get district => 'Distrito / condado';

  @override
  String get streetAddress => 'Dirección completa';

  @override
  String get defaultAddress => 'Establecer como dirección predeterminada';

  @override
  String get shippingInfo => 'Información de envío';

  @override
  String get restorePurchases => 'Restaurar compras';

  @override
  String get paymentMethod => 'Forma de pago';

  @override
  String get refresh => 'Actualizar';

  @override
  String get useWatchFace => '¿Usar este estilo de pantalla?';

  @override
  String get downloadAndUse => 'Descargar y usar';

  @override
  String get watchFaceFailed => 'No se pudo aplicar el estilo de pantalla';

  @override
  String get statusNormal => 'Normal';

  @override
  String get statusRecorded => 'Registrado';

  @override
  String get statusAttention => 'Revisar lectura';

  @override
  String get statusOutOfRange => 'Fuera de referencia';

  @override
  String get statusLow => 'Bajo';

  @override
  String get statusHigh => 'Alto';

  @override
  String get careInviteHint =>
      'Invita a una cuenta de Say Ring por correo o número internacional.';

  @override
  String get careSharingHint =>
      'Solo se comparten las mediciones que selecciones. Puedes dejar de compartir en cualquier momento.';

  @override
  String get carePending => 'Pendiente';

  @override
  String get careActive => 'Activo';

  @override
  String get careClosed => 'Finalizado';

  @override
  String get accept => 'Aceptar';

  @override
  String get decline => 'Rechazar';

  @override
  String get stopSharing => 'Dejar de compartir';

  @override
  String get sharedMeasurements => 'Mediciones compartidas';

  @override
  String get invitationSent => 'Invitación enviada';

  @override
  String get invalidCareContact =>
      'Introduce un correo o un número de teléfono con prefijo internacional.';

  @override
  String get carePermissionDenied =>
      'No se ha compartido esta medición contigo.';

  @override
  String get reload => 'Recargar';

  @override
  String get applyAfterSales => 'Solicitar asistencia';

  @override
  String get analysisConsent => 'Consentimiento para el análisis de salud';

  @override
  String get workoutRecords => 'Registros de actividad';

  @override
  String get startTime => 'Hora de inicio';

  @override
  String get addCare => 'Añadir familiar';

  @override
  String get confirmReceipt => 'Confirmar recepción';

  @override
  String get personalInfo => 'Información personal';

  @override
  String get deliveryAddresses => 'Direcciones de entrega';

  @override
  String get readAgain => 'Leer de nuevo';

  @override
  String get smsCode => 'Código SMS';

  @override
  String get watchFaceShop => 'Tienda de estilos de pantalla';

  @override
  String get selectCity => 'Seleccionar ciudad';

  @override
  String get city => 'Ciudad';

  @override
  String get confirm => 'Confirmar';

  @override
  String get productDetails => 'Detalles del producto';

  @override
  String get clear => 'Vaciar';

  @override
  String get settings => 'Ajustes';

  @override
  String get goals => 'Objetivos';

  @override
  String get send => 'Enviar';

  @override
  String get typeMessage => 'Escribe un mensaje…';

  @override
  String get devicesFound => 'Dispositivos encontrados';

  @override
  String get connect => 'Conectar';

  @override
  String get searchAgain => 'Buscar de nuevo';

  @override
  String get searchRecovery =>
      '¿El anillo está cerca pero no aparece? Prueba a mostrar los anillos recuperables.';

  @override
  String get findSystemPairedRings => 'Mostrar anillos recuperables';

  @override
  String get findSystemPairedRingsHint =>
      'Elige un anillo emparejado o conectado anteriormente.';

  @override
  String get systemPairedDevice => 'Recuperable';

  @override
  String get deviceName => 'Nombre del dispositivo';

  @override
  String get deviceModel => 'Modelo del dispositivo';

  @override
  String get connectionStatus => 'Estado de conexión';

  @override
  String get firmwareVersion => 'Versión del firmware';

  @override
  String get watchBattery => 'Batería del anillo';

  @override
  String get chargingStatus => 'Estado de carga';

  @override
  String get messageDetails => 'Detalles del mensaje';

  @override
  String get dailySummary => 'Resumen diario';

  @override
  String get remoteMemberData => 'Datos del familiar';

  @override
  String get ecgWaveformUnavailable => 'No hay forma de onda ECG disponible';

  @override
  String get orderDetails => 'Detalles del pedido';

  @override
  String get viewShipping => 'Seguir envío';

  @override
  String get measureAgain => 'Volver a medir';

  @override
  String get checkPaymentStatus => 'Consultar estado del pago';

  @override
  String get deleteAccount => 'Eliminar cuenta';

  @override
  String get confirmDeleteAccountTitle => '¿Eliminar tu cuenta?';

  @override
  String get deleteAccountHint =>
      'Tu cuenta se desactivará y se cerrará la sesión de inmediato. Los datos relacionados se eliminarán tras 7 días, salvo los que deban conservarse por ley.';

  @override
  String get confirmDelete => 'Confirmar eliminación';

  @override
  String get exit => 'Salir';

  @override
  String get nickname => 'Apodo';

  @override
  String get gender => 'Género';

  @override
  String get birthDate => 'Fecha de nacimiento';

  @override
  String get heightCm => 'Altura (cm)';

  @override
  String get weightKg => 'Peso (kg)';

  @override
  String get choose => 'Seleccionar';

  @override
  String get connectWatchToUse => 'Conecta un anillo para usar esta función';

  @override
  String get selectPhoto => 'Seleccionar foto';

  @override
  String get saved => 'Guardado';

  @override
  String get saveChanges => 'Guardar cambios';

  @override
  String get notificationsOff =>
      'Las notificaciones del sistema están desactivadas';

  @override
  String get privacyAgreement => 'Política de privacidad';

  @override
  String get appPermissions => 'Permisos de la aplicación';

  @override
  String get openSystemSettings => 'Abrir ajustes de la aplicación';

  @override
  String get monitoringHint =>
      'Los ajustes disponibles para este anillo aparecen al conectarlo.';

  @override
  String get previewUnavailable => 'Vista previa no disponible';

  @override
  String get distance => 'Distancia';

  @override
  String get calories => 'Calorías';

  @override
  String get healthProfile => 'Perfil de salud';

  @override
  String get photoWatchFace => 'Pantalla con foto';

  @override
  String get cameraRemote => 'Control de cámara';

  @override
  String get phoneCalls => 'Llamadas';

  @override
  String get contacts => 'Contactos';

  @override
  String get notifications => 'Notificaciones';

  @override
  String get alarms => 'Alarmas';

  @override
  String get weather => 'Tiempo';

  @override
  String get worldClock => 'Reloj mundial';

  @override
  String get healthReminders => 'Recordatorios de bienestar';

  @override
  String get healthMonitoring => 'Seguimiento de salud';

  @override
  String get healthAssessment => 'Evaluación de bienestar';

  @override
  String get screenDisplay => 'Pantalla';

  @override
  String get scanning => 'Buscando…';

  @override
  String get connecting => 'Conectando…';

  @override
  String get waitingConfirmation => 'Esperando confirmación';

  @override
  String get syncing => 'Sincronizando…';

  @override
  String get measuring => 'Midiendo…';

  @override
  String get needsAttention => 'Requiere atención';

  @override
  String get tapToOpen => 'Toca para abrir';

  @override
  String get deviceInfoHint => 'Ver información del dispositivo';

  @override
  String get connectionInstructions =>
      '1. Activa Bluetooth y permite buscar dispositivos cercanos.\n2. Carga el anillo y acércalo al teléfono.\n3. Toca Buscar dispositivos y selecciona tu anillo.\n4. Mantén el anillo cerca del teléfono y espera a que la app confirme la conexión.';

  @override
  String get syncNearbyHint =>
      'Mantén el anillo cargado y cerca del teléfono durante la conexión o sincronización.';

  @override
  String get invalidCode => 'Comprueba el código e inténtalo de nuevo';

  @override
  String get codeExpired => 'Este código ha caducado. Solicita uno nuevo.';

  @override
  String get tooManyAttempts =>
      'Demasiados intentos. Espera y vuelve a intentarlo.';

  @override
  String get readTerms =>
      'Lee los términos y la política de privacidad para continuar';

  @override
  String verificationSentTo(String contact) {
    return 'Código enviado a $contact';
  }

  @override
  String get addSmartDevice => 'Añadir dispositivo inteligente';

  @override
  String get watchNearbyHint =>
      'Activa Bluetooth y acerca el anillo al teléfono';

  @override
  String get startSearch => 'Buscar dispositivos';

  @override
  String get readingData => 'Leyendo datos…';

  @override
  String get readingCapabilities => 'Comprobando funciones del anillo…';

  @override
  String get capabilitiesHint =>
      'Solo se mostrarán las funciones disponibles en este anillo';

  @override
  String get capabilitiesFailed =>
      'No se pudieron leer las funciones del anillo';

  @override
  String get keepWatchNear =>
      'Acerca el anillo al teléfono e inténtalo de nuevo';

  @override
  String get personalizeWatch => 'Pantalla y personalización';

  @override
  String get signInCloudHint =>
      'Inicia sesión para usar los servicios de salud en la nube';

  @override
  String get aiQuestion => 'Hacer una pregunta';

  @override
  String get aiQuestionHint => 'Consulta sobre tu bienestar';

  @override
  String get language => 'Idioma';

  @override
  String get signIn => 'Iniciar sesión';

  @override
  String get signUp => 'Registrarse';

  @override
  String get signOut => 'Cerrar sesión';

  @override
  String get email => 'Correo electrónico';

  @override
  String get phoneNumber => 'Número de teléfono';

  @override
  String get countryRegion => 'País o región';

  @override
  String get password => 'Contraseña';

  @override
  String get confirmPassword => 'Confirmar contraseña';

  @override
  String get verificationCode => 'Código de verificación';

  @override
  String get sendCode => 'Enviar código';

  @override
  String get forgotPassword => '¿Olvidaste tu contraseña?';

  @override
  String get resetPassword => 'Restablecer contraseña';

  @override
  String get createAccount => 'Crear cuenta';

  @override
  String get continueAction => 'Continuar';

  @override
  String get back => 'Volver';

  @override
  String get cancel => 'Cancelar';

  @override
  String get save => 'Guardar';

  @override
  String get retry => 'Reintentar';

  @override
  String get loading => 'Cargando…';

  @override
  String get pleaseWait => 'Espera un momento…';

  @override
  String get emailOrPhone => 'Correo o teléfono';

  @override
  String get enterEmail => 'Introduce tu correo electrónico';

  @override
  String get enterPhone => 'Introduce tu número de teléfono';

  @override
  String get enterPassword => 'Introduce tu contraseña';

  @override
  String get passwordRequirement =>
      'Al menos 8 caracteres. Hasta 72 letras inglesas o números; menos si usas otros caracteres.';

  @override
  String get passwordMismatch => 'Las contraseñas no coinciden';

  @override
  String get invalidEmail => 'Introduce un correo válido';

  @override
  String get invalidPhone => 'Comprueba el prefijo y el número';

  @override
  String get codeSent => 'Código enviado. Revisa tus mensajes.';

  @override
  String get codeRequired => 'Introduce el código de verificación';

  @override
  String get consentRequired =>
      'Lee y acepta los términos y la política de privacidad';

  @override
  String get agreeToTerms => 'He leído y acepto';

  @override
  String get termsOfService => 'Términos de servicio';

  @override
  String get privacyPolicy => 'Política de privacidad';

  @override
  String get registrationUnavailable =>
      'El registro no está disponible temporalmente. Inténtalo más tarde.';

  @override
  String get loginFailed =>
      'No se pudo iniciar sesión. Comprueba tus datos e inténtalo de nuevo.';

  @override
  String get accountAlreadyExists => 'Esta cuenta ya existe. Inicia sesión.';

  @override
  String get networkUnavailable => 'Comprueba tu conexión e inténtalo de nuevo';

  @override
  String get serviceUnavailable =>
      'Esta función no está disponible temporalmente. Inténtalo más tarde.';

  @override
  String get accountCreated => 'Tu cuenta está lista';

  @override
  String get passwordReset => 'Contraseña actualizada';

  @override
  String get haveAccount => '¿Ya tienes una cuenta?';

  @override
  String get noAccount => '¿Es tu primera vez en Say Ring?';

  @override
  String get showPassword => 'Mostrar contraseña';

  @override
  String get hidePassword => 'Ocultar contraseña';

  @override
  String get selectCountry => 'Selecciona país o región';

  @override
  String get registrationMethod => 'Registrarse con';

  @override
  String get changeLanguageFailed =>
      'No se pudo guardar el idioma. Inténtalo de nuevo.';

  @override
  String get health => 'Salud';

  @override
  String get device => 'Dispositivo';

  @override
  String get profile => 'Mi perfil';

  @override
  String get healthData => 'Datos de salud';

  @override
  String get allData => 'Todos los datos';

  @override
  String get healthRecords => 'Registros de salud';

  @override
  String get workoutsAndRecords => 'Actividad y registros';

  @override
  String get healthDisclaimer =>
      'Las mediciones son solo una referencia de bienestar. Consulta a un profesional sanitario si te encuentras mal.';

  @override
  String get healthSafetyAdvice =>
      'Si tienes molestias en el pecho, dificultad respiratoria intensa o desmayo, busca ayuda de emergencia sin esperar otra medición.';

  @override
  String get defaultUser => 'Usuario de Say Ring';

  @override
  String get messages => 'Mensajes';

  @override
  String get aiAssistant => 'Consultas de bienestar';

  @override
  String get askNow => 'Preguntar ahora';

  @override
  String get remoteCare => 'Cuidado familiar';

  @override
  String get healthLibrary => 'Biblioteca de salud';

  @override
  String get healthAlerts => 'Alertas de salud';

  @override
  String get shop => 'Tienda';

  @override
  String get connectWatch => 'Conectar un anillo';

  @override
  String get addDevice => 'Añadir dispositivo';

  @override
  String get connectWatchForData =>
      'Conecta tu anillo para ver los datos de salud compatibles';

  @override
  String get noHealthData => 'Aún no hay datos de salud';

  @override
  String get noData => 'Aún no hay datos';

  @override
  String get connected => 'Conectado';

  @override
  String get notConnected => 'Sin conectar';

  @override
  String get online => 'En línea';

  @override
  String get syncData => 'Sincronizar datos';

  @override
  String get syncComplete => 'Datos sincronizados';

  @override
  String get syncUpToDate => 'Todo está actualizado; no hay datos nuevos';

  @override
  String get syncFailedTryAgain =>
      'No se pudo sincronizar. Acerca el anillo al teléfono y vuelve a intentarlo.';

  @override
  String get disconnect => 'Desconectar';

  @override
  String get findWatch => 'Buscar anillo';

  @override
  String get watchFaces => 'Estilos de pantalla';

  @override
  String get deviceFeatures => 'Funciones del dispositivo';

  @override
  String get aboutDevice => 'Acerca del dispositivo';

  @override
  String get connectionHelp => 'Ayuda de conexión';

  @override
  String get searchNearbyWatch => 'Busca y conecta un Say Ring cercano';

  @override
  String get useWatch => 'Este anillo aún no admite este ajuste en la app';

  @override
  String get myOrders => 'Mis pedidos';

  @override
  String get all => 'Todo';

  @override
  String get awaitingPayment => 'Por pagar';

  @override
  String get awaitingShipment => 'Por enviar';

  @override
  String get awaitingDelivery => 'Por recibir';

  @override
  String get afterSales => 'Devoluciones y ayuda';

  @override
  String get careMembers => 'Miembros de cuidado';

  @override
  String get unitSettings => 'Unidades';

  @override
  String get unitSettingsHint =>
      'Elige las unidades de distancia, temperatura y otras';

  @override
  String get myServices => 'Mis servicios';

  @override
  String get accountSettings => 'Ajustes de cuenta';

  @override
  String get editProfile => 'Editar perfil';

  @override
  String get permissions => 'Permisos';

  @override
  String get feedback => 'Comentarios';

  @override
  String get customerService => 'Atención al cliente';

  @override
  String get aboutApp => 'Acerca de Say Ring';

  @override
  String get security => 'Seguridad de la cuenta';

  @override
  String get goToSettings => 'Abrir ajustes';

  @override
  String get close => 'Cerrar';

  @override
  String get view => 'Ver';

  @override
  String get checkUpdates => 'Buscar actualizaciones';

  @override
  String get onlineUpdate => 'Actualización';

  @override
  String get updateRequired => 'Actualiza para continuar';

  @override
  String get updateReady => 'Hay una actualización disponible';

  @override
  String get preparingUpdate => 'Preparando una actualización segura…';

  @override
  String get openingUpdate => 'Abriendo la actualización del sistema…';

  @override
  String get updateAppStore => 'Actualizar en App Store';

  @override
  String get updateStore => 'Actualizar en la tienda de aplicaciones';

  @override
  String get downloadAndInstall => 'Descargar e instalar de forma segura';

  @override
  String get gettingReady => 'Cargando…';

  @override
  String get enableNotifications => 'Activar notificaciones de Say Ring';

  @override
  String get notificationExplanation =>
      'Recibe alertas de salud e invitaciones. Los valores de salud no se muestran en la pantalla bloqueada. Puedes desactivar las notificaciones en los ajustes.';

  @override
  String get notNow => 'Ahora no';

  @override
  String get enable => 'Activar';

  @override
  String get newCareRequest => 'Nueva solicitud de cuidado';

  @override
  String get dismissHealthAlert => 'Cerrar alerta de salud';

  @override
  String get dismissCareAlert => 'Cerrar recordatorio de cuidado';

  @override
  String get bloodPressure => 'Presión arterial';

  @override
  String get heartRate => 'Frecuencia cardíaca';

  @override
  String get bloodOxygen => 'Oxígeno en sangre';

  @override
  String get bloodGlucose => 'Glucosa en sangre';

  @override
  String get bodyTemperature => 'Temperatura de la piel';

  @override
  String get ecg => 'ECG';

  @override
  String get hrv => 'VFC';

  @override
  String get stress => 'Estrés';

  @override
  String get bodyComposition => 'Composición corporal';

  @override
  String get bloodComposition => 'Composición sanguínea';

  @override
  String get sleep => 'Sueño';

  @override
  String get steps => 'Pasos';

  @override
  String get workouts => 'Actividad';

  @override
  String welcome(String name) {
    return 'Hola, $name';
  }

  @override
  String resendCode(int seconds) {
    return 'Reenviar en ${seconds}s';
  }

  @override
  String memberId(String id) {
    return 'ID de miembro: $id';
  }

  @override
  String unreadMessages(int count) {
    return 'Mensajes, $count sin leer';
  }

  @override
  String recordCount(int count) {
    return '$count registros';
  }

  @override
  String memberCount(int count) {
    return '$count miembros';
  }

  @override
  String versionBuild(String version, int build) {
    return 'V$version · Compilación $build';
  }

  @override
  String get globalShopBrowseNotice =>
      'Puedes seguir explorando. Los pedidos se habilitarán cuando la entrega y el pago estén disponibles en tu mercado.';

  @override
  String get shopAccount => 'Cuenta de la tienda';

  @override
  String get addToCart => 'Añadir al carrito';

  @override
  String get addedToCart => 'Añadido al carrito';

  @override
  String get quantity => 'Cantidad';

  @override
  String get inStock => 'En stock';

  @override
  String get outOfStock => 'Agotado o no disponible';

  @override
  String get favorites => 'Favoritos';

  @override
  String get coupons => 'Cupones';

  @override
  String get points => 'Puntos';

  @override
  String get helpCenter => 'Centro de ayuda';

  @override
  String get chooseDeliveryAddress => 'Elegir una dirección de entrega';

  @override
  String get editAddress => 'Editar dirección';

  @override
  String get delete => 'Eliminar';

  @override
  String get deleteAddressPrompt => '¿Eliminar esta dirección?';

  @override
  String get postalCode => 'Código postal';

  @override
  String get itemsSubtotal => 'Subtotal de artículos';

  @override
  String get discount => 'Descuento';

  @override
  String get shippingFee => 'Envío';

  @override
  String get amountDue => 'Total a pagar';

  @override
  String get placeOrder => 'Realizar pedido';

  @override
  String get orderPlaced => 'Pedido realizado';

  @override
  String get orderSubmissionUncertain =>
      'El resultado del pedido no está confirmado. Revisa Mis pedidos antes de intentarlo de nuevo.';

  @override
  String get availableCoupons => 'Cupones disponibles';

  @override
  String get ownedCoupons => 'Mis cupones';

  @override
  String get couponCode => 'Código de cupón';

  @override
  String get redeem => 'Canjear';

  @override
  String get claim => 'Obtener';

  @override
  String get claimed => 'Obtenido';

  @override
  String get pointsBalance => 'Saldo de puntos';

  @override
  String get pointsUnavailable => 'Saldo todavía no disponible';

  @override
  String get marketUnavailable =>
      'Los pedidos aún no están disponibles para el mercado de entrega seleccionado.';

  @override
  String get paymentUnavailable =>
      'El pago no está disponible en la aplicación en este momento. Tu carrito y los pedidos existentes siguen disponibles.';

  @override
  String get orderNumber => 'Pedido';

  @override
  String get orderDate => 'Creado';

  @override
  String get cancelOrder => 'Cancelar pedido';

  @override
  String get cancelOrderPrompt => '¿Cancelar este pedido sin pagar?';

  @override
  String get refundOnly => 'Solo reembolso';

  @override
  String get returnRefund => 'Devolución y reembolso';

  @override
  String get exchange => 'Cambio';

  @override
  String get submitRequest => 'Enviar solicitud';

  @override
  String get requestSubmitted => 'Solicitud enviada';

  @override
  String get writeReview => 'Escribir una reseña';

  @override
  String get submitReview => 'Enviar reseña';

  @override
  String get defaultVariant => 'Opción predeterminada';

  @override
  String selectedItems(int count) {
    return '$count seleccionado(s)';
  }

  @override
  String get signInToShopHint =>
      'Inicia sesión para gestionar tu carrito, direcciones y pedidos.';

  @override
  String get checkoutPriceChanged =>
      'El total cambió. Revisa el importe actualizado antes de continuar.';

  @override
  String get shopHelpIntro =>
      'Las opciones de pedido, entrega y posventa dependen de los servicios disponibles en tu mercado.';

  @override
  String get shopHelpOrdering => '¿Por qué no puedo realizar un pedido?';

  @override
  String get shopHelpOrderingAnswer =>
      'Los pedidos se habilitan cuando los servicios de entrega y mercado están disponibles. Puedes conservar los productos en el carrito e intentarlo más tarde.';

  @override
  String get shopHelpPayment => '¿Cómo se confirma el pago?';

  @override
  String get shopHelpPaymentAnswer =>
      'Un pedido se marca como pagado solo cuando el proveedor de pago lo confirma. No realices otro pedido mientras esperas la confirmación.';

  @override
  String get shopHelpAfterSales => '¿Cómo solicito asistencia posventa?';

  @override
  String get shopHelpAfterSalesAnswer =>
      'Abre un pedido que cumpla los requisitos, elige Solicitar asistencia, revisa el reembolso e indica el motivo.';

  @override
  String get noOrders => 'Todavía no hay pedidos';

  @override
  String get noFavorites => 'Todavía no hay favoritos';

  @override
  String get noCoupons => 'No hay cupones disponibles';

  @override
  String get selectItemsToContinue =>
      'Selecciona al menos un artículo disponible para continuar.';

  @override
  String get noCoupon => 'No usar cupón';

  @override
  String get pointsToUse => 'Valor de puntos que se usará';

  @override
  String get refreshOrderTotal => 'Actualizar total';

  @override
  String get chooseAddressForTotal =>
      'Elige una dirección para obtener el total actualizado.';

  @override
  String get requiredField => 'Este campo es obligatorio.';

  @override
  String get invalidInternationalPhone =>
      'Introduce un número válido con el prefijo del país.';

  @override
  String get invalidCouponCode =>
      'Introduce un código válido de 4 a 32 letras, números, guiones o guiones bajos.';

  @override
  String get unavailable => 'No disponible';

  @override
  String get orderItemsUnavailable =>
      'Los artículos no están disponibles para este pedido anterior.';

  @override
  String get orderCompleted => 'Completado';

  @override
  String get orderCancelled => 'Cancelado';

  @override
  String get orderRefunded => 'Reembolsado';

  @override
  String get orderStatusPending => 'En proceso';

  @override
  String get legacyOrderReadOnly =>
      'Este pedido anterior puede consultarse aquí. Contacta con asistencia si necesitas modificarlo.';

  @override
  String get returnLogistics => 'Envío de devolución';

  @override
  String get carrier => 'Transportista';

  @override
  String get trackingNumber => 'Número de seguimiento';

  @override
  String get noShippingUpdates => 'Todavía no hay actualizaciones del envío';

  @override
  String get waitingForReturn => 'Esperando devolución';

  @override
  String get requestRejected => 'Solicitud rechazada';

  @override
  String get requestProcessing => 'Solicitud en proceso';

  @override
  String get afterSalesUnavailable =>
      'Ningún artículo de este pedido cumple los requisitos para la asistencia posventa.';

  @override
  String get previewRequest => 'Revisar el importe de la solicitud';

  @override
  String get problemPhotos => 'Fotos del problema';

  @override
  String get afterSalePhotoHint =>
      'Opcional. Hasta 9 imágenes JPG, PNG o WebP de 10 MB como máximo cada una.';

  @override
  String get addProblemPhotos => 'Añadir fotos';

  @override
  String get chooseFromGallery => 'Elegir de la galería';

  @override
  String get takePhoto => 'Hacer una foto';

  @override
  String get photoUploading => 'Subiendo…';

  @override
  String get photoUploaded => 'Subida';

  @override
  String get photoUploadFailed =>
      'Error al subir. Inténtalo de nuevo o elimina la foto.';

  @override
  String get photoServiceUnavailable =>
      'Ahora no se pueden añadir fotos. Puedes enviar una descripción escrita.';

  @override
  String get removePhoto => 'Eliminar foto';

  @override
  String get photoTooLarge => 'Cada foto debe tener como máximo 10 MB.';

  @override
  String get photoFormatUnsupported => 'Elige una imagen JPG, PNG o WebP.';

  @override
  String get photoReadFailed =>
      'No se pudo cargar la foto. Inténtalo de nuevo.';

  @override
  String get afterSaleSubmissionUncertain =>
      'El resultado no está confirmado. Revisa el pedido o reintenta la misma solicitud.';

  @override
  String get requestDetails => 'Detalles de la solicitud';

  @override
  String get afterSaleItems => 'Artículos de esta solicitud';

  @override
  String get afterSaleItemsUnavailable =>
      'Los detalles de los artículos no están disponibles para esta solicitud.';

  @override
  String get refundProgress => 'Progreso del reembolso';

  @override
  String get refundResultPending =>
      'Se está confirmando el resultado del reembolso.';

  @override
  String get afterSaleItem => 'Artículo de posventa';

  @override
  String get shareProduct => 'Compartir producto';

  @override
  String get customerReviews => 'Reseñas de clientes';

  @override
  String stockCount(int count) {
    return '$count en stock';
  }

  @override
  String get articleFontSize => 'Tamaño de letra';

  @override
  String get articleReadingSettings => 'Tamaño de lectura';

  @override
  String get articleTextStandard => 'Normal';

  @override
  String get articleTextLarge => 'Grande';

  @override
  String get articleTextExtraLarge => 'Muy grande';

  @override
  String get articleReadingPreview =>
      'Elige un tamaño de letra cómodo. Se guardará tu elección.';

  @override
  String get articleBackToTop => 'Volver arriba';

  @override
  String get articleViewImage => 'Ampliar imagen';

  @override
  String get articleImageZoomHint =>
      'Pellizca para ampliar y arrastra para ver la imagen.';

  @override
  String get articleFontSaveFailed =>
      'Se cambió el tamaño de letra, pero no se pudo guardar.';

  @override
  String get articleTableHint =>
      'Desliza a izquierda o derecha para leer la tabla.';
}
