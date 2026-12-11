/* newlib declares only __getdelim / __getline; spinel's runtime headers call
   getdelim and getline (sp_io.h). baremetal/tinystdio.c defines both. */
#pragma once
#include_next <stdio.h>
#include <sys/types.h>
ssize_t getdelim(char **, size_t *, int, FILE *);
ssize_t getline(char **, size_t *, FILE *);
