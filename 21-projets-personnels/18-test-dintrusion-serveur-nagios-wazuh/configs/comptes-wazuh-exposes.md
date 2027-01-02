# Comptes Wazuh exposés dans `/root/wazuh-passwords.txt`

Fichier original : `-rw------- root:root`, 1 335 octets, daté du 2 janvier 2027
11:03. Les mots de passe générés à l'installation sont stockés **en clair** ;
seuls les noms de comptes sont publiés ici.

| Type | Compte | Rôle dans la pile |
|---|---|---|
| Indexer / dashboard | `admin` | Administrateur Wazuh Indexer et Dashboard (`all_access`, `admin_tenant`) |
| Indexer | `anomalyadmin` | Détection d'anomalies |
| Indexer / dashboard | `kibanaserver` | Compte de service de Wazuh Dashboard vers l'Indexer |
| Indexer | `kibanaro` | Lecture seule, droits sur `.kibana` |
| Indexer | `logstash` | Indexation (Filebeat / Logstash) |
| Indexer | `readall` | Lecture de tous les index |
| Indexer | `snapshotrestore` | Sauvegarde et restauration d'index |
| API Wazuh | `wazuh` | Compte API utilisé pour la vérification (JWT 398 caractères, `/manager/info` v4.14.12) |
| API Wazuh | `wazuh-wui` | Compte API du Dashboard (mot de passe aussi dans `wazuh.yml`) |

## Autres secrets lisibles en root

- `/root/wazuh-install-files/` : clés privées et certificats de la pile
  (`root-ca.key`, `admin-key.pem`, `wazuh-server-key.pem`,
  `wazuh-dashboard-key.pem`, `wazuh-indexer-key.pem`, `config.yml`) en
  `400`/`600 root:root`.
- `/root/wazuh-passwords.txt` existe aussi dans
  `/root/wazuh-install-files/wazuh-passwords.txt`.
- `/usr/local/nagios/etc/telegram.conf` : jeton de bot Telegram et `chat_id`
  en clair (`600 nagios:nagios`).

## Recommandations

1. Révoquer et régénérer tous les mots de passe Wazuh et le jeton Telegram.
2. Supprimer `/root/wazuh-passwords.txt`, `wazuh-install-files.tar` et les
   journaux d'installation après déploiement, ou les placer dans un coffre.
3. Chiffrer les secrets au repos (Ansible Vault, sops, coffre d'entreprise).
4. Restreindre l'accès à l'API (55000) et au Dashboard (8443) à un réseau
   d'administration, et imposer le MFA sur le Dashboard.
