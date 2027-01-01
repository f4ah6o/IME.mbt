#import <Cocoa/Cocoa.h>
#import <InputMethodKit/InputMethodKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface ImeMbtInputController : IMKInputController

- (void)applyPatchJson:(NSString *)jsonString client:(id<IMKTextInput>)client;
- (void)scheduleAsyncCandidateForTicket:(uint64_t)ticketId
                             generation:(uint64_t)generation
                                payload:(NSString *)payload
                                 client:(id<IMKTextInput>)client;

@end

NS_ASSUME_NONNULL_END
