#!/bin/bash -e

is_true() {
    case "$(echo "${1:-}" | tr '[:upper:]' '[:lower:]')" in
        1|true|yes|on) return 0 ;;
        *) return 1 ;;
    esac
}

main() {
    mkdir -p /etc/nginx/ports.d
    setup_mappings /etc/nginx/ports.d
    install_ports_to_nginx_conf
}

install_ports_to_nginx_conf() {
    sed '/http\|stream/,$ d' -i /etc/nginx/nginx.conf
    cat <<'EOF' >> /etc/nginx/nginx.conf
stream {
    log_format portforwarder '$remote_addr [$time_local] $protocol $status $bytes_sent $bytes_received $session_time "$ssl_preread_server_name"';
    access_log /dev/stdout portforwarder;
    include /etc/nginx/ports.d/*.conf;
}
EOF
}
setup_mappings() {
    DIR=$1
    get_port_mappings | while read incoming_port forwarded_host forwarded_port; do
        if [ "$forwarded_port" = "" ]; then
            forwarded_port=$incoming_port
        fi

        generate_port_forwarding_config $incoming_port $forwarded_host $forwarded_port > $DIR/forward-$incoming_port.conf
    done
}

get_port_mappings() {
    set | grep "^PORT_" | sed 's/PORT_//; s/[=:]/ /g'
}

generate_access_rules() {
    if [ -n "${ALLOWED_IPS:-}" ]; then
        echo "$ALLOWED_IPS" | tr ',' ' ' | awk '{for (i=1; i<=NF; i++) if ($i != "") print "        allow " $i ";"}'
        if is_true "${DEBUG_BLOCKED_IPS:-}"; then
            echo "        deny all;"
            echo "        access_log /dev/stdout portforwarder;"
            echo "        error_log /dev/stderr info;"
        else
            echo "        deny all;"
        fi
    fi
}

generate_port_forwarding_config() {
    inport="$1"
    outhost="$2"
    outport="$3"
cat <<EOF
    upstream backend_$inport {
        server $outhost:$outport;
    }

    server {
        listen $inport;
$(generate_access_rules)
        proxy_pass backend_$inport;
    }
EOF
}

main
