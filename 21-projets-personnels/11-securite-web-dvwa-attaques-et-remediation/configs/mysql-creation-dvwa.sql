-- Guide § 3.2 — après « sudo mysql_secure_installation » et « mysql -u root -p ».
-- Remplacer <DB_USER> et <DB_PASSWORD> : aucune valeur réelle du guide n'est publiée.
CREATE DATABASE dvwa;
CREATE USER '<DB_USER>'@'localhost' IDENTIFIED BY '<DB_PASSWORD>';
GRANT ALL PRIVILEGES ON dvwa.* TO '<DB_USER>'@'localhost';
FLUSH PRIVILEGES;
EXIT;
