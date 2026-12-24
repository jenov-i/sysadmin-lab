<?php
// Extrait de /var/www/html/DVWA/config/config.inc.php (copié depuis config.inc.php.dist).
// Guide § 3.4 : renseigner la base, l'utilisateur et le mot de passe MySQL créés au § 3.2.
// Les valeurs réelles du laboratoire source ne sont pas publiées : placeholders uniquement.
$_DVWA = array();
$_DVWA[ 'db_server' ]   = '127.0.0.1';
$_DVWA[ 'db_database' ] = 'dvwa';
$_DVWA[ 'db_user' ]     = '<DB_USER>';
$_DVWA[ 'db_password' ] = '<DB_PASSWORD>';
$_DVWA[ 'db_port' ]     = '3306';

// Paramètres signalés par la page d'accueil DVWA (§ 3.5).
$_DVWA[ 'default_security_level' ] = 'low';
$_DVWA[ 'allow_url_include' ]      = true;
