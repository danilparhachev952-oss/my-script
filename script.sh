#!/bin/bash

echo "Выберите машину для настройки:"
echo "1) ISP"
echo "2) HQ-RTR"
echo "3) BR-RTR"
echo "4) BR-FW"
echo "5) HQ-SRV"
echo "6) BR-SRV"
echo "7) HQ-CLI"
read -p "Введите номер (1-7): " choice

case $choice in
  1)
    hostnamectl set-hostname isp.au-team.irpo
    timedatectl set-timezone Europe/Moscow

    echo "net.ipv4.ip_forward = 1" > /etc/sysctl.d/99-forward.conf
    sysctl -w net.ipv4.ip_forward=1

    mkdir -p /etc/net/ifaces/{ens18,ens19,ens20}

    printf "TYPE=eth\nBOOTPROTO=dhcp\nONBOOT=yes\n" > /etc/net/ifaces/ens18/options

    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens19/options
    echo "172.16.1.1/28" > /etc/net/ifaces/ens19/ipv4address

    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens20/options
    echo "172.16.2.1/28" > /etc/net/ifaces/ens20/ipv4address

    systemctl restart network

    iptables -t nat -F
    iptables -t nat -A POSTROUTING -s 172.16.1.0/28 -o ens18 -j MASQUERADE
    iptables -t nat -A POSTROUTING -s 172.16.2.0/28 -o ens18 -j MASQUERADE

    iptables-save > /etc/sysconfig/iptables
    systemctl enable --now iptables
    ;;
  2)
    hostnamectl set-hostname hq-rtr.au-team.irpo
    timedatectl set-timezone Europe/Moscow

    useradd -m -s /bin/bash net_admin
    echo "net_admin:P@ssw0rd" | chpasswd
    usermod -aG wheel net_admin
    echo "net_admin ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/net_admin
    chmod 440 /etc/sudoers.d/net_admin

    echo "net.ipv4.ip_forward = 1" > /etc/sysctl.d/99-forward.conf
    sysctl -w net.ipv4.ip_forward=1

    mkdir -p /etc/net/ifaces/{ens19,ens20,ens20.100,ens20.200,ens20.999,gre1}

    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens19/options
    echo "172.16.1.2/28" > /etc/net/ifaces/ens19/ipv4address
    echo "default via 172.16.1.1" > /etc/net/ifaces/ens19/ipv4route

    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens20/options

    printf "TYPE=vlan\nHOST=ens20\nVID=100\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens20.100/options
    echo "192.168.1.1/27" > /etc/net/ifaces/ens20.100/ipv4address

    printf "TYPE=vlan\nHOST=ens20\nVID=200\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens20.200/options
    echo "192.168.2.1/28" > /etc/net/ifaces/ens20.200/ipv4address

    printf "TYPE=vlan\nHOST=ens20\nVID=999\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens20.999/options
    echo "192.168.3.1/29" > /etc/net/ifaces/ens20.999/ipv4address

    printf "TYPE=iptun\nTUNTYPE=gre\nTUNLOCAL=172.16.1.2\nTUNREMOTE=172.16.2.2\nTUNTTL=64\nTUNOPTIONS='ttl 64'\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/gre1/options
    echo "10.10.10.1/30" > /etc/net/ifaces/gre1/ipv4address

    systemctl restart network

    iptables -t nat -F
    iptables -t nat -A POSTROUTING -s 192.168.0.0/16 -o ens19 -j MASQUERADE

    iptables-save > /etc/sysconfig/iptables
    systemctl enable --now iptables

    echo "DHCPDARGS=ens20.200" > /etc/sysconfig/dhcpd

    cat << 'EOC' > /etc/dhcp/dhcpd.conf
ddns-update-style none;
default-lease-time 600;
max-lease-time 7200;
authoritative;
subnet 192.168.2.0 netmask 255.255.255.240 {
  range 192.168.2.2 192.168.2.14;
  option routers 192.168.2.1;
  option domain-name-servers 192.168.1.2;
  option domain-name "au-team.irpo";
}
EOC

    systemctl enable --now dhcpd

    sed -i 's/ospfd=no/ospfd=yes/' /etc/frr/daemons

    cat << 'EOC' > /etc/frr/frr.conf
frr defaults traditional
hostname hq-rtr.au-team.irpo
interface gre1
 no ip ospf passive
 ip ospf authentication message-digest
 ip ospf message-digest-key 1 md5 P@ssw0rd
router ospf
 passive-interface default
 network 10.10.10.0/30 area 0
 network 192.168.1.0/27 area 0
 network 192.168.2.0/28 area 0
 network 192.168.3.0/29 area 0
