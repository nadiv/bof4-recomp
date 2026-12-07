#+build windows
package qol

import "core:fmt"
import "core:os"

// Start a new run of the program with the same arguments and environment,
// in the same folder; the host exits once this returns. A process cannot
// replace itself here.
@(private)
restart_process :: proc() {
	path, err := os.get_executable_path(context.allocator)
	if err != nil {
		path = os.args[0]
	}
	command := make([]string, len(os.args))
	command[0] = path
	copy(command[1:], os.args[1:])
	fmt.eprintln("session: starting over")
	if _, err := os.process_start({command = command, stdin = os.stdin, stdout = os.stdout, stderr = os.stderr}); err != nil {
		fmt.eprintln("session: cannot start", path, err)
	}
}
