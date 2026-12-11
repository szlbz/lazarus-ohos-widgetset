cmake_minimum_required(VERSION 3.4.1)
project(lclbridge)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})
set(LCL_LIB_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/${OHOS_ARCH})

include_directories(
  ${NATIVERENDER_ROOT_PATH}
  ${NATIVERENDER_ROOT_PATH}/include
  ${LCL_LIB_DIR}
)

add_library(lclbridge SHARED napi_init.cpp)

# The Pascal library is shipped in entry/libs/<arch>/liblclapp.so.
add_library(lclapp SHARED IMPORTED)
set_target_properties(lclapp PROPERTIES
  IMPORTED_LOCATION ${LCL_LIB_DIR}/liblclapp.so)

find_library(ACE_NAPI_LIB ace_napi.z)
find_library(HILOG_LIB hilog_ndk.z)
find_library(ACE_NDK_LIB ace_ndk.z)
find_library(OHINPUTMETHOD_LIB ohinputmethod)

target_link_libraries(lclbridge PUBLIC
  lclapp
  ${ACE_NAPI_LIB}
  ${ACE_NDK_LIB}
  ${HILOG_LIB}
  ${OHINPUTMETHOD_LIB}
  libnative_window.so
)
