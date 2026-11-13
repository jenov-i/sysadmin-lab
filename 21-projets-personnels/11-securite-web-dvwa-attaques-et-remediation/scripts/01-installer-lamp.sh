#!/usr/bin/env bash
# Guide § 3.1 — Ubuntu Server 20.04/22.04 : mise à jour et pile LAMP.
set -euo pipefail

sudo apt-get update
sudo apt-get -y upgrade
sudo apt-get install -y apache2 mysql-server php php-mysqli php-gd libapache2-mod-php git

sudo systemctl enable --now apache2 mysql
systemctl --no-pager --full status apache2 mysql | sed -n '1,20p'
