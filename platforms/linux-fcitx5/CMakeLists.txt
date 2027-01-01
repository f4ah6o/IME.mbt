cmake_minimum_required(VERSION 3.16)
project(ime_mbt_fcitx5 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

find_package(Fcitx5Core REQUIRED)

set(IME_MBT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." CACHE PATH "IME.mbt repository root")
set(IME_MBT_FFI_LIB "" CACHE FILEPATH "Path to compiled MoonBit foreign_library static archive (.a)")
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

if(IME_MBT_FFI_LIB)
  target_link_libraries(ime-mbt-fcitx5 PRIVATE "${IME_MBT_FFI_LIB}")
endif()

if(IME_MBT_RUNTIME_OBJ)
  target_link_libraries(ime-mbt-fcitx5 PRIVATE "${IME_MBT_RUNTIME_OBJ}")
endif()

target_link_libraries(ime-mbt-fcitx5 PRIVATE m)

set_target_properties(ime-mbt-fcitx5 PROPERTIES
  PREFIX ""
  OUTPUT_NAME "ime-mbt-fcitx5"
)

configure_file(ime-mbt-addon.conf.in "${CMAKE_CURRENT_BINARY_DIR}/ime-mbt-fcitx5.conf" @ONLY)
configure_file(ime-mbt.conf.in "${CMAKE_CURRENT_BINARY_DIR}/ime-mbt.conf" @ONLY)
