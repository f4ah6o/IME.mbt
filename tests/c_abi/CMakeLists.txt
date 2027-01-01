cmake_minimum_required(VERSION 3.16)
project(ime_mbt_c_abi C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

get_filename_component(IME_MBT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
if(NOT DEFINED MOON_HOME)
  if(DEFINED ENV{MOON_HOME})
    set(MOON_HOME "$ENV{MOON_HOME}")
  else()
    set(MOON_HOME "$ENV{HOME}/.moon")
  endif()
endif()

set(IME_MBT_BUILD_DIR "${IME_MBT_ROOT}/_build/native/release/build" CACHE PATH "MoonBit release build directory")
if(NOT EXISTS "${IME_MBT_BUILD_DIR}/ffi/ffi.a")
  message(FATAL_ERROR "MoonBit ffi.a not found in ${IME_MBT_BUILD_DIR}/ffi. Run `moon build --target native --release` first.")
endif()

add_executable(test_c_abi
  test_c_abi.c
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_host.c")
target_include_directories(test_c_abi PRIVATE
  "${IME_MBT_ROOT}/src/ffi/include"
  "${MOON_HOME}/include")
target_link_libraries(test_c_abi PRIVATE
  "${IME_MBT_BUILD_DIR}/ffi/ffi.a"
  m
  pthread)

if(APPLE)
  target_link_libraries(test_c_abi PRIVATE c)
elseif(UNIX)
  target_link_libraries(test_c_abi PRIVATE dl)
endif()

enable_testing()
add_test(NAME c_abi COMMAND test_c_abi)
