# lab-detection.zeek — détections maison pour le labo 11-515
# Chargé par /opt/zeek/share/zeek/site/local.zeek.
# Quatre signaux : scanner Nikto, chemins sensibles, requête DNS d'exfiltration
# et rafale de connexions SSH (≥ 5 en 10 s depuis la même source).

@load base/frameworks/notice
@load base/protocols/http
@load base/protocols/dns

module LAB;

export {
	redef enum Notice::Type += {
		Scan_Web_Nikto,
		Sensitive_Path,
		DNS_Exfiltration,
		SSH_Burst,
	};
}

global ssh_connexions: table[addr] of set[time];

# 1. User-Agent Nikto : reconnaissance web automatisée.
# Zeek normalise le nom d'en-tête en majuscules (USER-AGENT).
event http_header(c: connection, is_orig: bool, name: string, value: string)
	{
	if ( is_orig
	     && /[Uu][Ss][Ee][Rr]-[Aa][Gg][Ee][Nn][Tt]/ in name
	     && /[Nn][Ii][Kk][Tt][Oo]/ in value )
		NOTICE([$note=Scan_Web_Nikto,
		        $msg=fmt("LAB scanner web Nikto depuis %s", c$id$orig_h),
		        $sub=value,
		        $conn=c]);
	}

# 2. Lecture d'un fichier de secrets ou d'un dépôt Git exposé.
event http_request(c: connection, method: string, original_URI: string,
                   unescaped_URI: string, version: string)
	{
	if ( /(^|\/)\.env/ in unescaped_URI || /\.git\/config/ in unescaped_URI )
		NOTICE([$note=Sensitive_Path,
		        $msg=fmt("LAB chemin sensible demande : %s", unescaped_URI),
		        $sub=unescaped_URI,
		        $conn=c]);
	}

# 3. Requête DNS vers un domaine d'exfiltration connu du labo.
event dns_request(c: connection, msg: dns_msg, query: string, qtype: count, qclass: count)
	{
	if ( /exfil\.lab\.test/ in query )
		NOTICE([$note=DNS_Exfiltration,
		        $msg=fmt("LAB requete DNS suspecte : %s", query),
		        $sub=query,
		        $conn=c]);
	}

# 4. Rafale de connexions TCP vers le port SSH (force brute / balayage).
event new_connection(c: connection)
	{
	if ( c$id$resp_p != 22/tcp )
		return;

	# Le poste d'administration (192.168.99.1) enchaîne les SSH de script :
	# il est exclu pour éviter les auto-alertes.
	if ( c$id$orig_h == 192.168.99.1 )
		return;

	local source = c$id$orig_h;
	local maintenant = network_time();

	if ( source !in ssh_connexions )
		ssh_connexions[source] = set();

	local expirees: set[time];
	for ( t in ssh_connexions[source] )
		if ( maintenant - t > 10 sec )
			add expirees[t];
	for ( t in expirees )
		delete ssh_connexions[source][t];

	add ssh_connexions[source][maintenant];

	if ( |ssh_connexions[source]| >= 5 )
		{
		NOTICE([$note=SSH_Burst,
		        $msg=fmt("LAB rafale SSH : %d connexions en 10 s depuis %s",
		                 |ssh_connexions[source]|, source),
		        $src=source,
		        $identifier=cat(source)]);
		ssh_connexions[source] = set();
		}
	}
