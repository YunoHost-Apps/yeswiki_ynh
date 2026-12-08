#### YesWiki Ectoplasme

Cette branche installe YesWiki Ectoplasme (5.x) à partir du zip de son dernier tag sur repository.yeswiki.net, servi par nginx et PHP-FPM, avec une base PostgreSQL.

- `__INSTALL_DIR__` contient le code et le wiki principal. Son dossier `files` est un lien symbolique vers `__DATA_DIR__/files`.
- YunoHost écrit la base de données, l'adresse, le binaire PHP des tâches de fond et l'envoi des mails dans `__INSTALL_DIR__/private/.env`. Ces valeurs l'emportent sur la page de réglages du wiki, et YunoHost les réécrit à chaque mise à jour ou changement d'adresse. Les lignes que vous ajoutez dans ce fichier sont conservées.
- Une tâche cron (`/etc/cron.d/__APP__`) vide chaque minute la file des tâches de fond du wiki principal. Les wikis de la ferme passent les leurs à la fin des affichages de pages.
- Pour lancer une commande du wiki en tant qu'utilisateur de l'app : `cd __INSTALL_DIR__ && sudo -u __APP__ php__PHP_VERSION__ src/commands/console list`.

#### Ferme

L'extension `ferme` est installée et activée dans le wiki principal : la page AjouterWiki crée un wiki, AdminWikis les liste. Chaque nouveau wiki est un dossier de `__INSTALL_DIR__`, servi à `https://__DOMAIN____PATH__/<dossier>/`, avec ses tables dans la même base PostgreSQL sous un préfixe à lui. Son `index.php` charge le code de `__INSTALL_DIR__`.

La ferme crée ses wikis dans `__INSTALL_DIR__`, c'est pourquoi ce dossier appartient à l'utilisateur de l'app. Avec le SFTP activé, il doit appartenir à root pour que le SFTP y enferme les utilisateurs, et la ferme ne peut plus créer de wikis.

À chaque mise à jour, le paquet garde les wikis de la ferme, les fait pointer vers le nouveau code et lance leurs migrations. Un wiki de la ferme dont les migrations échouent donne un avertissement sans arrêter la mise à jour. L'envoi des mails n'est réglé que pour le wiki principal.

#### Comptes

Le wiki a ses propres comptes. Le SSO et le LDAP de YunoHost ne connectent personne. L'installation crée un premier compte administrateur, au nom de l'utilisateur YunoHost choisi, avec le mot de passe donné.

#### Mise à jour depuis YesWiki 4.x

La mise à jour décompresse Ectoplasme par-dessus le wiki 4.x, lance ses migrations sur MariaDB (Ectoplasme met l'ancien code personnalisé de côté dans `private/doryphore`, voir son README), copie toutes les tables dans PostgreSQL avec `db:copy`, qui s'arrête si un nombre de lignes diffère, puis supprime la base MariaDB, le fichier sudoers et les hooks des extensions yunohost et importer.

Faites d'abord une sauvegarde complète. La sauvegarde de sécurité de YunoHost ne contient pas `__DATA_DIR__`, et les migrations d'Ectoplasme convertissent certaines images de `files/` : une mise à jour ratée ne les remet pas en place.

Ce qui ne suit pas : le SSO YunoHost (les comptes créés par lui n'ont pas de mot de passe connu du wiki, leurs titulaires le réinitialisent avec « Mot de passe oublié »), l'importateur d'applications YunoHost, le modèle CLIC, et les fermes 4.x, que la mise à jour refuse.

#### Mise à jour depuis la version binaire de cette branche

Les premières versions de cette branche faisaient tourner le binaire YesWiki. La mise à jour arrête son service, remonte le wiki principal et les wikis de la ferme de `__INSTALL_DIR__/wiki` vers `__INSTALL_DIR__`, et les sert avec PHP-FPM.

Pendant la mise à jour, nginx répond par une page « Mise à jour en cours » (code 503) tant que `/var/www/.__APP__-maintenance.html` existe. Si une mise à jour interrompue l'a laissé en place, le supprimer remet le wiki en ligne.
