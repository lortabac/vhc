/* Spike S11 (M4/S06.T01): the C helper. run.sh builds it into the
   scratch dir: cc -O2 -fPIC -shared -pthread. No GHC headers.

   A callback gets (x, frame). frame is the address of a local of the
   helper that calls it: the order check needs it (the current C sp is
   not restored across green switches, so a read from the body would
   give the wrong depth). */
#include <errno.h>
#include <pthread.h>
#include <stdint.h>

typedef int64_t (*cb2)(int64_t x, intptr_t frame);

/* f(x, frame) + 1. */
int64_t s11_call1(cb2 f, int64_t x)
{
    volatile char pad = 0;
    return f(x, (intptr_t)&pad) + 1 + pad;
}

/* The sum of f(i, frame) for i < n: the round-trip bench. */
int64_t s11_call_n(cb2 f, int64_t n)
{
    volatile char pad = 0;
    int64_t s = 0;
    for (int64_t i = 0; i < n; i++)
        s += f(i, (intptr_t)&pad);
    return s + pad;
}

/* The address of a local. */
uintptr_t s11_sp(void)
{
    volatile char pad = 0;
    return (uintptr_t)&pad;
}

/* errno as it was on entry. */
int s11_errno_at_entry(void)
{
    return errno;
}

/* Sets errno to e, returns e. */
int s11_set_errno(int e)
{
    errno = e;
    return e;
}

/* errno = e; f(0, frame); seen = errno; errno = after; gives seen. */
int s11_errno_around(cb2 f, int e, int after)
{
    volatile char pad = 0;
    errno = e;
    f(0, (intptr_t)&pad);
    int seen = errno;
    errno = after;
    return seen + pad;
}

struct s11_job {
    cb2 f;
    int64_t r;
};

static void *s11_run(void *p)
{
    struct s11_job *j = p;
    j->r = j->f(0, 0);
    return 0;
}

/* f(0, 0) on a new OS thread, joined. Gives f's result, or -1 if the
   thread could not start. */
int64_t s11_call_in_pthread(cb2 f)
{
    pthread_t t;
    struct s11_job j = { f, -1 };
    if (pthread_create(&t, 0, s11_run, &j) != 0)
        return -1;
    pthread_join(t, 0);
    return j.r;
}
