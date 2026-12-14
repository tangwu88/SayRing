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

// The SDK can emit an empty dictionary without batch counts. The transport
// must separately prove that an acknowledged read returned an empty data frame.
static inline BOOL CoolWearEmptyHistoryCallback(id data) {
    return [data isKindOfClass:NSDictionary.class] && [data count] == 0;
}

@interface CoolWearHistoryReadEvidence : NSObject
- (void)recordRequest:(NSNumber *)type serial:(uint8_t)serial;
- (void)recordAcknowledgement:(NSNumber *)type serial:(uint8_t)serial;
- (BOOL)hasAcknowledgedRequest:(NSNumber *)type;
- (void)recordEmptyReply:(NSNumber *)type;
- (BOOL)hasEmptyReply:(NSNumber *)type;
@end

@implementation CoolWearHistoryReadEvidence {
    NSMutableDictionary<NSNumber *, NSNumber *> *_requestSerials;
    NSMutableSet<NSNumber *> *_acknowledgedTypes;
    NSMutableSet<NSNumber *> *_emptyReplies;
}
- (instancetype)init {
    if ((self = [super init])) {
        _requestSerials = [NSMutableDictionary dictionary];
        _acknowledgedTypes = [NSMutableSet set];
        _emptyReplies = [NSMutableSet set];
    }
    return self;
}
- (void)recordRequest:(NSNumber *)type serial:(uint8_t)serial {
    _requestSerials[type] = @(serial);
    [_acknowledgedTypes removeObject:type];
    [_emptyReplies removeObject:type];
}
- (void)recordAcknowledgement:(NSNumber *)type serial:(uint8_t)serial {
    if ([_requestSerials[type] isEqual:@(serial)]) [_acknowledgedTypes addObject:type];
}
- (BOOL)hasAcknowledgedRequest:(NSNumber *)type {
    return [_acknowledgedTypes containsObject:type];
}
- (void)recordEmptyReply:(NSNumber *)type {
    if ([self hasAcknowledgedRequest:type]) [_emptyReplies addObject:type];
}
- (BOOL)hasEmptyReply:(NSNumber *)type {
    return [_emptyReplies containsObject:type];
}
@end

// 同一厂商协议的剩余数包含本包：iOS SDK 直接将前两个字节解为
// remainItemCount，第三字节为 curItemCount（未扣减）。末包为 1/1，
// 不是 0/1；重复包不能增加已收条数，ACK 和混合信封不能证明完成。
@interface CoolWearHistoryBatch : NSObject
@property(nonatomic) NSUInteger expected;
@property(nonatomic) BOOL finalSeen;
@property(nonatomic) BOOL malformed;
@property(nonatomic) BOOL settled;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary *> *rows;
@property(nonatomic, strong) NSMutableDictionary<NSNumber *, NSArray<NSDictionary *> *> *sleepGroups;
@property(nonatomic, strong) NSMutableSet<NSArray *> *sleepGroupContents;
- (void)acceptPayload:(id)payload key:(NSString *)key;
- (void)accept:(id)packet key:(NSString *)key;
- (NSString *)status;
@end
@implementation CoolWearHistoryBatch
- (instancetype)init {
    if ((self = [super init])) _rows = [NSMutableDictionary dictionary];
    return self;
}
- (void)addRows:(NSArray *)rows {
    for (id row in rows) {
        if (![row isKindOfClass:NSDictionary.class] || ![NSJSONSerialization isValidJSONObject:row]) {
            self.malformed = YES; continue;
        }
        NSData *bytes = [NSJSONSerialization dataWithJSONObject:row options:NSJSONWritingSortedKeys error:nil];
        NSString *fingerprint = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
        if (!fingerprint || (self.rows.count >= 16384 && !self.rows[fingerprint])) { self.malformed = YES; continue; }
        self.rows[fingerprint] = row;
    }
}

