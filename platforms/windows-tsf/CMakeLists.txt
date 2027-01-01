cmake_minimum_required(VERSION 3.16)
project(ime_mbt_tsf LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(NOT WIN32)
  message(WARNING "platforms/windows-tsf targets Windows TSF (MSVC or clang-cl). Configure with -G \"Visual Studio 17 2022\" on Windows.")
endif()

get_filename_component(DEFAULT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
set(IME_MBT_ROOT "${DEFAULT_ROOT}" CACHE PATH "ime.mbt framework root")
set(IME_MBT_PROJECT "${IME_MBT_ROOT}" CACHE PATH "IME project root")
if(NOT DEFINED MOON_HOME)
  if(DEFINED ENV{MOON_HOME})
    set(MOON_HOME "$ENV{MOON_HOME}")
  elseif(DEFINED ENV{USERPROFILE})
    set(MOON_HOME "$ENV{USERPROFILE}/.moon")
  else()
    set(MOON_HOME "$ENV{HOME}/.moon")
  endif()
endif()

set(FFI_ARCHIVE "")
set(PROJECT_MODULE "")
if(EXISTS "${IME_MBT_PROJECT}/moon.mod")
  file(READ "${IME_MBT_PROJECT}/moon.mod" MOON_MOD_CONTENT)
  string(REGEX MATCH "name *= *\"([^\"]+)\"" _ "${MOON_MOD_CONTENT}")
  set(PROJECT_MODULE "${CMAKE_MATCH_1}")
endif()
foreach(candidate
  "${IME_MBT_PROJECT}/_build/native/release/build/${PROJECT_MODULE}/ffi/ffi.lib"
  "${IME_MBT_PROJECT}/_build/native/release/build/ffi/ffi.lib"
  "${IME_MBT_PROJECT}/_build/native/release/build/f4ah6o/ime/ffi/ffi.lib"
  "${IME_MBT_ROOT}/_build/native/release/build/ffi/ffi.lib"
  "${IME_MBT_PROJECT}/_build/native/release/build/${PROJECT_MODULE}/ffi/ffi.a"
  "${IME_MBT_PROJECT}/_build/native/release/build/ffi/ffi.a"
  "${IME_MBT_ROOT}/_build/native/release/build/ffi/ffi.a")
  if(EXISTS "${candidate}")
    set(FFI_ARCHIVE "${candidate}")
    break()
  endif()
endforeach()
if(NOT FFI_ARCHIVE)
  message(FATAL_ERROR "MoonBit ffi archive not found. Run `moon build --target native --release` first.")
endif()

# ffi.lib already bundles the MoonBit runtime objects.

add_library(ime_mbt_tsf SHARED
  src/tsf_dll.cpp
  src/tsf_edit_session.cpp
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_host.c"
  ime_mbt.def)

target_include_directories(ime_mbt_tsf PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}/src"
  "${IME_MBT_ROOT}/src/ffi/include"
  "${MOON_HOME}/include")
target_compile_definitions(ime_mbt_tsf PRIVATE UNICODE _UNICODE NOMINMAX)
target_link_libraries(ime_mbt_tsf PRIVATE
  "${FFI_ARCHIVE}"
  advapi32 ole32 oleaut32 user32 shell32 uuid ws2_32 bcrypt)
if(MSVC)
  target_compile_options(ime_mbt_tsf PRIVATE /utf-8 /EHsc)
endif()
set_target_properties(ime_mbt_tsf PROPERTIES PREFIX "" OUTPUT_NAME "ime_mbt_tsf")

configure_file(install.ps1.in "${CMAKE_CURRENT_BINARY_DIR}/install.ps1" @ONLY)
