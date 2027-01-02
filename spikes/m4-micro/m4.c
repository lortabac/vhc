/* Spike m4-micro (M4/S07.T03a): the C helper. run.sh builds it into
   R/c: cc -O2 -fPIC -shared -pthread. From spikes/s11-callbacks/s11.c
   (s11_call1), with one arg less. No GHC headers. */
#include <stdint.h>

typedef int64_t (*cb1)(int64_t x);

/* f(x) + 1: one callback round trip. */
int64_t m4_call1(cb1 f, int64_t x)
{
    return f(x) + 1;
}

/* An export slot, as a .capi.c has one: the export part fills it. */
void (*m4_slot)(void *) = 0;
