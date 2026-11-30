# Raiz de jogo genérica para Android (scripts/port-android.sh): junta o C++ gerado
# por tools/cli.py com o runtime e vira libmain.so, que o SDLActivity carrega.
# A raiz nativa compartilhada (platform/android/cpp) chega aqui via GBA_GAME_ROOT.
cmake_minimum_required(VERSION 3.20)
project(GbarecompAndroidGame C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(NOT GBA_GAME_PROJECT OR NOT EXISTS "${GBA_GAME_PROJECT}/generated/dispatch_table.cpp")
    message(FATAL_ERROR "GBA_GAME_PROJECT deve apontar para a saída de tools/cli.py build")
endif()

add_subdirectory("${GBARECOMP_ROOT}" gbarecomp_build EXCLUDE_FROM_ALL)

file(GLOB GBA_SHARDS CONFIGURE_DEPENDS "${GBA_GAME_PROJECT}/generated/recompiled_*.cpp")
set(GBA_GENERATED ${GBA_SHARDS} "${GBA_GAME_PROJECT}/generated/dispatch_table.cpp")
if(EXISTS "${GBA_GAME_PROJECT}/generated/symbol_map.cpp")
    list(APPEND GBA_GENERATED "${GBA_GAME_PROJECT}/generated/symbol_map.cpp")
endif()
# shards gigantes: otimização limitada e sem debug info (mesmo critério dos ports do upstream)
set_source_files_properties(${GBA_SHARDS} PROPERTIES COMPILE_OPTIONS "-O2;-g0")

# fora do Android (scripts/port-linux.sh) o mesmo main.cpp vira executável nativo
if(ANDROID)
    add_library(main SHARED main.cpp ${GBA_GENERATED})
else()
    add_executable(main main.cpp ${GBA_GENERATED})
endif()
target_include_directories(main PRIVATE
    "${GBA_GAME_PROJECT}/framework/include"
    "${GBA_GAME_PROJECT}/generated"
    "${GBARECOMP_ROOT}/src/armv4t"
    "${GBARECOMP_ROOT}/src/gba"
    "${GBARECOMP_ROOT}/src/runtime"
    "${GBARECOMP_ROOT}/src/debug"
    "${GBARECOMP_ROOT}/external/arm-recomp-core/profiles/armv4t_gba")
target_link_gbarecomp_runtime_stack(main
    gbarecomp_recompile_core gbarecomp_heal_gate gbarecomp_rom_input)
