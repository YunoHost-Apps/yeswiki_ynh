#### Ectoplasme, served by a single binary

This branch installs YesWiki Ectoplasme (5.x) from the binary published on repository.yeswiki.net. The binary holds PHP, the Caddy web server and YesWiki. It runs as the `__APP__` systemd service, listens on `127.0.0.1:__PORT__`, and nginx forwards the wiki's address to it. There is no PHP-FPM and no Composer.

- `__INSTALL_DIR__/bin/yeswiki` is the binary. Root owns it, so the wiki cannot replace it: upgrade the YunoHost app to get a new version.
- `__INSTALL_DIR__/program` holds the YesWiki code the binary writes out. You can delete it, the binary writes it again.
- `__INSTALL_DIR__/wiki` is the wiki itself: `yeswiki.config.php`, `custom/`, `private/`. Its `files` folder is a symlink to `__DATA_DIR__/files`. SFTP users are locked in `__INSTALL_DIR__` and cannot follow it.
- The database is PostgreSQL.
- The service's log is `/var/log/__APP__/__APP__.log`.

YunoHost writes the database, the address, outgoing mail and background jobs into `__INSTALL_DIR__/wiki/private/.env`. Those values win over `yeswiki.config.php` and the wiki's settings page, and YunoHost writes them again at each upgrade or URL change. Lines you add to that file are kept.

To run a wiki command, as root:

```bash
cd __INSTALL_DIR__/wiki
sudo -u __APP__ env YESWIKI_PROGRAM_ROOT=__INSTALL_DIR__/program __INSTALL_DIR__/bin/yeswiki --instance __INSTALL_DIR__/wiki list
```

#### Farm

The `ferme` extension is installed and switched on in the main wiki: the AjouterWiki page creates a wiki, AdminWikis lists them. Each new wiki is a folder of `__INSTALL_DIR__/wiki`, served at `https://__DOMAIN____PATH__/<folder>/`, with its tables in the same PostgreSQL database under a prefix of its own. The binary serves them all. The main wiki runs as a PHP worker, the farm wikis run one PHP request at a time.

The package keeps its own Caddyfile in `__INSTALL_DIR__/wiki/Caddyfile` and writes it again at each upgrade, because the one the binary ships refuses wikis in subfolders. It also tells PHP which folder each farm wiki is in: the `index.php` that `core:create-instance` writes in 5.0.0-alpha9 does not say it, and without that a farm wiki loads the main wiki's extensions.

At each upgrade, the package points every farm wiki at the new program and runs its migrations. A farm wiki whose migrations fail gets a warning and does not stop the upgrade. Outgoing mail is set for the main wiki only.

#### Accounts

The wiki has its own accounts. The YunoHost SSO and LDAP do not sign anyone in. The installer creates a first admin account named after the YunoHost user you chose, with the password you gave.

#### Upgrading from YesWiki 4.x

The upgrade moves a 4.x wiki to Ectoplasme and from MariaDB to PostgreSQL:

1. it moves `custom/`, `tools/`, `themes/`, `private/` and `wakka.config.php` into `__INSTALL_DIR__/wiki`, where Ectoplasme sets the old custom code aside in `private/doryphore` (see its README);
2. it runs the Ectoplasme migrations on the MariaDB database;
3. it copies every table to PostgreSQL with `db:copy`, which stops if a row count differs;
4. it then drops the MariaDB database and removes PHP-FPM, the sudoers file and the hooks of the yunohost and importer extensions.

Take a full backup first. YunoHost's safety backup leaves out `__DATA_DIR__`, and the Ectoplasme migrations convert some images in `files/`, so a failed upgrade does not put those back.

What does not come across:

- the YunoHost SSO: accounts created through it have no password the wiki knows, so their owners reset it with "Forgotten password";
- the YunoHost apps importer and the CLIC model;
- 4.x farms: the upgrade refuses a wiki that has farm wikis. A 4.x wiki without farm wikis gets the Ectoplasme `ferme` extension.

During the upgrade, nginx answers with an "Upgrade in progress" page (status 503) as long as `/var/www/.__APP__-maintenance.html` exists. If an interrupted upgrade left it behind, deleting it puts the wiki back online.
