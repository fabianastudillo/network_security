#!/bin/bash
# Configuración del router/firewall de P-10 (Listado 1 del README).
# Docker no garantiza el orden eth0/eth1, así que se localizan las interfaces
# por su IP: EXT = red externa 10.8.0.0/24, INT = red interna 192.168.20.0/24.
set -e
EXT=$(ip -o -4 addr show | awk '/ 10\.8\.0\.11\//{print $2}')
INT=$(ip -o -4 addr show | awk '/ 192\.168\.20\.11\//{print $2}')
echo "[router] Docker asignó: externa=$EXT interna=$INT"

# El README asume eth0 = externa y eth1 = interna: si Docker las asignó al
# revés, se renombran (las rutas conectadas vuelven al subir las interfaces).
if [ "$EXT" != "eth0" ]; then
    ip link set "$EXT" down; ip link set "$INT" down
    ip link set "$EXT" name tmp-ext; ip link set "$INT" name eth1
    ip link set tmp-ext name eth0
    ip link set eth0 up; ip link set eth1 up
fi
EXT=eth0; INT=eth1
echo "[router] externa=$EXT interna=$INT"

# Salida a Internet por la VM (10.8.0.1)
ip route replace default via 10.8.0.1 dev "$EXT"

# NAT (enmascaramiento de salida por la interfaz externa)
iptables -t nat -A POSTROUTING ! -d 10.8.0.0/24 -j MASQUERADE -o "$EXT"

# Filtrado de ENTRADA (ingress): solo permitir SSH
iptables -A FORWARD -i "$EXT" -p tcp -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A FORWARD -i "$EXT" -p tcp --dport 22 -j ACCEPT
iptables -A FORWARD -i "$EXT" -p tcp -j DROP

# Filtrado de SALIDA (egress): bloquear www.example.com
# (Tarea 0: añada aquí, o a mano en el router, las reglas de dos sitios más)
# El rango 93.184.216.0/24 es el del enunciado de SEED, pero www.example.com
# ya no vive ahí (hoy está detrás de una CDN y sus IP cambian). Por eso se
# bloquea también lo que el nombre resuelve al arrancar el router.
iptables -A FORWARD -i "$INT" -d 93.184.216.0/24 -j DROP
for ip in $(dig +short A www.example.com example.com | grep -E '^[0-9.]+$' | sort -u); do
    iptables -A FORWARD -i "$INT" -d "$ip" -j DROP
done

iptables -S FORWARD
