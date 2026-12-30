cmake_minimum_required(VERSION 3.25)
project(messenger_server LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

find_package(Boost REQUIRED CONFIG COMPONENTS json)
find_package(Threads REQUIRED)

add_executable(server
    src/main.cpp
    src/shared_state.cpp
    src/session.cpp
    src/listener.cpp
)

target_include_directories(server PRIVATE src)

target_link_libraries(server PRIVATE
    Boost::headers
    Boost::json
    Threads::Threads
)

target_compile_options(server PRIVATE
    -Wall -Wextra -Wpedantic
)
