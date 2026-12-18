// Foundation-only harness for the exact installer completion path from the patched app.
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#include <assert.h>

#define localize(key, comment) (key)
#include "progress.inc"
#include "renderer.inc"

@interface TestSession : NSObject
@end
@implementation TestSession
- (void)invalidateSessionCancelingTasks:(BOOL)cancel resetSession:(BOOL)reset {}
@end

@interface MinecraftResourceDownloadTask : NSObject
@property (strong) NSProgress *progress;
@property (strong) dispatch_group_t installation;
@property (strong) NSMutableDictionary *metadata;
@property (strong) NSMutableArray *fileList;
@property (strong) TestSession *manager;
@property NSUInteger verifiedFiles;
@property NSUInteger launched;
@property BOOL failed;
@property BOOL cached;
@end

@implementation MinecraftResourceDownloadTask
- (void)prepareForDownload {
    self.progress = [NSProgress progressWithTotalUnitCount:585400000];
    self.progress.completedUnitCount = 585399999;
    self.fileList = [NSMutableArray array];
    self.manager = [TestSession new];
}
- (void)finishDownloadWithErrorString:(NSString *)message {
    self.failed = YES;
    [self.progress cancel];
}
- (void)downloadVersionMetadata:(NSDictionary *)version success:(dispatch_block_t)success {
    self.metadata = version.mutableCopy;
    if (self.cached) { success(); return; }
    [self.fileList addObject:@"26.2.json"];
    dispatch_group_enter(self.installation);
    dispatch_async(dispatch_get_main_queue(), ^{
        self.verifiedFiles++;
        success();
        dispatch_group_leave(self.installation);
    });
}
- (void)downloadAssetMetadataWithSuccess:(dispatch_block_t)success {
    if (self.cached) { success(); return; }
    [self.fileList addObject:@"32.json"];
    dispatch_group_enter(self.installation);
    dispatch_async(dispatch_get_main_queue(), ^{
        self.verifiedFiles++;
        success();
        dispatch_group_leave(self.installation);
    });
}
- (NSArray *)downloadClientLibraries {
    if (!self.cached) {
        [self.fileList addObject:@"library.jar"];
        dispatch_group_enter(self.installation);
        dispatch_async(dispatch_get_main_queue(), ^{
            assert(self.launched == 0);
            self.verifiedFiles++;
            dispatch_group_leave(self.installation);
        });
    }
    return @[];
}
- (NSArray *)downloadClientAssets { return @[]; }
#include "download.inc"
@end

int main(void) {
    @autoreleasepool {
        NSDictionary *fabric = @{@"id": @"fabric-loader-0.19.3-26.2"};
        NSDictionary *olderFabric = @{@"id": @"fabric-loader-0.19.3-1.21.11"};
        NSString *mobile = @"libmobileglues.dylib";
        assert([rendererForLaunch(@"auto", olderFabric) isEqual:mobile]);
        assert([rendererForLaunch(@"auto", fabric) isEqual:mobile]);
        assert([rendererForLaunch(nil, @{@"id": @"26.2"}) isEqual:mobile]);
        assert([rendererForLaunch(@"auto", @{@"inheritsFrom": @"26.2"}) isEqual:mobile]);
        assert([rendererForLaunch(@"libtinygl4angle.dylib", fabric) isEqual:@"libtinygl4angle.dylib"]);
        assert([rendererForLaunch(@"auto", @{@"id": @"1.12.2"}) isEqual:@"auto"]);
        puts("PASS: early MobileGlues selection for 26.2, profile overrides and legacy auto");
        assert(isTransientDownloadError([NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorTimedOut userInfo:nil]));
        assert(isTransientDownloadError([NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorNetworkConnectionLost userInfo:nil]));
        assert(!isTransientDownloadError([NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil]));
        assert(!isTransientDownloadError([NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorBadServerResponse userInfo:nil]));
        assert(!isTransientDownloadError(nil));
        for (NSNumber *size in @[@(-1), @0, @2000]) {
            NSProgress *progress = [NSProgress progressWithTotalUnitCount:size.longLongValue];
            progress.completedUnitCount = 10;
            markVerifiedProgress(progress);
            assert(progress.finished);
        }
        MinecraftResourceDownloadTask *cached = [MinecraftResourceDownloadTask new];
        MinecraftResourceDownloadTask *fresh = [MinecraftResourceDownloadTask new];
        MinecraftResourceDownloadTask *cancelled = [MinecraftResourceDownloadTask new];
        MinecraftResourceDownloadTask *missing = [MinecraftResourceDownloadTask new];
        cached.cached = cancelled.cached = missing.cached = YES;
        for (MinecraftResourceDownloadTask *task in @[cached, fresh, cancelled, missing]) {
            [task downloadVersion:@{@"id": @"26.2"} completion:^(MinecraftResourceDownloadTask *ready) {
                assert(ready == task && !ready.progress.cancelled);
                assert(ready.verifiedFiles == (ready.cached ? 0 : 3));
                assert(!ready.progress.finished);
                ready.launched++;
            }];
        }
        [cancelled.progress cancel];
        [missing.fileList addObject:@"not-verified"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            assert(cached.launched == 1 && fresh.launched == 1);
            assert(cancelled.launched == 0 && missing.launched == 0 && missing.failed);
            puts("PASS: retry classification, unknown lengths, nested downloads, cached launch, cancellation, missing verification");
            exit(0);
        });
    }
    dispatch_main();
}
