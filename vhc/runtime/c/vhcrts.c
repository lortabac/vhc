/* libvhcrts: the C seed of the VHC runtime (spec §5.5, D246).
 *
 * The few RTS functions that package C code (cbits, capi stubs) calls
 * from C. A ccall from Haskell never comes here: it goes to the rts:
 * entries in Scheme (D240). The names here and the rts: names are
 * disjoint; tests/unit/native-lib.ss checks it.
 *
 * In M3 the list is what ghc-internal's cbits need, plus GHC's
 * hs_init/hs_exit, the v-forms of the two message functions and
 * prog_name.
 *
 * Built by tools/native-lib.sh to <out>/libvhcrts.so. Not built by
 * `make build`. No GHC headers: M8 ships this file without them. The
 * prototypes below match GHC 9.14.1's (the unit test compiles this
 * file with -include Rts.h to check).
 *
 * Linux only in M3. One OS thread in M3: vhc_rts_set_prog_name frees
 * the old name with no lock, so M12 needs a lock (or never frees).
 */
#define _POSIX_C_SOURCE 200809L

#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

/* GHC's names (Rts.h, rts/Messages.h, rts/Time.h, HsFFI.h). */
extern char *prog_name;
void errorBelch(const char *s, ...) __attribute__((format(printf, 1, 2)));
void verrorBelch(const char *s, va_list ap);
void debugBelch(const char *s, ...) __attribute__((format(printf, 1, 2)));
int vdebugBelch(const char *s, va_list ap);
void _assertFail(const char *filename, unsigned int linenum)
  __attribute__((noreturn));
int64_t getProcessElapsedTime(void);
void hs_init(int *argc, char **argv[]);
void hs_exit(void);

/* VHC's own. The vhc_rts_ prefix is reserved (D246). */
void vhc_rts_set_prog_name(const char *name);

/* The program name for message prefixes, as GHC's. NULL: no prefix.
 * Scheme pushes it with vhc_rts_set_prog_name (sync-prog-name-to-c! in
 * (vhc runtime rts)). */
char *prog_name = NULL;

/* The copy vhc_rts_set_prog_name made. Only this one is freed: C code
 * may set prog_name itself, to memory it owns. */
static char *owned_prog_name = NULL;

/* Copies name, since Scheme may free its argv image later. NULL
 * clears. If strdup fails, the old name stays. */
void vhc_rts_set_prog_name(const char *name)
{
  char *copy = NULL;
  if (name != NULL) {
    copy = strdup(name);
    if (copy == NULL) return;
  }
  prog_name = copy;
  free(owned_prog_name);
  owned_prog_name = copy;
}

/* GHC's rtsErrorMsgFn: "prog: " + message + "\n". */
void verrorBelch(const char *s, va_list ap)
{
  if (prog_name != NULL) fprintf(stderr, "%s: ", prog_name);
  vfprintf(stderr, s, ap);
  fprintf(stderr, "\n");
}

void errorBelch(const char *s, ...)
{
  va_list ap;
  va_start(ap, s);
  verrorBelch(s, ap);
  va_end(ap);
}

/* GHC's rtsDebugMsgFn: no prefix, no newline. */
int vdebugBelch(const char *s, va_list ap)
{
  int r = vfprintf(stderr, s, ap);
  fflush(stderr);
  return r;
}

void debugBelch(const char *s, ...)
{
  va_list ap;
  va_start(ap, s);
  vdebugBelch(s, ap);
  va_end(ap);
}

/* GHC's barf text, without its two "GHC version / report a bug"
 * lines. Only reached on an internal error. */
void _assertFail(const char *filename, unsigned int linenum)
{
  if (prog_name != NULL) fprintf(stderr, "%s: ", prog_name);
  fprintf(stderr, "internal error: ASSERTION FAILED: file %s, line %u\n",
          filename, linenum);
  fprintf(stderr, "\n");
  fflush(stderr);
  abort();
}

/* GHC's Time: monotonic nanoseconds. */
int64_t getProcessElapsedTime(void)
{
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return 0;
  return (int64_t)ts.tv_sec * 1000000000 + (int64_t)ts.tv_nsec;
}

/* The runtime is always running (§5.5), so these only count, as GHC's
 * hs_init_ghc/hs_exit_. Arguments are ignored: no +RTS in M3. */
static long hs_init_count = 0;

void hs_init(int *argc, char **argv[])
{
  (void)argc;
  (void)argv;
  __atomic_add_fetch(&hs_init_count, 1, __ATOMIC_SEQ_CST);
}

void hs_exit(void)
{
  if (__atomic_sub_fetch(&hs_init_count, 1, __ATOMIC_SEQ_CST) < 0)
    errorBelch("warning: too many hs_exit()s");
}
