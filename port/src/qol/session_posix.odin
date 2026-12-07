#+build darwin, linux, freebsd, netbsd, openbsd
package qol

import "core:fmt"
import "core:os"
import "core:strings"
import "core:sys/posix"

// Replace the program with a new run of itself, the same arguments and
// environment, in the same folder. Only returns when that fails, and the host
// then exits as it would have.
@(private)
restart_process :: proc() {
	path, err := os.get_executable_path(context.allocator)
	if err != nil {
		// As the shell started it.
		path = os.args[0]
	}
	argv := make([]cstring, len(os.args) + 1)
	argv[0] = strings.clone_to_cstring(path)
	for arg, i in os.args[1:] {
		argv[i + 1] = strings.clone_to_cstring(arg)
	}
	fmt.eprintln("session: starting over")
	posix.execv(argv[0], raw_data(argv))
	fmt.eprintln("session: cannot start", path, posix.strerror(posix.errno()))
}