// CEDataParser returns one dictionary per sleep group. Every dictionary in
// the same callback repeats the group's transport counters. sleepInfos holds
// up to 15 stage transitions per group, after the SDK removes unused slots.
- (void)acceptSleepGroups:(NSArray *)groups remaining:(NSUInteger)remaining {
    if (remaining < groups.count || remaining > 16384 ||
        (!self.sleepGroups && (self.expected || self.rows.count || self.finalSeen))) {
        self.malformed = YES; return;
    }
    if (!self.sleepGroups) {
        self.sleepGroups = [NSMutableDictionary dictionary];
        self.sleepGroupContents = [NSMutableSet set];
    }
    self.expected = MAX(self.expected, remaining);
    self.finalSeen |= remaining == groups.count;
    for (NSUInteger i = 0; i < groups.count; i++) {
        id samples = groups[i][@"sleepInfos"];
        if (![samples isKindOfClass:NSArray.class] || ![samples count] || [samples count] > 15) {
            self.malformed = YES; return;
        }
        NSMutableArray *stages = [NSMutableArray array];
        for (id sample in samples) {
            if (![sample isKindOfClass:NSDictionary.class]) { self.malformed = YES; return; }
            NSNumber *time = CoolWearUnsigned(sample[@"SleepStartTime"], UINT32_MAX);
            NSNumber *stage = CoolWearUnsigned(sample[@"SleepType"], 255);
            if (!time || !stage) { self.malformed = YES; return; }
            [stages addObject:@{@"SleepStartTime": time, @"SleepType": stage}];
        }
        NSNumber *slot = @(remaining - i);
        NSArray *existing = self.sleepGroups[slot];
        if (existing) {
            if (![existing isEqual:stages]) { self.malformed = YES; return; }
            continue;
        }
        if ([self.sleepGroupContents containsObject:stages]) { self.malformed = YES; return; }
        NSArray *group = [stages copy];
        [self addRows:group];
        if (self.malformed) return;
        self.sleepGroups[slot] = group;
        [self.sleepGroupContents addObject:group];
    }
}

- (void)acceptPayload:(id)payload key:(NSString *)key {
    BOOL array = [payload isKindOfClass:NSArray.class];
    NSArray *packets = array ? payload : @[payload ?: NSNull.null];
    if (packets.count > 512) { self.malformed = YES; return; }
    if (array && packets.count && [key isEqualToString:@"sleepInfos"]) {
        id first = packets.firstObject;
        NSNumber *remaining = [first isKindOfClass:NSDictionary.class] ? CoolWearUnsigned(first[@"remainItemCount"], 65535) : nil;
        BOOL grouped = remaining != nil;
        for (id packet in packets) {
            if (![packet isKindOfClass:NSDictionary.class] ||
                ![CoolWearUnsigned(packet[@"curItemCount"], 255) isEqual:@(packets.count)] ||
                ![CoolWearUnsigned(packet[@"remainItemCount"], 65535) isEqual:remaining]) {
                grouped = NO; break;
            }
        }
        if (grouped) { [self acceptSleepGroups:packets remaining:remaining.unsignedIntegerValue]; return; }
    }
    for (id packet in packets) [self accept:packet key:key];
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
    if (self.sleepGroups) {
        if (count.unsignedIntegerValue || remain.unsignedIntegerValue) self.malformed = YES;
        return;
    }
    self.expected = MAX(self.expected, remain.unsignedIntegerValue);
    self.finalSeen |= remain.unsignedIntegerValue == count.unsignedIntegerValue;
    [self addRows:rows];
}
- (NSString *)status {
    NSUInteger received = self.sleepGroups ? self.sleepGroups.count : self.rows.count;
    if (!self.malformed && self.finalSeen && received == self.expected)
        return self.rows.count ? @"complete" : @"no_data";
    return self.rows.count || self.malformed || self.finalSeen ? @"partial" : @"not_received";
}
@end

static inline CoolWearHistoryBatch *CoolWearHistoryBatchForPacket(CoolWearHistoryBatch *batch) {
    return batch && !batch.settled ? batch : [CoolWearHistoryBatch new];
}

static inline NSString *CoolWearHistoryReadStatus(CoolWearHistoryBatch *batch, BOOL emptyReply) {
    NSString *status = [batch status] ?: @"not_received";
    if (emptyReply && [status isEqualToString:@"not_received"] && !batch.expected) return @"no_data";
    return status;
}

static inline BOOL CoolWearHistoryStatusesAreTerminal(NSDictionary<NSString *, NSString *> *statuses) {
    if (!statuses.count) return NO;
    for (NSString *status in statuses.allValues) {
        if (![status isEqual:@"complete"] && ![status isEqual:@"no_data"]) return NO;
    }
    return YES;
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
    BOOL complete = [status isEqual:@"complete"];
    if (!complete && (!batch.sleepGroups.count || batch.malformed)) return @[];
    NSArray *rows = batch.rows.allValues;
    for (NSDictionary *row in rows) {
        if (!CoolWearSampleDate(row[@"SleepStartTime"], now) || !CoolWearUnsigned(row[@"SleepType"], 255)) {
            batch.malformed = YES;
            return @[];
        }
    }
    if (!complete) {
        // A missing group keeps the history partial. A whole START-to-WAKEUP
        // sequence within one received group is still independently bounded.
        NSMutableArray *closed = [NSMutableArray array];
        for (NSArray *group in batch.sleepGroups.allValues) {
            [closed addObjectsFromArray:CoolWearClosedSleepSummaries(group, now)];
        }
        return closed;
    }
    NSArray *summaries = CoolWearClosedSleepSummaries(rows, now);
    if (summaries.count) batch.settled = YES;
    return summaries;
}
