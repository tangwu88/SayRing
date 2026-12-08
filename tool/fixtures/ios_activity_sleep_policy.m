#import "SayRingActivitySleepPolicy.h"

static NSUInteger checked = 0;
static void check(BOOL value) { checked++; if (!value) abort(); }

int main(void) { @autoreleasepool {
    for (NSString *metric in @[@"heart_rate", @"blood_oxygen", @"blood_pressure", @"blood_glucose", @"body_temperature", @"hrv", @"stress", @"ecg", @"body_composition", @"blood_composition", @"unknown"])
        check(!SRActivitySleepMetricAllowed(metric));
    for (NSString *metric in @[@"steps", @"distance", @"calories", @"sleep"]) check(SRActivitySleepMetricAllowed(metric));
    check(!SRActivitySleepMetricAllowed(NSNull.null));
    for (NSString *command in @[@"startMeasurement", @"stopMeasurement", @"readHeartRateWarning", @"setHeartRateWarning", @"calibrateBloodPressure", @"calibrateBloodGlucose", @"unknownCommand"])
        check(!SRActivitySleepCommandAllowed(command, @{}));
    for (NSString *command in @[@"readDeviceFeature", @"writeDeviceFeature", @"triggerDeviceAction"]) {
        for (NSString *feature in @[@"health_assessment", @"health_reminders", @"blood_pressure_calibration", @"blood_glucose_calibration", @"new_health_feature"])
            check(!SRActivitySleepCommandAllowed(command, @{@"feature": feature}));
        for (NSString *feature in @[@"camera", @"gesture_control", @"find_watch", @"call_reminder", @"health_monitoring"])
            check(SRActivitySleepCommandAllowed(command, @{@"feature": feature}));
    }
    for (NSString *command in @[@"scanDevices", @"connect", @"disconnect", @"configureRecoveryTarget", @"prepareRememberedDevice", @"syncHealthData", @"getDeviceDetails", @"stopSport", @"saveGalleryImage", @"readAutoMeasureSettings", @"setAutoMeasureSetting", @"readAutoMeasureIntervals", @"setAutoMeasureInterval"])
        check(SRActivitySleepCommandAllowed(command, @{}));

    // Exercise the real native policy that runs before the vendor handler.
    // Allow only an explicit CoreBluetooth target; never grant sensor access.
    check(SRActivitySleepCommandAllowed(@"pulseHealthReminder", @{@"expectedDeviceId": @"00000000-0000-4000-8000-000000000001"}));
    check(!SRActivitySleepCommandAllowed(@"pulseHealthReminder", @{}));
    for (id identifier in @[@"", @"synthetic-name", @"coolwear:00000000-0000-4000-8000-000000000001", @42, NSNull.null, @[]])
        check(!SRActivitySleepCommandAllowed(@"pulseHealthReminder", @{@"expectedDeviceId": identifier}));
    check(!SRActivitySleepMetricAllowed(@"heart_rate"));
    check(!SRActivitySleepCommandAllowed(@"startMeasurement", @{@"metric": @"heart_rate"}));
    NSDictionary *hapticAcknowledgement = @{@"accepted": @YES, @"acknowledged": @YES};
    check(SRActivitySleepResult(@"pulseHealthReminder", hapticAcknowledgement) == hapticAcknowledgement);

    NSDictionary *caps = @{@"resolved": @YES, @"metrics": @[@"steps", @"sleep", @"hrv"], @"historyMetrics": @[@"sleep", @"blood_oxygen"], @"manualMetrics": @[@"heart_rate"], @"features": @[@"camera", @"health_monitoring"], @"integratedFeatures": @[@"health_assessment", @"find_watch"], @"sportModes": @[@"walking"]};
    NSDictionary *filtered = SRActivitySleepCapabilities(caps);
    check([filtered[@"metrics"] isEqual:@[@"steps", @"sleep"]]);
    check([filtered[@"historyMetrics"] isEqual:@[@"sleep"]]);
    check([filtered[@"manualMetrics"] count] == 0);
    check([filtered[@"features"] isEqual:@[@"camera", @"health_monitoring"]]);
    check([filtered[@"integratedFeatures"] isEqual:@[@"find_watch"]]);
    check([filtered[@"sportModes"] isEqual:caps[@"sportModes"]]);
    check([SRActivitySleepEvent(@"capabilitiesUpdated", caps) isEqual:filtered]);
    check([caps[@"manualMetrics"] count] == 1); // Do not mutate device/source state.

    NSDictionary *sleep = @{@"id":@"synthetic-sleep", @"type":@"sleep", @"values":@{@"value":@7, @"deepHours":@2, @"heartRate":@90, @"score":@88}, @"measuredAt":@"2026-10-06T16:00:00Z", @"sleepTimeline":@{@"sdkDate":@"2026-10-07", @"sessions":@[]}, @"samples":@[@90]};
    NSDictionary *heart = @{@"id":@"synthetic-heart", @"type":@"heart_rate", @"values":@{@"value":@90}};
    NSDictionary *step = @{@"id":@"synthetic-steps", @"type":@"steps", @"values":@{@"value":@123, @"blood_oxygen":@98}};
    NSArray *records = SRActivitySleepResult(@"syncHealthData", @[sleep, heart, step, NSNull.null]);
    check(records.count == 2);
    check([records[0][@"values"] isEqual:@{@"value":@7, @"deepHours":@2}]);
    check([records[1][@"values"] isEqual:@{@"value":@123}]);
    check([records[0][@"sleepTimeline"] isEqual:sleep[@"sleepTimeline"]]);
    check(records[0][@"samples"] == nil);
    NSDictionary *pressure = @{@"type": @"blood_pressure", @"source": @"wearable",
        @"origin": @"watch_history", @"deviceId": @"target", @"values": @{@"systolic": @123, @"diastolic": @78}};
    NSDictionary *ecg = @{@"type": @"ecg", @"source": @"wearable", @"origin": @"watch_history",
        @"deviceId": @"target", @"rawVersion": @2, @"samples": @[@0.1, @0.3, @(-0.2)],
        @"values": @{@"meanHeartRate": @73, @"sampleFrequency": @250, @"deviceAbnormalFlags": @1}};
    NSMutableDictionary *otherTarget = [ecg mutableCopy];
    otherTarget[@"deviceId"] = @"different";
    NSMutableDictionary *manualEcg = [ecg mutableCopy];
    manualEcg[@"origin"] = @"app_measurement";
    NSArray *proMetrics = @[@"blood_pressure", @"ecg"];
    NSDictionary *proCaps = SRW9HealthResult(@"getCapabilities", caps, @"target", @"SD-Watch-W9Pro", proMetrics, @[]);
    check([proCaps[@"metrics"] isEqual:@[@"steps", @"sleep", @"blood_pressure", @"ecg"]]);
    check([proCaps[@"historyMetrics"] isEqual:@[@"sleep", @"blood_pressure", @"ecg"]]);
    check([proCaps[@"manualMetrics"] count] == 0);
    NSMutableDictionary *proManual = [caps mutableCopy];
    proManual[@"manualMetrics"] = @[@"blood_pressure", @"ecg", @"blood_glucose"];
    proCaps = SRW9HealthResult(@"getCapabilities", proManual, @"target", @"SD-Watch-W9Pro", proMetrics, proMetrics);
    check([proCaps[@"manualMetrics"] isEqual:proMetrics]);
    proCaps = SRW9HealthResult(@"getCapabilities", proManual, @"target", @"SD-Watch-W9Pro", proMetrics, @[@"ecg", @"blood_glucose"]);
    check([proCaps[@"manualMetrics"] isEqual:@[@"ecg"]]);
    check(!SRActivitySleepCommandAllowed(@"startMeasurement", @{@"metric": @"ecg"}));
    check(!SRActivitySleepCommandAllowed(@"startMeasurement", @{@"metric": @"blood_pressure"}));
    check(!SRActivitySleepCommandAllowed(@"setW9Measurement", @{@"metric": @"ecg"}));
    NSArray *proRows = SRW9HealthResult(@"syncHealthData", @[sleep, pressure, ecg, otherTarget, manualEcg], @"target", @"SD-Watch-W9Pro", proMetrics, @[]);
    check(proRows.count == 3);
    check([proRows[1][@"values"] isEqual:pressure[@"values"]]);
    check([proRows[1][@"deviceId"] isEqual:@"veepoo:target"]);
    check([proRows[1][@"sourceModel"] isEqual:@"SD-Watch-W9Pro"]);
    check([proRows[1][@"sourceVendor"] isEqual:@"veepoo"]);
    check([proRows[1][@"sourceDeviceCategory"] isEqual:@"watch"]);
    check([proRows[2][@"samples"] isEqual:ecg[@"samples"]]);
    check(proRows[2][@"values"][@"deviceAbnormalFlags"] == nil);
    check([SRActivitySleepResult(@"syncHealthData", @[pressure, ecg]) count] == 0);
    check([SRW9HealthResult(@"syncHealthData", @[pressure, ecg], @"target", @"SD-Watch-W9Pro", @[@"ecg"], @[]) count] == 1);
    NSDictionary *liveEcg = SRW9MeasurementEvent(@"healthRecord", manualEcg, @"target", @"SD-Watch-W9Pro", proMetrics, 17);
    check([liveEcg[@"deviceId"] isEqual:@"veepoo:target"]);
    check([liveEcg[@"w9MeasurementId"] isEqual:@17]);
    check([liveEcg[@"origin"] isEqual:@"app_measurement"]);
    check([liveEcg[@"samples"] isEqual:manualEcg[@"samples"]]);
    check(liveEcg[@"values"][@"deviceAbnormalFlags"] == nil);
    check(SRActivitySleepEvent(@"healthRecord", manualEcg) == nil);
    check(SRW9MeasurementEvent(@"healthRecord", manualEcg, @"different", @"SD-Watch-W9Pro", proMetrics, 17) == nil);
    check(SRW9MeasurementEvent(@"healthRecord", manualEcg, @"target", @"SD-Watch-W9Pro", @[@"blood_pressure"], 17) == nil);
    check(SRW9MeasurementEvent(@"healthRecord", ecg, @"target", @"SD-Watch-W9Pro", proMetrics, 17) == nil);
    check(SRW9MeasurementEvent(@"healthRecord", manualEcg, @"target", @"SD-Watch-W9Pro", proMetrics, 0) == nil);
    NSDictionary *progress = @{
        @"deviceId": @"target", @"metric": @"blood_pressure", @"progress": @37, @"unexpected": @"raw"
    };
    NSDictionary *liveProgress = SRW9MeasurementEvent(@"measurementProgress", progress, @"target", @"SD-Watch-W9Pro", proMetrics, 18);
    check([liveProgress isEqual:@{
        @"deviceId": @"veepoo:target", @"metric": @"blood_pressure", @"progress": @37, @"w9MeasurementId": @18
    }]);
    check(SRActivitySleepEvent(@"measurementProgress", progress) == nil);
    check(SRW9MeasurementEvent(@"measurementProgress", progress, @"target", @"SD-Watch-W9Pro", @[@"ecg"], 18) == nil);
    NSDictionary *measurementError = @{
        @"deviceId": @"target", @"metric": @"ecg", @"code": @"MEASUREMENT_FAILED", @"message": @"test"
    };
    check([SRW9MeasurementEvent(@"error", measurementError, @"target", @"SD-Watch-W9Pro", proMetrics, 18)[@"code"] isEqual:@"MEASUREMENT_FAILED"]);
    check(SRW9MeasurementEvent(@"healthDataReady", progress, @"target", @"SD-Watch-W9Pro", proMetrics, 18) == nil);
    check(SRActivitySleepEvent(@"healthRecord", heart) == nil);
    check(SRActivitySleepEvent(@"measurementProgress", @{@"metric":@"heart_rate"}) == nil);
    check(SRActivitySleepEvent(@"healthDataReady", @{@"metric":@"ecg"}) == nil);
    check([SRActivitySleepEvent(@"healthDataReady", @{}) isEqual:@{}]);
    NSDictionary *timelineEvent = @{@"sleepTimeline":@{@"sdkDate":@"2026-10-07", @"rawSummary":@{@"deepSeconds":@7200, @"score":@95, @"meanHeartRate":@72}}};
    NSDictionary *timelineProjection = SRActivitySleepEvent(@"sleepDay", timelineEvent);
    check([timelineProjection[@"sleepTimeline"][@"rawSummary"] isEqual:@{@"deepSeconds":@7200}]);
    check([timelineEvent[@"sleepTimeline"][@"rawSummary"][@"score"] isEqual:@95]);
    check([SRActivitySleepEvent(@"reconnected", @{@"id":@"synthetic-target"}) isEqual:@{@"id":@"synthetic-target"}]);
    NSDictionary *batch = SRActivitySleepResult(@"syncHealthData", @{@"records":@[heart, step], @"statuses":@{@"steps":@"complete", @"blood_oxygen":@"partial", @"sleep":@"no_data"}});
    check([batch[@"records"] count] == 1);
    check([batch[@"statuses"] isEqual:@{@"steps":@"complete", @"sleep":@"no_data"}]);
    check(SRActivitySleepRecord(@{@"type":@"sleep", @"values":NSNull.null}) == nil);
    NSError *error = [NSError errorWithDomain:@"synthetic" code:1 userInfo:nil];
    check(SRActivitySleepResult(@"syncHealthData", error) == error);
    NSArray *sport = SRActivitySleepResult(@"readSportRecords", @[@{@"id":@"synthetic-sport", @"mode":@"walking", @"steps":@123, @"heartRate":@90, @"maximumHeartRate":@120}]);
    check([sport[0] isEqual:@{@"id":@"synthetic-sport", @"mode":@"walking", @"steps":@123}]);
    // Synthetic grants never bypass the hard manual/medical ceiling.
    check(SRConfigureReadOnlyHealthLease(@{@"metrics": @[@"heart_rate", @"hrv", @"blood_oxygen"], @"validForSeconds": @60}));
    check(SRActivitySleepMetricAllowed(@"heart_rate"));
    check([SRActivitySleepEvent(@"sportData", @{@"steps":@12,@"heartRate":@88})[@"heartRate"] isEqual:@88]);
    check(SRActivitySleepMetricAllowed(@"hrv"));
    check(!SRActivitySleepMetricAllowed(@"body_temperature"));
    check(!SRActivitySleepMetricAllowed(@"blood_pressure"));
    check(!SRActivitySleepCommandAllowed(@"startMeasurement", @{@"metric": @"heart_rate"}));
    check([SRActivitySleepRecord(heart)[@"values"] isEqual:@{@"value": @90}]);
    check([SRActivitySleepCapabilities(caps)[@"metrics"] isEqual:@[@"steps", @"sleep", @"hrv"]]);
    NSDictionary *granted = SRActivitySleepResult(@"syncHealthData", @{@"records":@[heart, step], @"statuses":@{@"heart_rate":@"complete", @"blood_pressure":@"partial", @"steps":@"no_data"}});
    check([granted[@"records"] count] == 2);
    check([granted[@"statuses"] isEqual:@{@"heart_rate":@"complete", @"steps":@"no_data"}]);
    check(!SRConfigureReadOnlyHealthLease(@{@"metrics": @[@"blood_pressure"], @"validForSeconds": @60}));
    check(!SRActivitySleepMetricAllowed(@"heart_rate"));
    check(!SRConfigureReadOnlyHealthLease(@{@"metrics": @[@"heart_rate"], @"validForSeconds": @YES}));
    check(!SRConfigureReadOnlyHealthLease(@{@"metrics": @[@"heart_rate"], @"validForSeconds": @301}));
    check(!SRConfigureReadOnlyHealthLease(@{@"metrics": @[@"heart_rate"], @"validForSeconds": @0}));
    check(SRConfigureReadOnlyHealthLease(@{@"metrics": @[], @"validForSeconds": @0}));
    check(!SRActivitySleepMetricAllowed(@"hrv"));
    check(SRActivitySleepMetricAllowed(@"sleep"));
    // The new binary must explicitly ACK the distinct manual lease. The read
    // grant above is not a server permission to start a physiological command.
    check(SRConfigureReadOnlyHealthLease(@{@"metrics": @[@"heart_rate", @"hrv", @"blood_oxygen", @"body_temperature", @"stress"], @"validForSeconds": @60}));
    check(!SRManualHealthMetricAllowed(@"heart_rate"));
    check(!SRManualHealthMetricAllowed(@"body_temperature"));
    check(!SRActivitySleepCommandAllowed(@"startMeasurement", @{@"metric":@"body_temperature"}));
    check(SRConfigureManualHealthLease(@{@"metrics": @[@"heart_rate", @"hrv", @"blood_oxygen", @"body_temperature"], @"validForSeconds": @60}));
    for (NSString *metric in SRManualHealthCatalogue()) {
        check(SRManualHealthMetricAllowed(metric));
        check(SRActivitySleepCommandAllowed(@"startMeasurement", @{@"metric":metric}));
        check(SRActivitySleepCommandAllowed(@"stopMeasurement", @{@"metric":metric}));
        check(SRActivitySleepEvent(@"measurementProgress", @{@"metric":metric, @"progress":@0}) != nil);
    }
    check([SRActivitySleepCapabilities(caps)[@"manualMetrics"] isEqual:@[@"heart_rate"]]);
    NSDictionary *skinRecord = @{@"type":@"body_temperature", @"origin":@"app_measurement", @"values":@{@"value":@34.5, @"skinTemperature":@34.5, @"stress":@99}};
    check([SRActivitySleepRecord(skinRecord)[@"values"] isEqual:@{@"value":@34.5, @"skinTemperature":@34.5}]);
    check(SRActivitySleepRecord(@{@"type":@"heart_rate", @"origin":@"app_measurement", @"values":@{@"value":@72}}) != nil);
    SRManualHealthLease()[@"deadline"] = @(NSProcessInfo.processInfo.systemUptime - 1);
    check(!SRManualHealthMetricAllowed(@"heart_rate"));
    check(!SRManualHealthMetricAllowed(@"body_temperature"));
    check(SRActivitySleepRecord(skinRecord) == nil);
    check(SRActivitySleepCommandAllowed(@"stopMeasurement", @{@"metric":@"body_temperature"}));
    check(!SRActivitySleepCommandAllowed(@"startMeasurement", @{@"metric":@"heart_rate"}));
    check(SRActivitySleepCommandAllowed(@"stopMeasurement", @{@"metric":@"heart_rate"}));
    check(!SRConfigureManualHealthLease(@{@"metrics":@[@"stress"], @"validForSeconds":@60}));
    check(!SRManualHealthMetricAllowed(@"heart_rate"));
    check(SRActivitySleepMetricAllowed(@"heart_rate"));
    check(SRActivitySleepCommandAllowed(@"stopMeasurement", @{@"metric":@"heart_rate"}));
    check(SRActivitySleepRecord(@{@"type":@"heart_rate", @"origin":@"app_measurement", @"values":@{@"value":@72}}) == nil);
    check(!SRConfigureManualHealthLease(@{@"metrics":@[@"heart_rate"], @"validForSeconds":@YES}));
    check(SRConfigureManualHealthLease(@{@"metrics":@[], @"validForSeconds":@0}));
    SRCloseReadOnlyHealthLease();
    printf("Activity/sleep + read-only native policy: %lu assertions passed\n", (unsigned long)checked);
} return 0; }
