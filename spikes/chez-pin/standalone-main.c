/* The small C main of the standalone packaging (P/S07.T02, spec §9.1).
   package.sh embeds petite.boot and prog.boot with
   `ld -r -b binary petite.boot prog.boot` (run in their directory),
   which defines the _binary_* symbols below, and links this with
   libkernel.a. */
#include <stdio.h>
#include <string.h>
#include "scheme.h"

extern char _binary_petite_boot_start[], _binary_petite_boot_end[];
extern char _binary_prog_boot_start[], _binary_prog_boot_end[];

int main(int argc, char *argv[]) {
  int rc;

  /* scheme.h must come from the kernel we link with. */
  if (strcmp(Skernel_version(), VERSION) != 0) {
    fprintf(stderr, "standalone: kernel %s, scheme.h %s\n",
            Skernel_version(), VERSION);
    return 1;
  }
  Sscheme_init(NULL);
  /* petite first: prog.boot is built on it. */
  Sregister_boot_file_bytes("petite", _binary_petite_boot_start,
                            _binary_petite_boot_end - _binary_petite_boot_start);
  Sregister_boot_file_bytes("prog", _binary_prog_boot_start,
                            _binary_prog_boot_end - _binary_prog_boot_start);
  Sbuild_heap(argv[0], NULL);
  /* Calls the program's scheme-start with argv[1..]. */
  rc = Sscheme_start(argc, (const char **)argv);
  Sscheme_deinit();
  return rc;
}
