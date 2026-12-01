/* local measurement only: the float leaves replaced by traps (upper bound of a no-Float switch) */
#include <stddef.h>
#include <stdint.h>
#define TRAP __builtin_trap()
typedef double sp_float;
typedef int sp_bool;
const char *sp_float_to_s(sp_float f) { (void)f; TRAP; }
int sp_float_shortest(double f, char *d, int *n) { (void)f; (void)d; (void)n; TRAP; }
int sp_format_float(sp_float f, char *b, size_t s, char fm, int p, char sg) { (void)f; (void)b; (void)s; (void)fm; (void)p; (void)sg; TRAP; }
sp_bool sp_read_float(const char *s, char **e, double *fp) { (void)s; (void)e; (void)fp; TRAP; }
int sp_snprintf_ruby_float(char *b, size_t s, const char *f, double v) { (void)b; (void)s; (void)f; (void)v; TRAP; }
double sp_str_to_f_strict(const char *s) { (void)s; TRAP; }
double sp_str_to_f(const char *s) { (void)s; TRAP; }
double strtod(const char *s, char **e) { (void)s; (void)e; TRAP; }
