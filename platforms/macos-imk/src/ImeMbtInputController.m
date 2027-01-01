#import "ImeMbtInputController.h"
#import "ime_mbt.h"

#include <stdint.h>

static int32_t ime_mbt_macos_mods(NSEventModifierFlags flags) {
  int32_t bits = 0;
  if (flags & NSEventModifierFlagShift) bits |= IME_MBT_MOD_SHIFT;
  if (flags & NSEventModifierFlagControl) bits |= IME_MBT_MOD_CTRL;
  if (flags & NSEventModifierFlagOption) bits |= IME_MBT_MOD_ALT;
  if (flags & NSEventModifierFlagCommand) bits |= IME_MBT_MOD_META;
  if (flags & NSEventModifierFlagCapsLock) bits |= IME_MBT_MOD_CAPS_LOCK;
  return bits;
}

static int32_t ime_mbt_first_scalar(NSString *text) {
  if (text == nil || text.length == 0) {
    return 0;
  }
  unichar first = [text characterAtIndex:0];
  if (first >= 0xD800 && first <= 0xDBFF && text.length >= 2) {
    unichar second = [text characterAtIndex:1];
    if (second >= 0xDC00 && second <= 0xDFFF) {
      return 0x10000 + (((int32_t)(first - 0xD800)) << 10) + (int32_t)(second - 0xDC00);
    }
  }
  return (int32_t)first;
}

@interface ImeMbtInputController ()
@property (nonatomic, assign) uint64_t sessionId;
@end

@implementation ImeMbtInputController

- (instancetype)initWithServer:(IMKServer *)server
                      delegate:(id)delegate
                        client:(id)inputClient {
  self = [super initWithServer:server delegate:delegate client:inputClient];
  if (self != nil) {
    ime_mbt_host_init();
    ime_mbt_select_engine(IME_MBT_ENGINE_ROMAJI_KANA);
    _sessionId = ime_mbt_create_session();
  }
  return self;
}

- (void)dealloc {
  if (_sessionId != 0) {
    ime_mbt_destroy_session(_sessionId);
    _sessionId = 0;
  }
}

- (void)activateServer:(id)sender {
  [super activateServer:sender];
  if (self.sessionId == 0) {
    self.sessionId = ime_mbt_create_session();
  }
  ime_mbt_focus_in(self.sessionId);
  char buf[4096];
  ime_mbt_take_patch_json(buf, sizeof(buf));
}

- (void)deactivateServer:(id)sender {
  if (self.sessionId != 0) {
    ime_mbt_focus_out(self.sessionId);
    char buf[4096];
    ime_mbt_take_patch_json(buf, sizeof(buf));
  }
  [super deactivateServer:sender];
}

- (void)commitComposition:(id)sender {
  if (self.sessionId != 0) {
    ime_mbt_reset(self.sessionId);
    char buf[4096];
    int32_t n = ime_mbt_take_patch_json(buf, sizeof(buf));
    if (n > 0 && [sender conformsToProtocol:@protocol(IMKTextInput)]) {
      NSString *json = [[NSString alloc] initWithBytes:buf
                                                length:(NSUInteger)n
                                              encoding:NSUTF8StringEncoding];
      if (json != nil) {
        [self applyPatchJson:json client:sender];
      }
    }
  }
}

- (BOOL)handleEvent:(NSEvent *)event client:(id)sender {
  if (event.type != NSEventTypeKeyDown) {
    return NO;
  }
  if (self.sessionId == 0) {
    self.sessionId = ime_mbt_create_session();
  }
  int32_t keycode = (int32_t)event.keyCode;
  int32_t mods = ime_mbt_macos_mods(event.modifierFlags);
  int32_t scalar = ime_mbt_first_scalar(event.characters);

  int32_t len = ime_mbt_on_key_macos(self.sessionId, keycode, mods, scalar);
  if (len <= 0) {
    return NO;
  }
  char buf[8192];
  int32_t n = ime_mbt_take_patch_json(buf, sizeof(buf));
  if (n <= 0) {
    return NO;
  }
  NSString *json = [[NSString alloc] initWithBytes:buf
                                            length:(NSUInteger)n
                                          encoding:NSUTF8StringEncoding];
  if (json == nil) {
    return NO;
  }

  NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
  NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  if (![dict isKindOfClass:[NSDictionary class]]) {
    return NO;
  }

  if ([sender conformsToProtocol:@protocol(IMKTextInput)]) {
    [self applyPatchDictionary:dict client:sender];
  }

  NSNumber *consumed = dict[@"consumed"];
  return [consumed isKindOfClass:[NSNumber class]] ? consumed.boolValue : NO;
}

