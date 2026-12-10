#pragma once
#import "CoolWearPolicy.h"

// Supplied SDK guide: 5 activity, 6 sleep, 8 heart, 40 oxygen,
// 47 temperature and 61 new RRI-HRV. Type 9 is only an envelope.
static inline NSString *CoolWearHistoryKey(NSInteger type) {
    return @{@5:@"sportInfos", @6:@"sleepInfos", @8:@"heartInfos",
             @40:@"data", @47:@"tempInfos", @61:@"hrvMetricsInfos"}[@(type)];
}
static inline NSString *CoolWearHistoryMetric(NSInteger type) {
    return @{@5:@"steps", @6:@"sleep", @8:@"heart_rate", @40:@"blood_oxygen",
             @47:@"body_temperature", @61:@"hrv"}[@(type)];
}

// The iOS SDK can emit a history callback with an empty Data dictionary.
// It supplies no batch counts or rows. Only a counted empty packet is no_data.
static inline BOOL CoolWearEmptyHistoryCallback(id data) {
    return [data isKindOfClass:NSDictionary.class] && [data count] == 0;
}

// 同一厂商协议的剩余数包含本包：iOS SDK 直接将前两个字节解为
// remainItemCount，第三字节为 curItemCount（未扣减）。末包为 1/1，
// 不是 0/1；重复包不能增加已收条数，ACK 和混合信封不能证明完成。
@interface CoolWearHistoryBatch : NSObject
@property(nonatomic) NSUInteger expected;
@property(nonatomic) BOOL finalSeen;
@property(nonatomic) BOOL malformed;
@property(nonatomic) BOOL settled;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary *> *rows;
- (void)accept:(id)packet key:(NSString *)key;
- (NSString *)status;
@end
@implementation CoolWearHistoryBatch
- (instancetype)init {
    if ((self = [super init])) _rows = [NSMutableDictionary dictionary];
    return self;
}
- (void)accept:(id)packet key:(NSString *)key {
    if (![packet isKindOfClass:NSDictionary.class]) { self.malformed = YES; return; }
    if (CoolWearEmptyHistoryCallback(packet)) return;
    NSNumber *count = CoolWearUnsigned(packet[@"curItemCount"], 255);
    NSNumber *remain = CoolWearUnsigned(packet[@"remainItemCount"], 65535);
    id rows = packet[key];
    if (!count || !remain || ![rows isKindOfClass:NSArray.class] || [rows count] != count.unsignedIntegerValue) {
        self.malformed = YES; return;
    }
    if (remain.unsignedIntegerValue < count.unsignedIntegerValue || remain.unsignedIntegerValue > 16384) {
        self.malformed = YES; return;
    }
    self.expected = MAX(self.expected, remain.unsignedIntegerValue);
    self.finalSeen |= remain.unsignedIntegerValue == count.unsignedIntegerValue;
    for (id row in rows) {
        if (![row isKindOfClass:NSDictionary.class] || self.rows.count >= 16384 ||
            ![NSJSONSerialization isValidJSONObject:row]) { self.malformed = YES; continue; }
        NSData *bytes = [NSJSONSerialization dataWithJSONObject:row options:NSJSONWritingSortedKeys error:nil];
        NSString *fingerprint = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
        if (fingerprint) self.rows[fingerprint] = row;
    }
}
- (NSString *)status {
    if (!self.malformed && self.finalSeen && self.rows.count == self.expected)
        return self.rows.count ? @"complete" : @"no_data";
    return self.rows.count || self.malformed || self.finalSeen ? @"partial" : @"not_received";
}
@end

static inline CoolWearHistoryBatch *CoolWearHistoryBatchForPacket(CoolWearHistoryBatch *batch) {
    return batch && !batch.settled ? batch : [CoolWearHistoryBatch new];
}

static inline NSDictionary *CoolWearHistoryValues(NSInteger type, NSDictionary *sample) {
    if (type == 61) return CoolWearRriHrvValues(sample);
    if (type == 47) return CoolWearSkinTemperatureValues(sample);
    if (type == 8 || type == 40) {
        NSNumber *value = CoolWearMeasurementValue(CoolWearHistoryMetric(type), sample);
        return value ? @{@"value": value} : nil;
    }
    if (type == 5) {
        NSNumber *steps = CoolWearUnsigned(sample[@"walkSteps"], 1000000);
        // iOS guide does not specify distance/calorie scale. Do not copy the
        // Android scale into a different SDK or silently invent those units.
        return steps ? @{@"value": steps} : nil;
    }
    return nil;
}

