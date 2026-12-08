#### Ectoplasme, servi par un seul binaire

Cette branche installe YesWiki Ectoplasme (5.x) à partir du binaire publié sur repository.yeswiki.net. Le binaire contient PHP, le serveur web Caddy et YesWiki. Il tourne comme service systemd `__APP__`, écoute sur `127.0.0.1:__PORT__`, et nginx lui transmet l'adresse du wiki. Il n'y a ni PHP-FPM ni Composer.

- `__INSTALL_DIR__/bin/yeswiki` est le binaire. Il appartient à root, le wiki ne peut donc pas le remplacer : mettez à jour l'app YunoHost pour changer de version.
- `__INSTALL_DIR__/program` contient le code de YesWiki que le binaire y écrit. Vous pouvez le supprimer, le binaire le réécrit.
- `__INSTALL_DIR__/wiki` est le wiki lui-même : `yeswiki.config.php`, `custom/`, `private/`. Son dossier `files` est un lien symbolique vers `__DATA_DIR__/files`. Les utilisateurs SFTP sont enfermés dans `__INSTALL_DIR__` et ne peuvent pas le suivre.
- La base de données est PostgreSQL.
- Le journal du service est `/var/log/__APP__/__APP__.log`.

YunoHost écrit la base de données, l'adresse, l'envoi des mails et les tâches de fond dans `__INSTALL_DIR__/wiki/private/.env`. Ces valeurs l'emportent sur `yeswiki.config.php` et sur la page de configuration du wiki, et YunoHost les réécrit à chaque mise à jour ou changement d'adresse. Les lignes que vous ajoutez dans ce fichier sont conservées.

Pour lancer une commande du wiki, en root :

```bash
cd __INSTALL_DIR__/wiki
sudo -u __APP__ env YESWIKI_PROGRAM_ROOT=__INSTALL_DIR__/program __INSTALL_DIR__/bin/yeswiki --instance __INSTALL_DIR__/wiki list
```

#### Ferme

L'extension `ferme` est installée et activée dans le wiki principal : la page AjouterWiki crée un wiki, AdminWikis les liste. Chaque nouveau wiki est un dossier de `__INSTALL_DIR__/wiki`, servi à `https://__DOMAIN____PATH__/<dossier>/`, avec ses tables dans la même base PostgreSQL sous un préfixe à lui. Le binaire les sert tous. Le wiki principal tourne en worker PHP, les wikis de la ferme une requête PHP à la fois.

Le paquet garde son propre Caddyfile dans `__INSTALL_DIR__/wiki/Caddyfile` et le réécrit à chaque mise à jour, parce que celui du binaire refuse les wikis dans des sous-dossiers. Il indique aussi à PHP dans quel dossier se trouve chaque wiki de la ferme : l'`index.php` qu'écrit `core:create-instance` en 5.0.0-alpha9 ne le dit pas, et sans cela un wiki de la ferme charge les extensions du wiki principal.

À chaque mise à jour, le paquet fait pointer chaque wiki de la ferme vers le nouveau programme et lance ses migrations. Un wiki de la ferme dont les migrations échouent donne un avertissement sans arrêter la mise à jour. L'envoi des mails n'est réglé que pour le wiki principal.

#### Comptes

Le wiki a ses propres comptes. Le SSO et le LDAP de YunoHost ne connectent personne. L'installation crée un premier compte administrateur, au nom de l'utilisateur YunoHost choisi, avec le mot de passe donné.

#### Mise à jour depuis YesWiki 4.x

La mise à jour passe un wiki 4.x à Ectoplasme et de MariaDB à PostgreSQL :

1. elle déplace `custom/`, `tools/`, `themes/`, `private/` et `wakka.config.php` dans `__INSTALL_DIR__/wiki`, où Ectoplasme met l'ancien code personnalisé de côté dans `private/doryphore` (voir son README) ;
2. elle lance les migrations d'Ectoplasme sur la base MariaDB ;
3. elle copie toutes les tables dans PostgreSQL avec `db:copy`, qui s'arrête si un nombre de lignes diffère ;
4. elle supprime ensuite la base MariaDB, PHP-FPM, le fichier sudoers et les hooks des extensions yunohost et importer.

Faites d'abord une sauvegarde complète. La sauvegarde de sécurité de YunoHost ne contient pas `__DATA_DIR__`, et les migrations d'Ectoplasme convertissent certaines images de `files/` : une mise à jour ratée ne les remet pas en place.

Ce qui ne suit pas :

- le SSO YunoHost : les comptes créés par lui n'ont pas de mot de passe connu du wiki, leurs titulaires le réinitialisent avec « Mot de passe oublié » ;
- l'importateur d'applications YunoHost et le modèle CLIC ;
- les fermes 4.x : la mise à jour refuse un wiki qui a des wikis de ferme. Un wiki 4.x sans wikis de ferme reçoit l'extension `ferme` d'Ectoplasme.

Pendant la mise à jour, nginx répond par une page « Mise à jour en cours » (code 503) tant que `/var/www/.__APP__-maintenance.html` existe. Si une mise à jour interrompue l'a laissé en place, le supprimer remet le wiki en ligne.
