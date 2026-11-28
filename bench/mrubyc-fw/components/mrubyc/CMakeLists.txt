# mruby/c VM from the pinned submodule bench/vendor/mrubyc, ESP32 HAL.
set(M ${CMAKE_CURRENT_LIST_DIR}/../../../vendor/mrubyc)
set(srcs alloc.c c_array.c c_hash.c c_math.c c_numeric.c c_object.c c_proc.c
         c_range.c c_string.c class.c console.c error.c global.c keyvalue.c
         load.c symbol.c value.c vm.c mrblib.c rrt0.c c_task_queue.c)
list(TRANSFORM srcs PREPEND ${M}/src/)
idf_component_register(SRCS ${srcs} ${M}/hal/esp32/hal.c
                       INCLUDE_DIRS ${M}/src ${M}/hal/esp32
                       REQUIRES driver esp_driver_gptimer)
if(DEFINED ENV{MEMPROF})
  target_compile_definitions(${COMPONENT_LIB} PUBLIC MRBC_USE_ALLOC_PROF)
endif()
target_compile_options(${COMPONENT_LIB} PRIVATE -Wno-error -w)
