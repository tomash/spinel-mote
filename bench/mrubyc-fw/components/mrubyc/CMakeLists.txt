# mruby/c VM from the pinned submodule bench/vendor/mrubyc. The ESP32 HAL is
# a local copy (hal/) whose write goes through stdout, see hal/hal.h.
set(M ${CMAKE_CURRENT_LIST_DIR}/../../../vendor/mrubyc)
set(srcs alloc.c c_array.c c_hash.c c_math.c c_numeric.c c_object.c c_proc.c
         c_range.c c_string.c class.c console.c error.c global.c keyvalue.c
         load.c symbol.c value.c vm.c mrblib.c rrt0.c c_task_queue.c)
list(TRANSFORM srcs PREPEND ${M}/src/)
idf_component_register(SRCS ${srcs} ${CMAKE_CURRENT_LIST_DIR}/hal/hal.c
                       INCLUDE_DIRS hal ${M}/src
                       REQUIRES driver esp_driver_gptimer)
# Defaults are 255 symbols and no extended operands; the size sweep's
# 400-method programs need both.
target_compile_definitions(${COMPONENT_LIB} PUBLIC MAX_SYMBOLS_COUNT=1024 MRBC_SUPPORT_OP_EXT)
if(DEFINED ENV{MEMPROF})
  target_compile_definitions(${COMPONENT_LIB} PUBLIC MRBC_USE_ALLOC_PROF)
endif()
target_compile_options(${COMPONENT_LIB} PRIVATE -Wno-error -w)
