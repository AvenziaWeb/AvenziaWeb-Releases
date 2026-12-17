# Sécurité de l’alpha

Réserver cette préversion à un réseau de test et à des utilisateurs de confiance. Aucun audit externe. Signaler les problèmes en privé aux administrateurs de l’organisation AvenziaWeb. Ne communiquer ni jeton ni sauvegarde.

- Le panel écoute sur la boucle locale et utilise PostgreSQL via le compte Unix avenziaweb. Exposer uniquement un proxy HTTPS de confiance, avec restriction des en-têtes Host et du débit. Ne jamais servir un site client sur le même hôte DNS ou la même IP de navigation que le panel. Les cookies ne sont pas isolés par port.
- Limiter le port de l’agent au panel par les règles réseau de l’hébergeur. Le compte aw-agent a accès au démon Docker, ce qui équivaut en pratique à des privilèges root. Un réseau Docker par site sépare les conteneurs. Les connexions sortantes restent possibles. Bloquer les réseaux de gestion et métadonnées depuis les bridges dans l’infrastructure. Préférer un node séparé. Contrôler les publications Docker même avec un pare-feu local.
- Les jetons d’association expirent en dix minutes. L’agent envoie son empreinte TLS et reçoit une clé de service révocable. Le panel doit conserver cette clé dans PostgreSQL. Restreindre et chiffrer ses sauvegardes. Les secrets MariaDB locaux sont dans le dossier du site hors www et accessibles aux administrateurs Docker. Les mots de passe SQL client ne sont affichés qu’à la création et à la rotation.
- Le stockage est mesuré sans quota dur. Les bases utilisent une enveloppe supplémentaire par site. Les actions Docker et la transaction SQL ne constituent pas une transaction distribuée. Après coupure pendant une opération, vérifier les ressources portant le label aw.site et réconcilier manuellement.
- Conserver la clé RSA de distribution hors dépôts et sauvegardes publiques. Vérifier le script initial et la clé par un canal indépendant. Une signature téléchargée avec une clé non vérifiée ne suffit pas à authentifier la première installation.

