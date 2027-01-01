cmake_minimum_required(VERSION 3.16)
project(ime_mbt_fcitx5 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

get_filename_component(DEFAULT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
set(IME_MBT_ROOT "${DEFAULT_ROOT}" CACHE PATH "ime.mbt framework root")
set(IME_MBT_PROJECT "${IME_MBT_ROOT}" CACHE PATH "IME project root")
set(IME_MBT_ID "ime_mbt" CACHE STRING "Input method id used for the addon/libraries")
if(NOT DEFINED MOON_HOME)
  if(DEFINED ENV{MOON_HOME})
    set(MOON_HOME "$ENV{MOON_HOME}")
  else()
    set(MOON_HOME "$ENV{HOME}/.moon")
  endif()
endif()

find_package(PkgConfig REQUIRED)
pkg_check_modules(FCITX5 REQUIRED fcitx5-core)

# The MoonBit foreign library archive can live either in a standalone framework
# build or under the workspace member directory of a generated project.
set(FFI_ARCHIVE "")
foreach(candidate
  "${IME_MBT_PROJECT}/_build/native/release/build/ffi/ffi.a"
  "${IME_MBT_PROJECT}/_build/native/release/build/f4ah6o/ime/ffi/ffi.a"
  "${IME_MBT_ROOT}/_build/native/release/build/ffi/ffi.a")
  if(EXISTS "${candidate}")
    set(FFI_ARCHIVE "${candidate}")
    break()
  endif()
endforeach()
if(NOT FFI_ARCHIVE)
  message(FATAL_ERROR "ffi.a not found. Run `moon build --target native --release` first.")
endif()

file(GLOB RUNTIME_OBJECTS
  "${IME_MBT_PROJECT}/_build/native/release/build/runtime-*.o"
  "${IME_MBT_ROOT}/_build/native/release/build/runtime-*.o")
list(REMOVE_DUPLICATES RUNTIME_OBJECTS)
if(NOT RUNTIME_OBJECTS)
  message(FATAL_ERROR "MoonBit runtime objects (runtime-*.o) not found under _build/native/release/build")
endif()

string(REPLACE "-" "_" LIB_SUFFIX "${IME_MBT_ID}")
set(ADDON_LIBRARY "ime_mbt_${LIB_SUFFIX}")

add_library(${ADDON_LIBRARY} MODULE
  src/fcitx5_bridge.cpp
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_host.c")

target_include_directories(${ADDON_LIBRARY} PRIVATE
  "${IME_MBT_ROOT}/src/ffi/include"
  "${MOON_HOME}/include"
  ${FCITX5_INCLUDE_DIRS})
target_compile_options(${ADDON_LIBRARY} PRIVATE ${FCITX5_CFLAGS})
target_link_directories(${ADDON_LIBRARY} PRIVATE ${FCITX5_LIBRARY_DIRS})
target_link_libraries(${ADDON_LIBRARY} PRIVATE
  ${FCITX5_LIBRARIES}
  "${FFI_ARCHIVE}"
  ${RUNTIME_OBJECTS}
  m
  pthread
  dl)
set_target_properties(${ADDON_LIBRARY} PROPERTIES PREFIX "lib")

configure_file(ime.conf.in "${CMAKE_CURRENT_BINARY_DIR}/ime.conf" @ONLY)
configure_file(addon.conf.in "${CMAKE_CURRENT_BINARY_DIR}/${IME_MBT_ID}.conf" @ONLY)
