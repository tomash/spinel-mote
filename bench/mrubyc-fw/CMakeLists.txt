# bench/mrubyc-fw -- ESP-IDF v5.5 host for the mruby/c side of the benchmark.
# main/app_mrb.c holds the bytecode (written by bench/run.sh from mrbc -B).
cmake_minimum_required(VERSION 3.16)
include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(mrubyc_bench C)
