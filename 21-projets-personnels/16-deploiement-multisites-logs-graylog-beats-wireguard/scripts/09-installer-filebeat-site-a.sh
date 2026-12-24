#!/usr/bin/env bash
# VM client-srv (Site A, Ubuntu) : installation de Filebeat 8.x, configuration et test.
# Source : mémoire ESGAE 2025-2026, pages 47-51 (figures 16 à 21, captures 13 à 17).
# La réception dans Graylog exige un Beats Input « Beats-Input » sur 0.0.0.0:5044.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_SRC="${1:-${SCRIPT_DIR}/../configs/filebeat.yml}"

wget -qO - https://artifacts.elastic.co/GPG-KEY-elasticsearch \
  | sudo gpg --dearmor --batch --yes -o /usr/share/keyrings/elastic-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/elastic-keyring.gpg] https://artifacts.elastic.co/packages/8.x/apt stable main" \
  | sudo tee /etc/apt/sources.list.d/elastic-8.x.list

sudo apt-get update
sudo apt-get install -y filebeat
filebeat version

sudo cp "$CONFIG_SRC" /etc/filebeat/filebeat.yml
sudo chown root:root /etc/filebeat/filebeat.yml
sudo chmod 644 /etc/filebeat/filebeat.yml

sudo filebeat test config -e
sudo systemctl enable --now filebeat
sudo systemctl status --no-pager filebeat
