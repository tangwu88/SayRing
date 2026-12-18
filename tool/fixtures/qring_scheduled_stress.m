#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import "QRingRecordMapping.h"

typedef void (^FlutterResult)(id);
typedef void (^Reply)(NSArray *, NSError *);
static Reply reply;
static void (^timeout)(void);
static BOOL permitted;
static NSUInteger checks, finishes;
static void check(BOOL ok) {
    checks++;
    if (!ok) { fprintf(stderr, "Scheduled stress check %lu failed\n", (unsigned long)checks); exit(1); }
}
static BOOL SRActivitySleepMetricAllowed(NSString *name) { return permitted && [name isEqual:@"stress"]; }
static void QRingOnMain(void (^job)(void)) { job(); }
#define dispatch_after(when, queue, job) timeout = [job copy]

@interface QCStressModel : NSObject
@property(nonatomic, copy) NSString *date;
@property(nonatomic) NSInteger secondInterval;
@property(nonatomic, copy) NSArray *stresses;
@end
@implementation QCStressModel
@end
@interface QCSDKCmdCreator : NSObject
@end
@implementation QCSDKCmdCreator
+ (void)getSchedualStressDataWithDates:(NSArray *)days finished:(Reply)job {
    check(reply == nil && [days isEqual:@[@0,@1,@2,@3,@4,@5,@6]]);
    reply = [job copy];
}
@end

@interface Bridge : NSObject
@property(nonatomic, copy) FlutterResult pendingSync;
@property(nonatomic) NSUInteger syncGeneration, syncPhaseGeneration, connectionGeneration, trendGeneration;
@property(nonatomic) BOOL receivedPressureDay, connected, supports;
@property(nonatomic, copy) NSString *connectedID, *recoveryContext, *trendOwner, *trendDevice;
@property(nonatomic, strong) NSMutableDictionary *syncStatuses;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSMutableIndexSet *> *syncCompletedDays;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *trendReadbacks;
@property(nonatomic, strong) NSMutableArray *syncRecords;
@end
@implementation Bridge
- (BOOL)isResolved { return self.connected; }
- (BOOL)hasTrend:(NSString *)metric { return self.supports && [metric isEqual:@"stress"]; }
- (NSDictionary *)record:(NSString *)name date:(NSDate *)date values:(NSDictionary *)values
                   unit:(NSString *)unit origin:(NSString *)origin {
    return @{@"type":name, @"at":date, @"value":values[@"value"], @"origin":origin};
}
// REAL_SCHEDULED_STRESS_METHODS
@end

static Bridge *make(void) {
    reply = nil; timeout = nil; permitted = YES; finishes = 0;
    Bridge *b = [Bridge new];
    b.connected = b.supports = YES;
    b.connectedID = @"fixture";
    b.recoveryContext = @"owner";
    b.syncStatuses = [@{@"stress":@"no_data", @"hrv":@"complete"} mutableCopy];
    b.syncCompletedDays = [@{@"stress":[NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0,7)]} mutableCopy];
    b.syncRecords = [@[@{@"type":@"hrv"}] mutableCopy];
    b.pendingSync = ^(id result) { finishes++; check([result[@"statuses"][@"hrv"] isEqual:@"complete"]); };
    return b;
}
static QCStressModel *day(NSString *date, NSInteger seconds, NSArray *values) {
    QCStressModel *m = [QCStressModel new];
    m.date = date; m.secondInterval = seconds; m.stresses = values;
    return m;
}

