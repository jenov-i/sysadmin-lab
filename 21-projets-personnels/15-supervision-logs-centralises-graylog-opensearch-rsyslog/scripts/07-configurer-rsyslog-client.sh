#!/usr/bin/env bash
# VM srv-test : rsyslog transmet tous les journaux locaux en Syslog 23/UDP vers Graylog.
# La ligne « @ » utilise UDP (utiliser « @@ » pour TCP).
set -euo pipefail

sudo apt-get update
sudo apt-get install -y rsyslog

sudo tee /etc/rsyslog.d/10-graylog.conf >/dev/null <<'CONF'
*.* @192.168.20.10:514;RSYSLOG_SyslogProtocol23Format
CONF

sudo rsyslogd -N1
sudo systemctl restart rsyslog.service
sudo systemctl status --no-pager rsyslog
