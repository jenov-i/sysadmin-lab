#!/usr/bin/env bash
# Préparation commune des deux VM Ubuntu Server 22.04 : graylog et srv-test.
# Le réseau statique est décrit dans configs/netplan-*.yaml.
set -euo pipefail

sudo apt-get update
sudo apt-get -y upgrade
sudo apt-get install -y curl lsb-release ca-certificates gnupg2 pwgen

cat <<'MSG'
Appliquer ensuite le Netplan sur chaque VM :
  graylog  : sudo cp configs/netplan-graylog.yaml  /etc/netplan/net-conf.yaml
  srv-test : sudo cp configs/netplan-srv-test.yaml /etc/netplan/net-conf.yaml
Puis : sudo chmod 600 /etc/netplan/net-conf.yaml && sudo netplan apply
MSG
