IME_MBT_ROOT ?= ../..
IME_MBT_FFI_LIB ?= $(IME_MBT_ROOT)/_build/native/release/build/ffi/ffi.a
OUT_DIR ?= $(IME_MBT_ROOT)/_build/macos-imk
APP_DIR := $(OUT_DIR)/ImeMbt.app
BIN_PATH := $(APP_DIR)/Contents/MacOS/ImeMbt

CC ?= clang
OBJCFLAGS := -fobjc-arc -O2 -Wall -Wextra -Werror -I$(IME_MBT_ROOT)/include
CFLAGS := -std=c11 -O2 -Wall -Wextra -Werror -I$(IME_MBT_ROOT)/include
LDFLAGS := -framework Cocoa -framework InputMethodKit -lm

.PHONY: all clean

all: $(BIN_PATH) $(APP_DIR)/Contents/Info.plist

$(OUT_DIR)/ime_mbt_host.o: $(IME_MBT_ROOT)/platforms/common/ime_mbt_host.c
	@mkdir -p $(OUT_DIR)
	$(CC) $(CFLAGS) -c $< -o $@

$(OUT_DIR)/ImeMbtInputController.o: src/ImeMbtInputController.m src/ImeMbtInputController.h
	@mkdir -p $(OUT_DIR)
	$(CC) $(OBJCFLAGS) -c src/ImeMbtInputController.m -o $@

$(OUT_DIR)/main.o: src/main.m src/ImeMbtInputController.h
	@mkdir -p $(OUT_DIR)
	$(CC) $(OBJCFLAGS) -c src/main.m -o $@

$(BIN_PATH): $(OUT_DIR)/main.o $(OUT_DIR)/ImeMbtInputController.o $(OUT_DIR)/ime_mbt_host.o $(IME_MBT_FFI_LIB)
	@mkdir -p $(APP_DIR)/Contents/MacOS
	$(CC) $(OUT_DIR)/main.o $(OUT_DIR)/ImeMbtInputController.o $(OUT_DIR)/ime_mbt_host.o $(IME_MBT_FFI_LIB) $(LDFLAGS) -o $@

$(APP_DIR)/Contents/Info.plist: Info.plist
	@mkdir -p $(APP_DIR)/Contents
	cp Info.plist $@

clean:
	rm -rf $(OUT_DIR)
