cmake_minimum_required(VERSION 3.16)
project(ime_mbt_tsf LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(IME_MBT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." CACHE PATH "IME.mbt repository root")
set(IME_MBT_FFI_LIB "" CACHE FILEPATH "Path to compiled MoonBit foreign_library static archive (.lib/.a)")
set(IME_MBT_FFI_C "" CACHE FILEPATH "Optional generated MoonBit FFI C source")
set(IME_MBT_MOON_HOME "" CACHE PATH "Optional MoonBit installation root (~/.moon)")

add_library(ime_mbt_tsf SHARED
  src/ime_mbt_tsf.cpp
  ime_mbt_tsf.def
  "${IME_MBT_ROOT}/platforms/common/ime_mbt_host.c"
)

target_include_directories(ime_mbt_tsf PRIVATE
  "${IME_MBT_ROOT}/include"
)

if(IME_MBT_FFI_LIB)
  target_link_libraries(ime_mbt_tsf PRIVATE "${IME_MBT_FFI_LIB}")
elseif(IME_MBT_FFI_C AND IME_MBT_MOON_HOME)
  file(GLOB_RECURSE IME_MBT_RUNTIME_C "${IME_MBT_MOON_HOME}/lib/runtime/runtime.c")
  target_sources(ime_mbt_tsf PRIVATE "${IME_MBT_FFI_C}" ${IME_MBT_RUNTIME_C})
  target_include_directories(ime_mbt_tsf PRIVATE "${IME_MBT_MOON_HOME}/include")
endif()

if(WIN32)
  target_compile_definitions(ime_mbt_tsf PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(ime_mbt_tsf PRIVATE ole32 oleaut32 uuid user32 advapi32)
endif()

set(IME_MBT_TSF_DLL_NAME "ime_mbt_tsf.dll")
configure_file(install.ps1.in "${CMAKE_CURRENT_BINARY_DIR}/install.ps1" @ONLY)
