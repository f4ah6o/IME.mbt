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
set(IME_MBT_WORKER_CMD "" CACHE STRING "Async worker command forwarded from ime.toml worker_cmd")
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
if(NOT DEFINED IME_MBT_ID OR IME_MBT_ID STREQUAL "")
  if(PROJECT_MODULE)
    string(REPLACE "/" "-" _ime_state_id "${PROJECT_MODULE}")
    set(IME_MBT_ID "${_ime_state_id}")
  else()
    set(IME_MBT_ID "ime-mbt")
  endif()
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

# ---- Project-specific TSF CLSID / profile GUID from ime.toml ----
set(IME_MBT_CLSID_GUID "7A5B1C2D-3E4F-4A5B-8C6D-7E8F90123456")
set(IME_MBT_PROFILE_GUID "8B6C2D3E-4F50-4B6C-9D7E-8F90A1234567")
if(EXISTS "${IME_MBT_PROJECT}/ime.toml")
  file(READ "${IME_MBT_PROJECT}/ime.toml" IME_MBT_TOML)
  string(REGEX MATCH "tsf_clsid *= *\"\\{?([0-9A-Fa-f-]+)\\}?\"" _match "${IME_MBT_TOML}")
  if(CMAKE_MATCH_1)
    set(IME_MBT_CLSID_GUID "${CMAKE_MATCH_1}")
  endif()
  string(REGEX MATCH "tsf_profile_guid *= *\"\\{?([0-9A-Fa-f-]+)\\}?\"" _match "${IME_MBT_TOML}")
  if(CMAKE_MATCH_1)
    set(IME_MBT_PROFILE_GUID "${CMAKE_MATCH_1}")
  endif()
endif()

function(ime_mbt_hex out value width)
  set(digits "0123456789ABCDEF")
  set(result "")
  math(EXPR v "${value}")
  math(EXPR last "${width} - 1")
  foreach(i RANGE 0 ${last})
    math(EXPR idx "${v} % 16")
    string(SUBSTRING "${digits}" ${idx} 1 digit)
    set(result "${digit}${result}")
    math(EXPR v "${v} / 16")
  endforeach()
  set(${out} "0x${result}" PARENT_SCOPE)
endfunction()

function(ime_mbt_hex_bytes out hexstr)
  string(LENGTH "${hexstr}" len)
  math(EXPR count "${len} / 2")
  math(EXPR last "${count} - 1")
  set(result "")
  foreach(i RANGE ${last})
    math(EXPR j "${i} * 2")
    string(SUBSTRING "${hexstr}" ${j} 2 pair)
    math(EXPR v "0x${pair}")
    ime_mbt_hex(formatted ${v} 2)
    list(APPEND result "${formatted}")
  endforeach()
  string(JOIN ", " joined ${result})
  set(${out} "${joined}" PARENT_SCOPE)
endfunction()

function(ime_mbt_guid_initializer out guid)
  string(REGEX REPLACE "[{}]" "" g "${guid}")
  string(REPLACE "-" ";" parts "${g}")
  list(LENGTH parts n)
  if(NOT n EQUAL 5)
    message(FATAL_ERROR "Invalid GUID '${guid}' in ime.toml")
  endif()
  list(GET parts 0 p0)
  list(GET parts 1 p1)
  list(GET parts 2 p2)
  list(GET parts 3 p3)
  list(GET parts 4 p4)
  string(LENGTH "${p0}" l0)
  string(LENGTH "${p1}" l1)
  string(LENGTH "${p2}" l2)
  string(LENGTH "${p3}" l3)
  string(LENGTH "${p4}" l4)
  if(NOT l0 EQUAL 8 OR NOT l1 EQUAL 4 OR NOT l2 EQUAL 4 OR NOT l3 EQUAL 4 OR NOT l4 EQUAL 12)
    message(FATAL_ERROR "Invalid GUID '${guid}' in ime.toml")
  endif()
  math(EXPR d1 "0x${p0}")
  math(EXPR d2 "0x${p1}")
  math(EXPR d3 "0x${p2}")
  ime_mbt_hex(s1 ${d1} 8)
  ime_mbt_hex(s2 ${d2} 4)
  ime_mbt_hex(s3 ${d3} 4)
  ime_mbt_hex_bytes(b1 "${p3}")
  ime_mbt_hex_bytes(b2 "${p4}")
  set(${out} "{${s1}, ${s2}, ${s3}, {${b1}, ${b2}}}" PARENT_SCOPE)
endfunction()

ime_mbt_guid_initializer(IME_MBT_CLSID_INIT_VALUE "${IME_MBT_CLSID_GUID}")
ime_mbt_guid_initializer(IME_MBT_PROFILE_GUID_INIT_VALUE "${IME_MBT_PROFILE_GUID}")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/ime_mbt_generated_ids.h"
  "/* Generated from ${IME_MBT_PROJECT}/ime.toml - do not edit. */\n"
  "#ifndef IME_MBT_GENERATED_IDS_H\n"
  "#define IME_MBT_GENERATED_IDS_H\n"
  "#define IME_MBT_CLSID_INIT ${IME_MBT_CLSID_INIT_VALUE}\n"
  "#define IME_MBT_PROFILE_GUID_INIT ${IME_MBT_PROFILE_GUID_INIT_VALUE}\n"
  "#endif\n")

add_library(ime_mbt_tsf SHARED
  src/tsf_dll.cpp
  src/tsf_edit_session.cpp
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_host.c"
  ime_mbt.def)

target_include_directories(ime_mbt_tsf PRIVATE
  "${CMAKE_CURRENT_BINARY_DIR}"
  "${CMAKE_CURRENT_SOURCE_DIR}/src"
  "${IME_MBT_ROOT}/src/ffi/include"
  "${MOON_HOME}/include")
target_compile_definitions(ime_mbt_tsf PRIVATE
  UNICODE _UNICODE NOMINMAX
  IME_MBT_STATE_ID="${IME_MBT_ID}")

# Embed worker_cmd through a generated header rather than a raw compile
# definition so backslashes, quotes and semicolons survive the C string literal.
set(IME_MBT_WORKER_CMD_C "${IME_MBT_WORKER_CMD}")
string(REPLACE "\\" "\\\\" IME_MBT_WORKER_CMD_C "${IME_MBT_WORKER_CMD_C}")
string(REPLACE "\"" "\\\"" IME_MBT_WORKER_CMD_C "${IME_MBT_WORKER_CMD_C}")
configure_file(
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_worker_cmd.h.in"
  "${CMAKE_CURRENT_BINARY_DIR}/ime_mbt_worker_cmd.h"
  @ONLY)
target_link_libraries(ime_mbt_tsf PRIVATE
  "${FFI_ARCHIVE}"
  advapi32 ole32 oleaut32 user32 shell32 uuid ws2_32 bcrypt)
if(MSVC)
  target_compile_options(ime_mbt_tsf PRIVATE /utf-8 /EHsc)
endif()
set_target_properties(ime_mbt_tsf PROPERTIES PREFIX "" OUTPUT_NAME "ime_mbt_tsf")

configure_file(install.ps1.in "${CMAKE_CURRENT_BINARY_DIR}/install.ps1" @ONLY)
