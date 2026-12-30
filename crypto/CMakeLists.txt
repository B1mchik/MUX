cmake_minimum_required(VERSION 3.25)
project(mux_crypto LANGUAGES C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

find_package(OpenSSL REQUIRED)

add_library(mux_crypto SHARED
    mux_crypto.c
)

target_include_directories(mux_crypto PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(mux_crypto PRIVATE OpenSSL::Crypto)
if(MSVC)
    target_compile_options(mux_crypto PRIVATE /W4)
else()
    target_compile_options(mux_crypto PRIVATE
        -Wall -Wextra -Wpedantic -Wconversion -Wshadow -Wstrict-prototypes
    )
endif()

option(MUX_ENABLE_TESTS "Build crypto unit tests with ASan/UBSan" ON)
if(MUX_ENABLE_TESTS)
    enable_testing()
    add_executable(crypto_test
        tests/crypto_test.c
        mux_crypto.c
    )
    target_include_directories(crypto_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
    target_link_libraries(crypto_test PRIVATE OpenSSL::Crypto)
    target_compile_options(crypto_test PRIVATE
        -Wall -Wextra -Wpedantic -Wconversion -Wshadow -Wstrict-prototypes
        -fsanitize=address,undefined -fno-omit-frame-pointer -g
    )
    target_link_options(crypto_test PRIVATE
        -fsanitize=address,undefined
    )
    add_test(NAME crypto_test COMMAND crypto_test)
endif()