int main(void) { @autoreleasepool {
    [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneWithName:@"Asia/Shanghai"]];
    NSCalendar *cal = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    NSDate *today = [cal startOfDayForDate:NSDate.date];
    NSDate *start = [cal dateByAddingUnit:NSCalendarUnitDay value:-2 toDate:today options:0];
    NSDateFormatter *fmt = [NSDateFormatter new];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat = @"yyyy-MM-dd";
    NSString *label = [fmt stringFromDate:start];
    NSArray *rows = @[day(label,1800,@[@0,@31,@0,@54])];

    Bridge *b = make();
    [b finishWithScheduledStressIfNeeded];
    check(reply && !finishes && [b.syncStatuses[@"stress"] isEqual:@"pending"]);
    reply(rows, nil);
    check(finishes == 1 && [b.syncStatuses[@"stress"] isEqual:@"complete"]);
    check(b.syncRecords.count == 3);
    check([b.syncRecords[1][@"at"] isEqual:[start dateByAddingTimeInterval:1800]]);
    check([b.syncRecords[2][@"at"] isEqual:[start dateByAddingTimeInterval:5400]]);
    check([b.syncRecords[2][@"value"] isEqual:@54] && [b.syncRecords[2][@"origin"] isEqual:@"watch_history"]);
    reply(rows,nil); timeout();
    check(finishes == 1 && b.syncRecords.count == 3);

    for (int i = 0; i < 6; i++) {
        b = make();
        switch (i) {
            case 0: b.receivedPressureDay = YES; break;
            case 1: b.syncStatuses[@"stress"] = @"complete"; break;
            case 2: b.syncStatuses[@"stress"] = @"partial"; break;
            case 3: [b.syncCompletedDays[@"stress"] removeIndex:4]; break;
            case 4: b.supports = NO; break;
            case 5: permitted = NO; break;
        }
        [b finishWithScheduledStressIfNeeded];
        check(!reply && finishes == 1 && b.syncRecords.count == 1);
    }

    for (int i = 0; i < 9; i++) {
        b = make();
        [b finishWithScheduledStressIfNeeded];
        switch (i) {
            case 0: b.connectedID = @"other"; break;
            case 1: b.recoveryContext = @"other"; break;
            case 2: b.connectionGeneration++; break;
            case 3: permitted = NO; break;
            case 4: timeout(); break;
            case 5: b.syncGeneration++; break;
            case 6: b.syncPhaseGeneration++; break;
            case 7: b.connected = NO; break;
            case 8: b.supports = NO; break;
        }
        reply(rows,nil);
        timeout();
        check(b.syncRecords.count == 1);
        if (i == 5 || i == 6) check(finishes == 0);
        else check(finishes == 1 && [b.syncStatuses[@"stress"] isEqual:@"partial"]);
    }
    b = make(); [b finishWithScheduledStressIfNeeded]; reply(nil, [NSError errorWithDomain:@"fixture" code:1 userInfo:nil]);
    check([b.syncStatuses[@"stress"] isEqual:@"partial"]);
    b = make(); [b finishWithScheduledStressIfNeeded]; reply(@[],nil);
    check([b.syncStatuses[@"stress"] isEqual:@"no_data"]);
    b = make(); [b finishWithScheduledStressIfNeeded];
    reply(@[NSNull.null,day(@"bad",1,@[@11]),day(@"1999-01-01",1800,@[@25]),day(label,0,@[@36])],nil);
    check([b.syncStatuses[@"stress"] isEqual:@"partial"] && b.syncRecords.count == 1);
    b = make(); [b finishWithScheduledStressIfNeeded];
    reply(@[day(label,3600,@[@YES,@0,@1.5,@101,@(-1),NSNull.null,@"30",@22]),rows.firstObject],nil);
    check([b.syncStatuses[@"stress"] isEqual:@"partial"] && b.syncRecords.count == 2);
    check([b.syncRecords.lastObject[@"at"] isEqual:[start dateByAddingTimeInterval:7*3600]]);
    b = make(); [b finishWithScheduledStressIfNeeded];
    reply(@[day(label,43200,@[@1,@100,@42])],nil);
    check(b.syncRecords.count == 3 && [b.syncRecords.lastObject[@"value"] isEqual:@100]);
    printf("QRing scheduled stress: %lu assertions passed\n",(unsigned long)checks);
} return 0; }
