# AvenziaWeb 0.0.1-alpha · Avenzia Group

**Préversion de test.** Lire SECURITY.md avant installation. Utiliser un VPS de test Debian 12 AMD64 avec systemd, accès root, curl, iproute2, util-linux, openssl, certificats CA et accès aux registres. Sauvegarder les services existants. PostgreSQL local avec authentification peer est nécessaire au panel. L’agent requiert Docker rootful et des cgroups. Les scripts installent les paquets PostgreSQL ou Docker manquants si possible. Docker peut gérer ses propres règles réseau. Ils ne modifient pas les configurations de proxy existantes.

## Installation

Dans un shell root, après examen des scripts et vérification de leur provenance, une fois la préversion publiée

```bash
curl -fsSL https://raw.githubusercontent.com/AvenziaWeb/AvenziaWeb-Releases/main/install.sh | bash
curl -fsSL https://raw.githubusercontent.com/AvenziaWeb/AvenziaWeb-Releases/main/install-agent.sh | bash
```

Pour une installation locale, transférer tout le dossier dist, y compris les sommes et signatures, dans /root/aw. L’archive seule contient les exécutables et les scripts. Les fichiers de contrôle externes sont également nécessaires. Vérifier l’empreinte de release.pem indépendamment.

```bash
cd /root/aw
openssl dgst -sha256 -verify release.pem -signature checksums.sha256.sig checksums.sha256
sha256sum -c checksums.sha256
AW_LOCAL="$PWD" PANEL_PORT=9080 bash install.sh
AW_LOCAL="$PWD" AGENT_PORT=9443 bash install-agent.sh
```

Installer chaque composant sur son hôte. Les ports peuvent être changés au premier lancement. L’agent précharge Nginx et MariaDB et construit l’image PHP avec mysqli et PDO MySQL. Un second passage ne réinitialise pas les comptes. En cas d’interruption inspecter les fichiers et services créés avant toute reprise.

## Première connexion

Depuis votre poste, créer un tunnel avec `ssh -L 9080:127.0.0.1:9080 root@VOTRE_VPS`. Ouvrir http://127.0.0.1:9080 et saisir le jeton imprimé par l’installation. Choisir un identifiant tel que root, une adresse e-mail et un mot de passe unique de 12 caractères minimum. Renseigner un nom et l’URL sans barre finale. Se connecter après validation.

Pour un agent distant, utiliser une URL HTTPS joignable depuis le node. Exemple à intégrer manuellement dans un Caddy existant après vérification des noms et ports, puis recharger votre proxy.

```caddyfile
panel.example.org {
    reverse_proxy 127.0.0.1:9080
}
```

Ne pas exposer le port interne du panel. Quand l’URL configurée est en HTTPS, le navigateur doit utiliser HTTPS pour la session.

## Premier site

1. Dans Rôles et permissions, créer éventuellement un rôle dérivé avec dashboard.view, sites.view et files.view, files.edit, files.upload. Dans Utilisateurs, créer le client et lui attribuer le rôle voulu. Le rôle Utilisateur par défaut inclut déjà la gestion de ses fichiers et bases.
2. Dans Nodes, saisir IP joignable, port TLS, capacité en Mio, Gio et pourcentage CPU. Sur la même machine, 127.0.0.1 convient comme IP de contrôle. Cliquer sur Associer. Exécuter la commande affichée sur le node et saisir le jeton séparément. Attendre la première mesure. En cas d’échec vérifier la connectivité dans les deux sens et régénérer le jeton.
3. Dans Allocations, sélectionner le node et une IP réellement assignée à son interface. Ajouter les ports 18080 à 18100. Autoriser uniquement les ports nécessaires dans votre réseau.
4. Dans Sites web, créer un site, choisir son propriétaire et son node, sélectionner IP + port et une allocation libre. Choisir statique ou PHP. Exemple de limites initiales avec PHP, 256 Mio, 100 % CPU, 2 Gio indicatifs, une base. Confirmer puis ouvrir l’adresse. Le mode automatique choisit une allocation libre de l’IP sélectionnée.
5. Dans Fichiers, remplacer index.html ou index.php. Limite de 10 Mio par fichier. Les conteneurs lisent www en lecture seule. Supprimer le contenu d’un dossier avant de le supprimer.
6. Dans Bases de données, créer une base associée au site. Conserver le secret affiché une seule fois. L’hôte interne est mysql, port 3306. Le nom SQL et l’utilisateur sont identiques et commencent par aw. Utiliser mysqli ou PDO MySQL. Aucune publication du port 3306. Pour supprimer un site, supprimer ses bases au préalable.

