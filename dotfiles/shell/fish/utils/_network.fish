function myip --description 'Retrieve IP information using ip-api.com'
    set URL "http://chabokan.net/ip/"

    check_command curl

    echo "Fetching IP information from $URL"

    curl $URL -s
end

function myinterfaces --description 'Display full details for physical, VPN, and tunnel network interfaces using nmcli'
    # Ensure nmcli is installed before running
    if not command -v nmcli >/dev/null
        set_color red
        echo "Error: 'nmcli' (NetworkManager) is not installed or not in PATH." >&2
        set_color normal
        return 1
    end

    # Fetch and loop through matching interfaces
    # Filters for: ethernet, wifi, vpn, tun, and wireguard
    set -l devices (nmcli -t -f DEVICE,TYPE device | grep -E 'ethernet|wifi|vpn|tun|wireguard' | cut -d: -f1)

    if test -z "$devices"
        set_color yellow
        echo "No active physical, VPN, or tunnel interfaces found."
        set_color normal
        return 0
    end

    for dev in $devices
        set_color --bold cyan
        echo "=== Interface: $dev ==="
        set_color normal

        nmcli device show "$dev"
        echo ""
    end
end

if not set -q void_proxy_ports
    set -l conf_file (status dirname)/../conf.d/proxy.fish
    test -f $conf_file; and source $conf_file
end

for port in $void_proxy_ports
    function proxy$port --inherit-variable port --description "Run command via void-proxychains on SOCKS5 port $port"
        if test (count $argv) -eq 0; or contains -- "$argv[1]" -h --help
            echo "Usage: proxy$port <command> [args...]"
            return 0
        end
        void-proxychains -p $port $argv
    end

    complete -c proxy$port -xa "(__fish_complete_subcommand)"
end
