#import <Cocoa/Cocoa.h>
#import <InputMethodKit/InputMethodKit.h>

#import "ImeMbtInputController.h"
#import "ime_mbt.h"

int main(int argc, const char *argv[]) {
  (void)argc;
  (void)argv;
  @autoreleasepool {
    ime_mbt_host_init();
    NSString *bundleId = [[NSBundle mainBundle] bundleIdentifier];
    if (bundleId == nil) {
      bundleId = @"io.github.f4ah6o.inputmethod.ime-mbt";
    }
    IMKServer *server = [[IMKServer alloc] initWithName:@"ImeMbt_1_Connection"
                                       bundleIdentifier:bundleId];
    if (server == nil) {
      return 1;
    }
    [NSApplication sharedApplication];
    [NSApp run];
    (void)server;
  }
  return 0;
}
