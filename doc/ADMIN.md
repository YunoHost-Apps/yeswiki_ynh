#### YesWiki Ectoplasme

This branch installs YesWiki Ectoplasme (5.x) from the release zip of its latest tag on repository.yeswiki.net, served by nginx and PHP-FPM, with a PostgreSQL database.

- `__INSTALL_DIR__` holds the code and the main wiki. Its `files` folder is a symlink to `__DATA_DIR__/files`.
- YunoHost writes the database, the address, the PHP binary for background jobs and outgoing mail into `__INSTALL_DIR__/private/.env`. Those values win over the wiki's settings page, and YunoHost writes them again at each upgrade or URL change. Lines you add to that file are kept.
- A cron job (`/etc/cron.d/__APP__`) empties the main wiki's queue of background jobs every minute. Farm wikis run their jobs at the end of page views.
- Run a wiki command as the app user: `cd __INSTALL_DIR__ && sudo -u __APP__ php__PHP_VERSION__ src/commands/console list`.

#### Farm

The `ferme` extension is installed and switched on in the main wiki: the AjouterWiki page creates a wiki, AdminWikis lists them. Each new wiki is a folder of `__INSTALL_DIR__`, served at `https://__DOMAIN____PATH__/<folder>/`, with its tables in the same PostgreSQL database under a prefix of its own. Its `index.php` loads the code of `__INSTALL_DIR__`.

The farm creates its wikis in `__INSTALL_DIR__`, so the app user owns that folder. With SFTP on, root has to own it for SFTP to lock users in, and the farm can no longer create wikis.

At each upgrade, the package keeps the farm wikis, points them at the new code and runs their migrations. A farm wiki whose migrations fail gets a warning and does not stop the upgrade. Outgoing mail is set for the main wiki only.

#### Accounts

The wiki has its own accounts. The YunoHost SSO and LDAP do not sign anyone in. The installer creates a first admin account named after the YunoHost user you chose, with the password you gave.

#### Upgrading from YesWiki 4.x

The upgrade unpacks Ectoplasme over the 4.x wiki, runs its migrations on MariaDB (Ectoplasme sets the old custom code aside in `private/doryphore`, see its README), copies every table to PostgreSQL with `db:copy`, which stops if a row count differs, then drops the MariaDB database and the sudoers file and hooks of the yunohost and importer extensions.

Take a full backup first. YunoHost's safety backup leaves out `__DATA_DIR__`, and the Ectoplasme migrations convert some images in `files/`, so a failed upgrade does not put those back.

What does not come across: the YunoHost SSO (accounts created through it have no password the wiki knows, so their owners reset it with "Forgotten password"), the YunoHost apps importer, the CLIC model, and 4.x farms, which the upgrade refuses.

#### Upgrading from the binary version of this branch

The first versions of this branch ran the YesWiki binary. The upgrade stops its service, brings the main wiki and the farm wikis up from `__INSTALL_DIR__/wiki` to `__INSTALL_DIR__`, and serves them with PHP-FPM.

During the upgrade, nginx answers with an "Upgrade in progress" page (status 503) as long as `/var/www/.__APP__-maintenance.html` exists. If an interrupted upgrade left it behind, deleting it puts the wiki back online.