- (void)applyPatchJson:(NSString *)jsonString client:(id<IMKTextInput>)client {
  NSData *data = [jsonString dataUsingEncoding:NSUTF8StringEncoding];
  if (data == nil) {
    return;
  }
  NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  if ([dict isKindOfClass:[NSDictionary class]]) {
    [self applyPatchDictionary:dict client:client];
  }
}

- (void)applyPatchDictionary:(NSDictionary *)dict client:(id<IMKTextInput>)client {
  id commitObj = dict[@"commit_text"];
  if ([commitObj isKindOfClass:[NSString class]] && ((NSString *)commitObj).length > 0) {
    [client insertText:(NSString *)commitObj
      replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
  }

  NSNumber *clearPreedit = dict[@"clear_preedit"];
  id preeditObj = dict[@"preedit"];
  if ([clearPreedit isKindOfClass:[NSNumber class]] && clearPreedit.boolValue &&
      ![preeditObj isKindOfClass:[NSDictionary class]]) {
    [client setMarkedText:@""
           selectionRange:NSMakeRange(0, 0)
         replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
  }

  if ([preeditObj isKindOfClass:[NSDictionary class]]) {
    NSDictionary *preedit = (NSDictionary *)preeditObj;
    id textObj = preedit[@"text"];
    if ([textObj isKindOfClass:[NSString class]]) {
      NSString *text = (NSString *)textObj;
      NSNumber *cursorObj = preedit[@"cursor_utf16"];
      NSUInteger cursor = [cursorObj isKindOfClass:[NSNumber class]]
                              ? MIN((NSUInteger)MAX(0, cursorObj.integerValue), text.length)
                              : text.length;
      [client setMarkedText:text
             selectionRange:NSMakeRange(cursor, 0)
           replacementRange:NSMakeRange(NSNotFound, NSNotFound)];
    }
  }

  id ticketObj = dict[@"pending_ticket"];
  if ([ticketObj isKindOfClass:[NSDictionary class]]) {
    NSDictionary *ticket = (NSDictionary *)ticketObj;
    NSNumber *tid = ticket[@"ticket_id"];
    NSNumber *gen = ticket[@"generation"];
    NSString *payload = [ticket[@"payload"] isKindOfClass:[NSString class]] ? ticket[@"payload"] : @"";
    if ([tid isKindOfClass:[NSNumber class]] && [gen isKindOfClass:[NSNumber class]]) {
      [self scheduleAsyncCandidateForTicket:tid.unsignedLongLongValue
                                 generation:gen.unsignedLongLongValue
                                    payload:payload
                                     client:client];
    }
  }
}

- (void)scheduleAsyncCandidateForTicket:(uint64_t)ticketId
                             generation:(uint64_t)generation
                                payload:(NSString *)payload
                                 client:(id<IMKTextInput>)client {
  uint64_t sid = self.sessionId;
  __weak typeof(self) weakSelf = self;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    NSString *candidate = payload.length > 0 ? payload : @"";
    const char *utf8 = candidate.UTF8String;
    /* Hop back onto the main UI queue (DispatchQueue.main.async equivalent) before touching IMKTextInput or MoonBit runtime. */
    dispatch_async(dispatch_get_main_queue(), ^{
      __strong typeof(weakSelf) strongSelf = weakSelf;
      if (strongSelf == nil || strongSelf.sessionId != sid) {
        return;
      }
      int32_t len = ime_mbt_host_dispatch_async(sid, ticketId, generation, utf8 != NULL ? utf8 : "");
      if (len <= 0) {
        return;
      }
      char buf[8192];
      int32_t n = ime_mbt_take_patch_json(buf, sizeof(buf));
      if (n <= 0) {
        return;
      }
      NSString *json = [[NSString alloc] initWithBytes:buf
                                                length:(NSUInteger)n
                                              encoding:NSUTF8StringEncoding];
      if (json != nil) {
        [strongSelf applyPatchJson:json client:client];
      }
    });
  });
}

@end
