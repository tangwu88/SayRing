import 'package:flutter/foundation.dart';
import '../domain/wellness_release_policy.dart';

import 'coolwear_wearable_bridge.dart';
import 'urion_wearable_bridge.dart';
import 'qring_wearable_bridge.dart';
import 'wearable_bridge.dart';
import 'wearable_routing.dart';
import 'yucheng_wearable_bridge.dart';

WearableBridge createProductionWearableBridge({
  WearableBridge? veepoo,
  WearableBridge? yucheng,
  WearableBridge? coolwear,
  WearableBridge? qring,
  WearableBridge? urion,
  WearableTransportPreferenceStore? preferenceStore,
  WellnessReleasePolicy? healthReleasePolicy,
}) => RoutedWearableBridge(
  urion:
      urion ??
      (!kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS)
          ? UrionWearableBridge(healthPolicy: healthReleasePolicy)
          : null),
  knownWatchFamiliesOnly:
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS,
  veepoo:
      veepoo ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? VeepooIosWearableBridge(healthReleasePolicy: healthReleasePolicy)
          : MethodChannelWearableBridge()),
  yucheng:
      yucheng ??
      YuchengWearableBridge(
        activitySleepOnly:
            !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS,
      ),
  coolwear:
      coolwear ??
      (!kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS)
          ? (defaultTargetPlatform == TargetPlatform.iOS
                ? CoolWearIosWearableBridge(
                    healthReleasePolicy: healthReleasePolicy,
                  )
                : CoolWearAndroidWearableBridge())
          : null),
  qring:
      qring ??
      (!kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS)
          ? (defaultTargetPlatform == TargetPlatform.iOS
                ? QRingIosWearableBridge(
                    healthReleasePolicy: healthReleasePolicy,
                  )
                : QRingWearableBridge(healthReleasePolicy: healthReleasePolicy))
          : null),
  restoreOnlyBoundDevice: true,
  requireOwnerScopedBinding: true,
  includeSystemConnectedCandidates:
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android),
  preferenceStore: preferenceStore,
);
