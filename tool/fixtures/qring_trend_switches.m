#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

// Use the production switch sequence and capability projection against controlled SDK replies.
typedef void (^FlutterResult)(id);
typedef void (^QRingNext)(void);
typedef void (^SwitchReply)(BOOL, NSError *);
static NSMutableArray<QRingNext> *timers;
static SwitchReply stressReply, hrvReply;
static NSUInteger checks, pressureCalls, hrvCalls;
static BOOL allowStress, allowHrv;
static void check(BOOL ok) {
    checks++;
    if (!ok) { fprintf(stderr, "Switch check %lu failed\n", (unsigned long)checks); exit(1); }
}
static BOOL SRActivitySleepMetricAllowed(NSString *name) {
    return [name isEqual:@"hrv"] ? allowHrv : allowStress;
}
static void QRingOnMain(QRingNext job) { job(); }
#define dispatch_after(when, queue, job) [timers addObject:[job copy]]
static NSString *const QCBandFeatureAppManual = @"manual", *const QCBandFeatureManualHeartRate = @"manualHeart",
    *const QCBandFeatureBloodOxygen = @"oxygen", *const QCBandFeatureManualBloodOxygen = @"manualOxygen",
    *const QCBandFeatureBloodPressure = @"bp", *const QCBandFeatureTemperature = @"temperature",
    *const QCBandFeatureHRV = @"HRV", *const QCBandFeatureStress = @"Pressure";
@interface QCSDKCmdCreator : NSObject
@end
@implementation QCSDKCmdCreator
+ (void)getSchedualHeartRateInfoWithSuccess:(void (^)(BOOL,NSInteger,NSInteger,NSInteger,NSInteger))ok fail:(QRingNext)fail {
    fail(); ok(YES, 1, 2, 3, 4);
}
+ (void)getSchedualBOInfoSuccess:(void (^)(BOOL))ok fail:(QRingNext)fail { fail(); }
+ (void)getSchedualStressStatusWithFinshed:(SwitchReply)done { pressureCalls++; stressReply = done; }
+ (void)getSchedualHRVWithFinshed:(SwitchReply)done { hrvCalls++; hrvReply = done; }
@end
@interface Bridge : NSObject
@property NSUInteger connectionGeneration, trendGeneration, syncGeneration, syncPhaseGeneration, monitoringPoisonGeneration;
@property (copy) NSString *connectedID, *recoveryContext, *trendDevice, *trendOwner;
@property (strong) NSDictionary *featureList;
@property (strong) NSMutableDictionary *trendReadbacks, *syncStatuses;
@property BOOL pendingSync;
@property NSUInteger events, advances;
@end
@implementation Bridge
- (BOOL)isResolved { return YES; }
- (BOOL)factoryInitializationPending { return NO; }
- (BOOL)canOpenRemoteCamera { return NO; }
- (BOOL)supportsGesture { return NO; }
- (id)error:(NSString *)name message:(NSString *)s { return name; }
- (void)emit:(NSString *)event payload:(NSDictionary *)payload {
    check([event isEqual:@"capabilitiesUpdated"] && [payload[@"deviceId"] isEqual:self.connectedID]);
    self.events++;
}
- (void)finishTimedOutHealthSyncForGeneration:(NSUInteger)generation { self.pendingSync = NO; }
- (void)syncDay:(NSInteger)day phase:(NSInteger)phase { check(day == 0 && phase == 4); self.advances++; }
// PRODUCTION_TREND_METHODS
@end
static Bridge *make(void) {
    timers = [NSMutableArray new]; stressReply = nil; hrvReply = nil;
    pressureCalls = hrvCalls = 0; allowHrv = allowStress = YES;
    Bridge *b = [Bridge new];
    b.connectionGeneration = 3; b.connectedID = @"A"; b.recoveryContext = @"owner1";
    b.featureList = @{@"oxygen": @YES, @"manual": @YES};
    b.pendingSync = YES; b.syncStatuses = [NSMutableDictionary new];
    return b;
}
int main(void) { @autoreleasepool {
    Bridge *b = make();
    __block id settings;
    __block NSUInteger completions = 0;
    [b readAutoSettings:^(id value) { settings = value; completions++; }];
    check(pressureCalls == 1 && hrvCalls == 0);
    stressReply(NO, nil); stressReply(YES, nil);
    check(hrvCalls == 1 && b.events == 1);
    hrvReply(YES, nil);
    for (QRingNext timer in timers.copy) timer();
    check(completions == 1 && [settings isEqual:(@{@"stress": @NO, @"hrv": @YES})]);
    check(b.events == 2);
    NSDictionary *caps = [b capabilities];
    for (NSString *metric in @[@"stress", @"hrv"]) {
        check([caps[@"metrics"] containsObject:metric]);
        check(![caps[@"manualMetrics"] containsObject:metric]);
    }
    [b syncTrends];
    check(b.advances == 1 && pressureCalls == 1 && hrvCalls == 1);
    b.recoveryContext = @"owner2";
    check(![b hasTrend:@"hrv"] && ![b hasTrend:@"stress"]);
    b = make();
    [b syncTrends];
    check(pressureCalls == 1 && hrvCalls == 0);
    timers.firstObject(); // pressure times out, HRV must still be read.
    check(hrvCalls == 1);
    stressReply(YES, nil); hrvReply(NO, nil);
    check(b.advances == 1 && ![b hasTrend:@"stress"] && [b hasTrend:@"hrv"]);
    check([b.syncStatuses isEqual:(@{@"hrv": @"pending"})]);
    [b syncTrends];
    check(pressureCalls == 1 && hrvCalls == 1);
    b.connectionGeneration++;
    check(![b hasTrend:@"hrv"]);
    b = make();
    b.featureList = @{@"manual": @YES, @"Pressure": @YES};
    [b syncTrends];
    check(!pressureCalls && hrvCalls == 1);
    hrvReply(NO, [NSError errorWithDomain:@"test" code:1 userInfo:nil]);
    check([b hasTrend:@"stress"] && ![b hasTrend:@"hrv"]);
    check([[b capabilities][@"manualMetrics"] containsObject:@"stress"]);
    b = make(); allowHrv = NO;
    [b syncTrends]; allowStress = NO; stressReply(YES, nil);
    check(!hrvCalls && !b.events && ![b hasTrend:@"stress"]);
    b = make(); [b syncTrends]; b.connectedID = @"B"; stressReply(YES, nil);
    check(!b.pendingSync && !b.events && !hrvCalls && ![b hasTrend:@"stress"]);
    b = make(); [b syncTrends]; b.syncGeneration++; stressReply(YES, nil);
    check(!b.events && !hrvCalls && !b.advances);
    b = make(); b.monitoringPoisonGeneration = b.connectionGeneration; [b syncTrends];
    check(!pressureCalls && !hrvCalls && b.advances == 1);
    printf("QRing trend switches: %lu assertions passed\n", (unsigned long)checks);
} }
