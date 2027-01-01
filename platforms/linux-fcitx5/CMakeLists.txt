cmake_minimum_required(VERSION 3.16)
project(ime_mbt_fcitx5 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

find_package(Fcitx5Core REQUIRED)

set(IME_MBT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." CACHE PATH "IME.mbt repository root")
set(IME_MBT_FFI_LIB "" CACHE FILEPATH "Path to compiled MoonBit foreign_library static archive (.a)")
set(IME_MBT_FFI_C "" CACHE FILEPATH "Path to generated MoonBit foreign_library C source for -fPIC shared module builds")
set(IME_MBT_MOON_HOME "" CACHE PATH "Path to MoonBit installation root (~/.moon) containing include/ and lib/runtime.c")
set(IME_MBT_RUNTIME_OBJ "" CACHE FILEPATH "Optional path to MoonBit runtime object/archive")

add_library(ime-mbt-fcitx5 MODULE
  src/ime_mbt_fcitx5.cpp
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_host.c"
)

target_include_directories(ime-mbt-fcitx5 PRIVATE
  "${IME_MBT_ROOT}/include"
)

target_link_libraries(ime-mbt-fcitx5 PRIVATE
  Fcitx5::Core
)

if(IME_MBT_FFI_C AND IME_MBT_MOON_HOME)
  file(GLOB_RECURSE IME_MBT_RUNTIME_C "${IME_MBT_MOON_HOME}/lib/*runtime*.c")
  if(IME_MBT_RUNTIME_C)
    target_sources(ime-mbt-fcitx5 PRIVATE "${IME_MBT_FFI_C}" ${IME_MBT_RUNTIME_C})
    target_include_directories(ime-mbt-fcitx5 PRIVATE "${IME_MBT_MOON_HOME}/include")
    set_source_files_properties("${IME_MBT_FFI_C}" ${IME_MBT_RUNTIME_C}
      PROPERTIES COMPILE_OPTIONS "-fPIC;-Wno-unused-variable;-Wno-unused-parameter;-Wno-unused-function")
  elseif(IME_MBT_FFI_LIB)
    target_link_libraries(ime-mbt-fcitx5 PRIVATE "${IME_MBT_FFI_LIB}")
  endif()
elseif(IME_MBT_FFI_LIB)
  target_link_libraries(ime-mbt-fcitx5 PRIVATE "${IME_MBT_FFI_LIB}")
endif()

if(IME_MBT_RUNTIME_OBJ)
  target_link_libraries(ime-mbt-fcitx5 PRIVATE "${IME_MBT_RUNTIME_OBJ}")
endif()

target_link_libraries(ime-mbt-fcitx5 PRIVATE m pthread dl)

set_target_properties(ime-mbt-fcitx5 PROPERTIES
  PREFIX ""
  OUTPUT_NAME "ime-mbt-fcitx5"
)

configure_file(ime-mbt-addon.conf.in "${CMAKE_CURRENT_BINARY_DIR}/ime-mbt-fcitx5.conf" @ONLY)
configure_file(ime-mbt.conf.in "${CMAKE_CURRENT_BINARY_DIR}/ime-mbt.conf" @ONLY)
