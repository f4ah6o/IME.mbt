cmake_minimum_required(VERSION 3.16)
project(ime_mbt_fcitx5 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

get_filename_component(DEFAULT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
set(IME_MBT_ROOT "${DEFAULT_ROOT}" CACHE PATH "ime.mbt framework root")
set(IME_MBT_PROJECT "${IME_MBT_ROOT}" CACHE PATH "IME project root")
set(IME_MBT_ID "ime-mbt" CACHE STRING "Input method id used for the addon/libraries")
set(IME_MBT_FFI_LIB "" CACHE FILEPATH "Path to compiled MoonBit foreign_library static archive (.a)")
set(IME_MBT_FFI_C "" CACHE FILEPATH "Path to generated MoonBit foreign_library C source for -fPIC shared module builds")
set(IME_MBT_MOON_HOME "" CACHE PATH "Path to MoonBit installation root (~/.moon) containing include/ and lib/runtime")
if(NOT IME_MBT_MOON_HOME)
  if(DEFINED ENV{MOON_HOME})
    set(IME_MBT_MOON_HOME "$ENV{MOON_HOME}")
  else()
    set(IME_MBT_MOON_HOME "$ENV{HOME}/.moon")
  endif()
endif()
set(IME_MBT_RUNTIME_OBJ "" CACHE FILEPATH "Optional path to MoonBit runtime object/archive")

find_package(Fcitx5Core REQUIRED)

# Resolve the FFI archive if the caller did not pass one explicitly.
if(NOT IME_MBT_FFI_LIB)
  foreach(candidate
    "${IME_MBT_PROJECT}/_build/native/release/build/ffi/ffi.a"
    "${IME_MBT_PROJECT}/_build/native/release/build/f4ah6o/ime/ffi/ffi.a"
    "${IME_MBT_ROOT}/_build/native/release/build/ffi/ffi.a")
    if(EXISTS "${candidate}")
      set(IME_MBT_FFI_LIB "${candidate}")
      break()
    endif()
  endforeach()
endif()

string(REPLACE "-" "_" LIB_SUFFIX "${IME_MBT_ID}")
set(ADDON_LIBRARY "ime_mbt_${LIB_SUFFIX}")

add_library(${ADDON_LIBRARY} MODULE
  src/fcitx5_bridge.cpp
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_host.c"
)

target_include_directories(${ADDON_LIBRARY} PRIVATE
  "${IME_MBT_ROOT}/src/ffi/include"
  "${IME_MBT_MOON_HOME}/include"
)

target_link_libraries(${ADDON_LIBRARY} PRIVATE Fcitx5::Core)

if(IME_MBT_FFI_C AND IME_MBT_MOON_HOME)
  file(GLOB_RECURSE IME_MBT_RUNTIME_C "${IME_MBT_MOON_HOME}/lib/*runtime*.c")
  if(IME_MBT_RUNTIME_C)
    target_sources(${ADDON_LIBRARY} PRIVATE "${IME_MBT_FFI_C}" ${IME_MBT_RUNTIME_C})
    set_source_files_properties("${IME_MBT_FFI_C}" ${IME_MBT_RUNTIME_C}
      PROPERTIES COMPILE_OPTIONS "-fPIC;-Wno-unused-variable;-Wno-unused-parameter;-Wno-unused-function")
  elseif(IME_MBT_FFI_LIB)
    target_link_libraries(${ADDON_LIBRARY} PRIVATE "${IME_MBT_FFI_LIB}")
  endif()
elseif(IME_MBT_FFI_LIB)
  file(GLOB_RECURSE IME_MBT_RUNTIME_OBJS
    "${IME_MBT_PROJECT}/_build/native/release/build/runtime-*.o"
    "${IME_MBT_ROOT}/_build/native/release/build/runtime-*.o")
  list(REMOVE_DUPLICATES IME_MBT_RUNTIME_OBJS)
  target_link_libraries(${ADDON_LIBRARY} PRIVATE "${IME_MBT_FFI_LIB}" ${IME_MBT_RUNTIME_OBJS})
else()
  message(FATAL_ERROR "Pass -DIME_MBT_FFI_C=<ffi.c> with -DIME_MBT_MOON_HOME, or build ffi.a first (moon build --target native --release).")
endif()

if(IME_MBT_RUNTIME_OBJ)
  target_link_libraries(${ADDON_LIBRARY} PRIVATE "${IME_MBT_RUNTIME_OBJ}")
endif()

target_link_libraries(${ADDON_LIBRARY} PRIVATE m pthread dl)

set_target_properties(${ADDON_LIBRARY} PROPERTIES
  PREFIX "lib"
  OUTPUT_NAME "${ADDON_LIBRARY}"
)

configure_file(ime.conf.in "${CMAKE_CURRENT_BINARY_DIR}/ime.conf" @ONLY)
configure_file(addon.conf.in "${CMAKE_CURRENT_BINARY_DIR}/${IME_MBT_ID}.conf" @ONLY)
