#!/bin/sh
# Temporary captive-portal fixture for hostnet time-baseline cold-boot test.
set -u
case "${1:-}" in
up)
	iptables -I OUTPUT -p udp --dport 123 -j DROP 2>/dev/null || true
	ip6tables -I OUTPUT -p udp --dport 123 -j DROP 2>/dev/null || true
	grep -q 'hostnet-tb-fixture' /etc/hosts || \
		printf '127.0.0.1 mirrors.ustc.edu.cn # hostnet-tb-fixture\n' >> /etc/hosts
	;;
down)
	iptables -D OUTPUT -p udp --dport 123 -j DROP 2>/dev/null || true
	ip6tables -D OUTPUT -p udp --dport 123 -j DROP 2>/dev/null || true
	sed -i '/# hostnet-tb-fixture$/d' /etc/hosts
	;;
*) echo "usage: $0 up|down" >&2; exit 2 ;;
esac
