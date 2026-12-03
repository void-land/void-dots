# Print an optspec for argparse to handle cmd's options that are independent of any subcommand.
function __fish_uad_global_optspecs
	string join \n h/help V/version
end

function __fish_uad_needs_command
	# Figure out if the current invocation already has a command.
	set -l cmd (commandline -opc)
	set -e cmd[1]
	argparse -s (__fish_uad_global_optspecs) -- $cmd 2>/dev/null
	or return
	if set -q argv[1]
		# Also print the command, so this can be used to figure out what it is.
		echo $argv[1]
		return 1
	end
	return 0
end

function __fish_uad_using_subcommand
	set -l cmd (__fish_uad_needs_command)
	test -z "$cmd"
	and return 1
	contains -- $cmd[1] $argv
end

complete -c uad -n "__fish_uad_needs_command" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_needs_command" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_needs_command" -f -a "devices" -d 'List connected Android devices'
complete -c uad -n "__fish_uad_needs_command" -f -a "list" -d 'List packages on a device'
complete -c uad -n "__fish_uad_needs_command" -f -a "ls" -d 'List packages on a device'
complete -c uad -n "__fish_uad_needs_command" -f -a "uninstall" -d 'Uninstall packages (default removal action)'
complete -c uad -n "__fish_uad_needs_command" -f -a "rm" -d 'Uninstall packages (default removal action)'
complete -c uad -n "__fish_uad_needs_command" -f -a "enable" -d 'Restore (reinstall) packages'
complete -c uad -n "__fish_uad_needs_command" -f -a "restore" -d 'Restore (reinstall) packages'
complete -c uad -n "__fish_uad_needs_command" -f -a "disable" -d 'Disable packages (keeps data but prevents execution)'
complete -c uad -n "__fish_uad_needs_command" -f -a "info" -d 'Show detailed information about a package'
complete -c uad -n "__fish_uad_needs_command" -f -a "update" -d 'Update UAD package lists from remote repository'
complete -c uad -n "__fish_uad_needs_command" -f -a "completions" -d 'Generate shell completion script'
complete -c uad -n "__fish_uad_needs_command" -f -a "repl" -d 'Start interactive REPL mode'
complete -c uad -n "__fish_uad_needs_command" -f -a "shell" -d 'Start interactive REPL mode'
complete -c uad -n "__fish_uad_needs_command" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c uad -n "__fish_uad_using_subcommand devices" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand devices" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand list" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand list" -s s -l state -d 'Filter by package state' -r -f -a "all\t'Show all packages regardless of state'
enabled\t'Show only enabled packages'
disabled\t'Show only disabled packages'
uninstalled\t'Show only uninstalled packages'"
complete -c uad -n "__fish_uad_using_subcommand list" -s r -l removal -d 'Filter by removal category' -r -f -a "all\t''
recommended\t''
advanced\t''
expert\t''
unsafe\t''
unlisted\t''"
complete -c uad -n "__fish_uad_using_subcommand list" -s l -l list -d 'Filter by UAD list' -r -f -a "all\t''
aosp\t''
carrier\t''
google\t''
misc\t''
oem\t''
pending\t''
unlisted\t''"
complete -c uad -n "__fish_uad_using_subcommand list" -s q -l search -d 'Search pattern (matches package name or description)' -r
complete -c uad -n "__fish_uad_using_subcommand list" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand list" -s h -l help -d 'Print help (see more with \'--help\')'
complete -c uad -n "__fish_uad_using_subcommand list" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand ls" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand ls" -s s -l state -d 'Filter by package state' -r -f -a "all\t'Show all packages regardless of state'
enabled\t'Show only enabled packages'
disabled\t'Show only disabled packages'
uninstalled\t'Show only uninstalled packages'"
complete -c uad -n "__fish_uad_using_subcommand ls" -s r -l removal -d 'Filter by removal category' -r -f -a "all\t''
recommended\t''
advanced\t''
expert\t''
unsafe\t''
unlisted\t''"
complete -c uad -n "__fish_uad_using_subcommand ls" -s l -l list -d 'Filter by UAD list' -r -f -a "all\t''
aosp\t''
carrier\t''
google\t''
misc\t''
oem\t''
pending\t''
unlisted\t''"
complete -c uad -n "__fish_uad_using_subcommand ls" -s q -l search -d 'Search pattern (matches package name or description)' -r
complete -c uad -n "__fish_uad_using_subcommand ls" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand ls" -s h -l help -d 'Print help (see more with \'--help\')'
complete -c uad -n "__fish_uad_using_subcommand ls" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand uninstall" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand uninstall" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand uninstall" -l dry-run -d 'Dry run - show what would be done without actually doing it'
complete -c uad -n "__fish_uad_using_subcommand uninstall" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand uninstall" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand rm" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand rm" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand rm" -l dry-run -d 'Dry run - show what would be done without actually doing it'
complete -c uad -n "__fish_uad_using_subcommand rm" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand rm" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand enable" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand enable" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand enable" -l dry-run -d 'Dry run - show what would be done without actually doing it'
complete -c uad -n "__fish_uad_using_subcommand enable" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand enable" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand restore" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand restore" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand restore" -l dry-run -d 'Dry run - show what would be done without actually doing it'
complete -c uad -n "__fish_uad_using_subcommand restore" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand restore" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand disable" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand disable" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand disable" -l dry-run -d 'Dry run - show what would be done without actually doing it'
complete -c uad -n "__fish_uad_using_subcommand disable" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand disable" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand info" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand info" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand info" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand info" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand update" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand update" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand completions" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand completions" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand repl" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand repl" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand repl" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand repl" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand shell" -s d -l device -d 'Device serial number (optional, uses first device if not specified)' -r
complete -c uad -n "__fish_uad_using_subcommand shell" -s u -l user -d 'User ID (defaults to 0)' -r
complete -c uad -n "__fish_uad_using_subcommand shell" -s h -l help -d 'Print help'
complete -c uad -n "__fish_uad_using_subcommand shell" -s V -l version -d 'Print version'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "devices" -d 'List connected Android devices'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "list" -d 'List packages on a device'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "uninstall" -d 'Uninstall packages (default removal action)'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "enable" -d 'Restore (reinstall) packages'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "disable" -d 'Disable packages (keeps data but prevents execution)'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "info" -d 'Show detailed information about a package'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "update" -d 'Update UAD package lists from remote repository'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "completions" -d 'Generate shell completion script'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "repl" -d 'Start interactive REPL mode'
complete -c uad -n "__fish_uad_using_subcommand help; and not __fish_seen_subcommand_from devices list uninstall enable disable info update completions repl help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