## Certificat HTTPS sur IP

L’accès IP standard utilise HTTP. Pour demander HTTPS dès la création, installer préalablement sur le node un certificat reconnu par le magasin système, avec l’adresse IP dans le SAN. Dans /etc/avenziaweb/ip/203.0.113.10/ placer fullchain.pem et privkey.pem. Pour IPv6 remplacer chaque deux-points de l’adresse canonique par un souligné. Le répertoire parent reste réservé à l’administrateur et à aw-agent pour la vérification des fichiers. Le répertoire monté dans Nginx doit être traversable par le groupe numérique 101 et la clé lisible par ce groupe uniquement et root. Ne monter que les deux fichiers nécessaires, sans liens symboliques. Choisir IP + port · HTTPS dans l’assistant. Une erreur TLS pendant le contrôle initial interrompt la création. Renouvellement manuel suivi d’un redémarrage du site. La génération ACME sur IP et les certificats privés automatiques ne sont pas inclus.

## Domaines

Sur un node équipé de Caddy 2 avec API locale, vérifier que le fichier /etc/caddy/Caddyfile est bien la configuration active. Garder les ports 80 et 443 sous le contrôle du proxy existant. Ajouter manuellement au niveau global des sites la ligne suivante, en dehors des blocs.

```caddyfile
import /var/lib/avenziaweb/agent/proxy/*.caddy
```

Vérifier que Caddy et aw-agent peuvent lire le fichier et ses imports. Toute modification en mémoire seule pourrait être perdue au rechargement. Valider le fichier. Passer CADDY à 1 dans /etc/avenziaweb/agent.env puis exécuter `systemctl restart avenziaweb-agent`. Réserver les noms à ce node, ne jamais utiliser un domaine déjà desservi par une autre application. Pointer A ou AAAA vers son IP publique. Choisir le mode Domaine dans l’assistant. Le contrôle DNS attend l’IP d’allocation ou du node. Caddy gère l’obtention du certificat et ses redirections. Le panel vérifie le certificat présenté. Les délais et échecs ACME restent visibles dans journalctl -u caddy. Un proxy Nginx ou Apache peut aussi être configuré manuellement vers une allocation HTTP.

## Exploitation et récupération SSH

```bash
sudo avenziaweb status
sudo avenziaweb doctor
sudo avenziaweb version
sudo avenziaweb activation show-status
sudo avenziaweb activation regenerate
sudo avenziaweb admin reset-password
sudo avenziaweb admin create
sudo avenziaweb restart
sudo avenziaweb update
sudo journalctl -u avenziaweb-panel -u avenziaweb-agent -n 100
```

La régénération est réservée à l’instance non configurée. Pour retrouver un accès, utiliser admin reset-password avec le nom administrateur ou admin create pour en ajouter un. La CLI demande un mot de passe sans espaces. En dernier recours, `sudo avenziaweb setup reset` demande REINITIALISER, crée un dump PostgreSQL dans /var/lib/avenziaweb, révoque les sessions et rouvre l’assistant. Les comptes existants restent présents, choisir un nouvel identifiant et e-mail. Conserver le nouveau jeton hors journaux.

La mise à jour du panel déclenche systemd sur sa machine. Mettre à jour séparément les agents distants. La sauvegarde couvre configuration et base du panel, le retour arrière automatique couvre les exécutables. Sauvegarder les www et volumes MariaDB séparément avant intervention.

