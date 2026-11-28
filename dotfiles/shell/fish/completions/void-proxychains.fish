if not set -q void_proxy_ports
    set -l conf_file (status dirname)/../conf.d/proxy.fish
    test -f $conf_file; and source $conf_file
end

function __void_proxychains_in_subcommand
    set -l tokens (commandline -cx)
    set -e tokens[1]
    set -l skip 0
    for tok in $tokens
        if test $skip -eq 1
            set skip 0
            continue
        end
        switch $tok
            case -p --port -a --address
                set skip 1
            case '-*'
                continue
            case '*'
                return 0
        end
    end
    return 1
end

complete -c void-proxychains -n "not __void_proxychains_in_subcommand; and not __fish_prev_arg_in -p --port -a --address" -s h -l help -d "Show help"
complete -c void-proxychains -n "not __void_proxychains_in_subcommand; and not __fish_prev_arg_in -p --port -a --address" -s p -l port -xa "$void_proxy_ports" -d "SOCKS5 port"
complete -c void-proxychains -n "not __void_proxychains_in_subcommand; and not __fish_prev_arg_in -p --port -a --address" -s a -l address -xa "127.0.0.1" -d "SOCKS5 address (default 127.0.0.1)"
complete -c void-proxychains -n "not __void_proxychains_in_subcommand; and __fish_prev_arg_in -p --port" -xa "$void_proxy_ports" -d "SOCKS5 port"
complete -c void-proxychains -n "not __void_proxychains_in_subcommand; and __fish_prev_arg_in -a --address" -xa "127.0.0.1" -d "SOCKS5 address"
complete -c void-proxychains -n "not __fish_prev_arg_in -p --port -a --address" -xa "(__fish_complete_subcommand -p --port -a --address)"
