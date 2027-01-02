cmake_minimum_required(VERSION 3.16)
project(ime_mbt_fcitx5 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

get_filename_component(DEFAULT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
set(IME_MBT_ROOT "${DEFAULT_ROOT}" CACHE PATH "ime.mbt framework root")
set(IME_MBT_PROJECT "${IME_MBT_ROOT}" CACHE PATH "IME project root")
set(IME_MBT_ID "ime-mbt" CACHE STRING "Input method id used for the addon/libraries")
set(IME_MBT_WORKER_CMD "" CACHE STRING "Async worker command forwarded from ime.toml worker_cmd")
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
  set(PROJECT_MODULE "")
  if(EXISTS "${IME_MBT_PROJECT}/moon.mod")
    file(READ "${IME_MBT_PROJECT}/moon.mod" MOON_MOD_CONTENT)
    string(REGEX MATCH "name *= *\"([^\"]+)\"" _ "${MOON_MOD_CONTENT}")
    set(PROJECT_MODULE "${CMAKE_MATCH_1}")
  endif()
  foreach(candidate
    "${IME_MBT_PROJECT}/_build/native/release/build/${PROJECT_MODULE}/ffi/ffi.a"
    "${IME_MBT_PROJECT}/_build/native/release/build/ffi/ffi.a"
    "${IME_MBT_PROJECT}/_build/native/release/build/f4ah6o/ime/ffi/ffi.a"
    "${IME_MBT_ROOT}/_build/native/release/build/ffi/ffi.a")
    if(EXISTS "${candidate}")
      set(IME_MBT_FFI_LIB "${candidate}")
      break()
    endif()
  endforeach()
endif()
# Prefer compiling the generated ffi.c together with the MoonBit runtime C
# sources for a position-independent shared module when available.
if(IME_MBT_FFI_LIB AND NOT IME_MBT_FFI_C)
  get_filename_component(FFI_DIR "${IME_MBT_FFI_LIB}" DIRECTORY)
  if(EXISTS "${FFI_DIR}/ffi.c")
    set(IME_MBT_FFI_C "${FFI_DIR}/ffi.c")
  endif()
endif()

string(REPLACE "-" "_" LIB_SUFFIX "${IME_MBT_ID}")
set(ADDON_LIBRARY "ime_mbt_${LIB_SUFFIX}")

add_library(${ADDON_LIBRARY} MODULE
  src/fcitx5_bridge.cpp
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_host.c"
)

target_include_directories(${ADDON_LIBRARY} PRIVATE
  "${CMAKE_CURRENT_BINARY_DIR}"
  "${IME_MBT_ROOT}/src/ffi/include"
  "${IME_MBT_MOON_HOME}/include"
)

target_link_libraries(${ADDON_LIBRARY} PRIVATE Fcitx5::Core)
# Addon id used for the per-user state directory (history persistence).
target_compile_definitions(${ADDON_LIBRARY} PRIVATE IME_MBT_ADDON_ID="${IME_MBT_ID}")

# Embed worker_cmd through a generated header rather than a raw compile
# definition so backslashes, quotes and semicolons survive the C string literal.
set(IME_MBT_WORKER_CMD_C "${IME_MBT_WORKER_CMD}")
string(REPLACE "\\" "\\\\" IME_MBT_WORKER_CMD_C "${IME_MBT_WORKER_CMD_C}")
string(REPLACE "\"" "\\\"" IME_MBT_WORKER_CMD_C "${IME_MBT_WORKER_CMD_C}")
configure_file(
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_worker_cmd.h.in"
  "${CMAKE_CURRENT_BINARY_DIR}/ime_mbt_worker_cmd.h"
  @ONLY)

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
  # ffi.a already bundles the MoonBit runtime objects.
  target_link_libraries(${ADDON_LIBRARY} PRIVATE "${IME_MBT_FFI_LIB}")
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

file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/addon" "${CMAKE_CURRENT_BINARY_DIR}/inputmethod")
configure_file(ime.conf.in "${CMAKE_CURRENT_BINARY_DIR}/inputmethod/${IME_MBT_ID}.conf" @ONLY)
configure_file(addon.conf.in "${CMAKE_CURRENT_BINARY_DIR}/addon/${IME_MBT_ID}.conf" @ONLY)