EOC

    chown frr:frr /etc/frr/frr.conf
    systemctl enable --now frr && systemctl restart frr
    ;;
  3)
    hostnamectl set-hostname br-rtr.au-team.irpo
    timedatectl set-timezone Europe/Moscow

    useradd -m -s /bin/bash net_admin
    echo "net_admin:P@ssw0rd" | chpasswd
    usermod -aG wheel net_admin
    echo "net_admin ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/net_admin
    chmod 440 /etc/sudoers.d/net_admin

    echo "net.ipv4.ip_forward = 1" > /etc/sysctl.d/99-forward.conf
    sysctl -w net.ipv4.ip_forward=1

    mkdir -p /etc/net/ifaces/{ens19,ens20,gre1}

    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens19/options
    echo "172.16.2.2/28" > /etc/net/ifaces/ens19/ipv4address
    echo "default via 172.16.2.1" > /etc/net/ifaces/ens19/ipv4route

    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens20/options
    echo "192.168.4.1/30" > /etc/net/ifaces/ens20/ipv4address

    printf "TYPE=iptun\nTUNTYPE=gre\nTUNLOCAL=172.16.2.2\nTUNREMOTE=172.16.1.2\nTUNTTL=64\nTUNOPTIONS='ttl 64'\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/gre1/options
    echo "10.10.10.2/30" > /etc/net/ifaces/gre1/ipv4address

    systemctl restart network

    iptables -t nat -F
    iptables -t nat -A POSTROUTING -s 192.168.0.0/16 -o ens19 -j MASQUERADE
    iptables-save > /etc/sysconfig/iptables
    systemctl enable --now iptables

    sed -i 's/ospfd=no/ospfd=yes/' /etc/frr/daemons

    cat << 'EOC' > /etc/frr/frr.conf
frr defaults traditional
hostname br-rtr.au-team.irpo
interface gre1
 no ip ospf passive
 ip ospf authentication message-digest
 ip ospf message-digest-key 1 md5 P@ssw0rd
interface ens20
 no ip ospf passive
router ospf
 passive-interface default
 network 10.10.10.0/30 area 0
 network 192.168.4.0/30 area 0
EOC

    chown frr:frr /etc/frr/frr.conf
    systemctl enable --now frr && systemctl restart frr
    ;;
  4)
    hostnamectl set-hostname br-fw.au-team.irpo
    timedatectl set-timezone Europe/Moscow

    echo "net.ipv4.ip_forward = 1" > /etc/sysctl.d/99-forward.conf
    sysctl -w net.ipv4.ip_forward=1

    mkdir -p /etc/net/ifaces/{ens18,ens19}

    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens18/options
    echo "192.168.4.2/30" > /etc/net/ifaces/ens18/ipv4address
    echo "default via 192.168.4.1" > /etc/net/ifaces/ens18/ipv4route

    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens19/options
    echo "192.168.5.1/28" > /etc/net/ifaces/ens19/ipv4address

    systemctl restart network

    sed -i 's/ospfd=no/ospfd=yes/' /etc/frr/daemons

    cat << 'EOC' > /etc/frr/frr.conf
frr defaults traditional
hostname br-fw.au-team.irpo
interface ens18
 no ip ospf passive
router ospf
 passive-interface default
 network 192.168.4.0/30 area 0
 network 192.168.5.0/28 area 0
EOC

    chown frr:frr /etc/frr/frr.conf
    systemctl enable --now frr && systemctl restart frr
    ;;
  5)
    hostnamectl set-hostname hq-srv.au-team.irpo && timedatectl set-timezone Europe/Moscow
    useradd -m -u 2027 -s /bin/bash sshuser && echo "sshuser:P@ssw0rd" | chpasswd && usermod -aG wheel sshuser
    echo "sshuser ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/sshuser && chmod 440 /etc/sudoers.d/sshuser
    mkdir -p /etc/net/ifaces/ens18
    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens18/options
    echo "192.168.1.2/27" > /etc/net/ifaces/ens18/ipv4address && echo "default via 192.168.1.1" > /etc/net/ifaces/ens18/ipv4route
    echo "nameserver 127.0.0.1" > /etc/net/ifaces/ens18/resolv.conf
    systemctl restart network && resolvconf -u
    echo "Authorized access only" > /etc/issue.net
    printf "Port 2027\nAllowUsers sshuser\nMaxAuthTries 2\nBanner /etc/issue.net\n" >> /etc/openssh/sshd_config && systemctl restart sshd

    mkdir -p /etc/bind/zone
    cat << 'EOC' > /etc/bind/options.conf
