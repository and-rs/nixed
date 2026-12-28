cmake_minimum_required(VERSION 3.21)
project(RofiDesktop LANGUAGES CXX)

add_link_options("LINKER:--as-needed")

set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

find_package(PkgConfig REQUIRED)
find_package(nlohmann_json 3.11 REQUIRED)
pkg_check_modules(ROFI REQUIRED IMPORTED_TARGET rofi>=2.0 glib-2.0 cairo)

add_executable(rofi_menu
  src/main.cpp src/menu.cpp src/desktop.cpp src/niri.cpp src/power.cpp
  src/process.cpp src/capture.cpp src/screenshot.cpp src/recording.cpp
)
target_compile_features(rofi_menu PRIVATE cxx_std_20)
target_link_libraries(rofi_menu PRIVATE nlohmann_json::nlohmann_json)

add_library(tabmemory MODULE src/tabmemory.cpp)
target_compile_features(tabmemory PRIVATE cxx_std_20)
target_link_libraries(tabmemory PRIVATE PkgConfig::ROFI)

install(TARGETS rofi_menu RUNTIME DESTINATION .)
install(TARGETS tabmemory LIBRARY DESTINATION plugins)