// REAL_SPORT (type 4) is a current cumulative snapshot, not the type 5
// history-completion protocol. Its count/remaining fields cannot prove that
// all activity or sleep history has been transferred.
static inline NSArray<NSDictionary *> *CoolWearCurrentActivitySamples(id data, NSDate *now) {
    NSArray *samples = CoolWearMetricSamples(data, @"sportInfos");
    if (samples.count > 16384) return @[];
    NSMutableArray *valid = [NSMutableArray array];
    for (NSDictionary *sample in samples) {
        NSDate *date = CoolWearSampleDate(sample[@"startSecs"], now);
        NSDictionary *values = CoolWearHistoryValues(5, sample);
        if (date && values) [valid addObject:@{@"date": date, @"values": values}];
    }
    return valid;
}

static inline NSString *CoolWearActivitySyncStatus(NSString *historyStatus, BOOL freshCurrent) {
    if (freshCurrent && (!historyStatus || [historyStatus isEqual:@"not_received"])) return @"current";
    return historyStatus ?: @"not_received";
}

// The supplied guide explicitly frames START(1) -> WAKEUP(4). Only bounded
// DEEP(2)/LIGHT(3) intervals count as sleep. Unknown codes stay unknown. No
// guessed terminal timestamp, REM, naps or SDK ownership date are produced.
static inline NSArray<NSDictionary *> *CoolWearClosedSleepSummaries(NSArray *rows, NSDate *now) {
    NSMutableDictionary *byTime = [NSMutableDictionary dictionary];
    NSMutableSet *conflicts = [NSMutableSet set];
    for (id row in rows) {
        if (![row isKindOfClass:NSDictionary.class]) continue;
        NSDate *date = CoolWearSampleDate(row[@"SleepStartTime"], now);
        NSNumber *stage = CoolWearUnsigned(row[@"SleepType"], 255);
        if (!date || !stage) continue;
        NSNumber *time = @((long long)date.timeIntervalSince1970);
        if (byTime[time] && ![byTime[time][@"SleepType"] isEqual:stage]) [conflicts addObject:time];
        byTime[time] = row;
    }
    NSArray *times = [[byTime allKeys] sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray *result = [NSMutableArray array];
    NSNumber *start = nil, *previous = nil;
    NSInteger previousStage = -1;
    double deep = 0, light = 0;
    for (NSNumber *time in times) {
        NSInteger stage = [byTime[time][@"SleepType"] integerValue];
        if ([conflicts containsObject:time]) { start = nil; previous = nil; continue; }
        if (stage == 1) { start = time; previous = time; previousStage = stage; deep = light = 0; continue; }
        if (!start || !previous) continue;
        double seconds = time.doubleValue - previous.doubleValue;
        if (time.doubleValue - start.doubleValue > 86400 || seconds <= 0) { start = nil; previous = nil; continue; }
        if (previousStage == 2) deep += seconds;
        if (previousStage == 3) light += seconds;
        if (stage == 4) {
            if (deep + light > 0) [result addObject:@{@"time":time, @"values":@{
                @"value":@((deep + light) / 3600), @"deepHours":@(deep / 3600), @"lightHours":@(light / 3600)}}];
            start = nil; previous = nil;
        } else { previous = time; previousStage = stage; }
    }
    return result;
}

// Call after the receive window. The settled batch can still supply its sync
// result, while a later independent push starts with its own counters.
static inline NSArray<NSDictionary *> *CoolWearSettleSleepHistoryBatch(CoolWearHistoryBatch *batch, NSDate *now) {
    NSString *status = [batch status];
    if ([status isEqual:@"no_data"]) {
        batch.settled = YES;
        return @[];
    }
    if (![status isEqual:@"complete"]) return @[];
    NSArray *rows = batch.rows.allValues;
    for (NSDictionary *row in rows) {
        if (!CoolWearSampleDate(row[@"SleepStartTime"], now) || !CoolWearUnsigned(row[@"SleepType"], 255)) {
            batch.malformed = YES;
            return @[];
        }
    }
    NSArray *summaries = CoolWearClosedSleepSummaries(rows, now);
    if (summaries.count) batch.settled = YES;
    return summaries;
}