options {
    version "unknown";
    directory "/etc/bind/zone";
    listen-on { 127.0.0.1; 192.168.1.2; };
    allow-query { any; };
    allow-recursion { 127.0.0.1; 192.168.0.0/16; 10.10.10.0/30; };
    forwarders { 77.88.8.7; 77.88.8.3; };
    dnssec-validation no;
};
EOC
    cat << 'EOC' > /etc/bind/local.conf
zone "au-team.irpo" { type master; file "au-team.irpo.db"; };
zone "1.168.192.in-addr.arpa" { type master; file "1.168.192.db"; };
zone "2.168.192.in-addr.arpa" { type master; file "2.168.192.db"; };
zone "4.168.192.in-addr.arpa" { type master; file "4.168.192.db"; };
zone "5.168.192.in-addr.arpa" { type master; file "5.168.192.db"; };
EOC
    cat << 'EOC' > /etc/bind/zone/au-team.irpo.db
$TTL 1D
@ IN SOA hq-srv.au-team.irpo. root.au-team.irpo. ( 2026121001 1D 1H 1W 3H )
@ IN NS hq-srv.au-team.irpo.
hq-rtr IN A 192.168.1.1
hq-srv IN A 192.168.1.2
hq-cli IN A 192.168.2.2
br-rtr IN A 192.168.4.1
br-fw IN A 192.168.4.2
br-srv IN A 192.168.5.2
docker IN A 172.16.1.1
web IN A 172.16.2.1
EOC
    printf '$TTL 1D\n@ IN SOA hq-srv.au-team.irpo. root.au-team.irpo. ( 2026121001 1D 1H 1W 3H )\n@ IN NS hq-srv.au-team.irpo.\n1 IN PTR hq-rtr.au-team.irpo.\n2 IN PTR hq-srv.au-team.irpo.\n' > /etc/bind/zone/1.168.192.db
    printf '$TTL 1D\n@ IN SOA hq-srv.au-team.irpo. root.au-team.irpo. ( 2026121001 1D 1H 1W 3H )\n@ IN NS hq-srv.au-team.irpo.\n2 IN PTR hq-cli.au-team.irpo.\n' > /etc/bind/zone/2.168.192.db
    printf '$TTL 1D\n@ IN SOA hq-srv.au-team.irpo. root.au-team.irpo. ( 2026121001 1D 1H 1W 3H )\n@ IN NS hq-srv.au-team.irpo.\n1 IN PTR br-rtr.au-team.irpo.\n2 IN PTR br-fw.au-team.irpo.\n' > /etc/bind/zone/4.168.192.db
    printf '$TTL 1D\n@ IN SOA hq-srv.au-team.irpo. root.au-team.irpo. ( 2026121001 1D 1H 1W 3H )\n@ IN NS hq-srv.au-team.irpo.\n2 IN PTR br-srv.au-team.irpo.\n' > /etc/bind/zone/5.168.192.db
    chown -R named:named /etc/bind/zone && named-checkconf -z && systemctl enable --now bind
    ;;
  6)
    hostnamectl set-hostname br-srv.au-team.irpo
    timedatectl set-timezone Europe/Moscow

    useradd -m -u 2027 -s /bin/bash sshuser
    echo "sshuser:P@ssw0rd" | chpasswd
    usermod -aG wheel sshuser
    echo "sshuser ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/sshuser
    chmod 440 /etc/sudoers.d/sshuser

    mkdir -p /etc/net/ifaces/ens18
    printf "TYPE=eth\nBOOTPROTO=static\nONBOOT=yes\n" > /etc/net/ifaces/ens18/options
    echo "192.168.5.2/28" > /etc/net/ifaces/ens18/ipv4address
    echo "default via 192.168.5.1" > /etc/net/ifaces/ens18/ipv4route
    echo "nameserver 192.168.1.2" > /etc/net/ifaces/ens18/resolv.conf
    systemctl restart network && resolvconf -u

    echo "Authorized access only" > /etc/issue.net
    printf "Port 2027\nAllowUsers sshuser\nMaxAuthTries 2\nBanner /etc/issue.net\n" >> /etc/openssh/sshd_config
    systemctl restart sshd
    ;;
  7)
    hostnamectl set-hostname hq-cli.au-team.irpo
    timedatectl set-timezone Europe/Moscow

    mkdir -p /etc/net/ifaces/ens18
    rm -f /etc/net/ifaces/ens18/{resolv.conf,ipv4address,ipv4route}
    printf "TYPE=eth\nBOOTPROTO=dhcp\nONBOOT=yes\n" > /etc/net/ifaces/ens18/options

    systemctl restart network && resolvconf -u
    ;;
  *)
    echo "Неверный выбор!"
    exit 1
    ;;
esac
