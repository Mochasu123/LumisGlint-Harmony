cmake_minimum_required(VERSION 3.5.0)
project(glintshader)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(glintshader SHARED glintshader.cpp)

target_link_libraries(glintshader PUBLIC
    libace_napi.z.so
    libEGL.so
    libGLESv3.so
    libnative_window.so
    libhilog_ndk.z.so
)
