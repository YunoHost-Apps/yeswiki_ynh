#### Intégration LDAP/SSO

L'authentification SSO est prise en charge, mais peut être remplacée par une authentification propre à YesWiki.

Si vous mettez à jour depuis une version de YesWiki < 4.4.4 et que vous voulez utiliser l'authentification SSO de YunoHost, vous devez ajouter `'enable_yunohost_sso' => true,` dans le fichier `wakka.config.php`.

#### Accès SFTP

Les utilisateurs SFTP sont enfermés dans `__INSTALL_DIR__`, qui doit pour cela appartenir à root : rien ne peut être créé directement dedans. L'extension ferme a besoin d'y créer des wikis. Sur une ferme, le SFTP seul est donc refusé, utilisez l'accès SSH, qui permet aussi le SFTP, avec une clé. Si vous ajoutez l'extension ferme à un wiki avec accès SFTP, activez aussi l'accès SSH, sinon la ferme ne peut pas créer de wikis.

#### Accès SSH

Activez « Accès SSH » dans le panneau de configuration, puis mettez les clés publiques dans `__INSTALL_DIR__/.ssh/authorized_keys`, propriété de `__APP__`, avec les droits 600 sur le fichier et 700 sur `.ssh`. Les mises à jour conservent les clés et l'accès. Ajouter `__APP__` au groupe `ssh.app` à la main ne suffit pas : YunoHost l'en retire à chaque mise à jour.

#### Emplacement des fichiers

Le dossier `files` du wiki est dans `__DATA_DIR__`, et `__INSTALL_DIR__/files` est un lien symbolique vers lui. `private` reste dans `__INSTALL_DIR__`, parce que l'extension ferme y déplace des dossiers. YunoHost ne met pas le dossier de données dans la sauvegarde de sécurité qu'il fait avant une mise à jour, mais le garde dans les sauvegardes classiques. Les utilisateurs SFTP sont enfermés dans `__INSTALL_DIR__` et ne peuvent pas suivre ce lien.

Les wikis d'une ferme gardent leurs propres dossiers `files`, `private` et `cache`. Avant une mise à jour, YunoHost les déplace dans `/var/www/.__APP__-ferme-parking`, puis les remet en place à la fin de la mise à jour, ou en restaurant la sauvegarde de sécurité si elle a échoué. Si ce dossier existe encore après une mise à jour, son contenu appartient aux wikis de la ferme du même nom.

Pendant la sauvegarde de sécurité et la mise à jour, nginx répond par une page « Mise à jour en cours » (code 503) à la place du wiki, tant que le fichier `/var/www/.__APP__-maintenance.html` existe. Si une mise à jour interrompue l'a laissé en place, le supprimer remet le wiki en ligne.
