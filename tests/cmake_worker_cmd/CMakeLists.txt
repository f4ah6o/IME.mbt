cmake_minimum_required(VERSION 3.16)
project(ime_mbt_worker_cmd_test CXX)

set(IME_MBT_WORKER_CMD "" CACHE STRING "Worker command to embed and round-trip")
set(IME_MBT_WORKER_CMD_C "${IME_MBT_WORKER_CMD}")
string(REPLACE "\\" "\\\\" IME_MBT_WORKER_CMD_C "${IME_MBT_WORKER_CMD_C}")
string(REPLACE "\"" "\\\"" IME_MBT_WORKER_CMD_C "${IME_MBT_WORKER_CMD_C}")
configure_file(
  "${CMAKE_CURRENT_SOURCE_DIR}/../../platforms/common/ime_mbt_worker_cmd.h.in"
  "${CMAKE_CURRENT_BINARY_DIR}/ime_mbt_worker_cmd.h"
  @ONLY)

add_executable(worker_cmd_escape_test main.cpp)
target_include_directories(worker_cmd_escape_test PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
