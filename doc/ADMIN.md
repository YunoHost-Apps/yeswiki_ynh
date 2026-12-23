#### LDAP/SSO integration

SSO authentication is supported by default. It is possible to choose the standalone YesWiki authentication during install.

If you upgraded from YesWiki version < 4.4.4 and want to use the SSO authentication, you must add `'enable_yunohost_sso' => true,` in the `wakka.config.php` file.

#### SFTP access

SFTP users are locked in `__INSTALL_DIR__`, which must belong to root for that, so nothing can be created directly in it. The ferme extension needs to create wikis there: on a farm, SFTP alone is refused, use the SSH access, which also allows SFTP, with a key. If you add the ferme extension to a wiki with SFTP access, turn on the SSH access as well, otherwise the farm cannot create wikis.

#### SSH access

Turn on "SSH access" in the config panel, then put the public keys in `__INSTALL_DIR__/.ssh/authorized_keys`, owned by `__APP__`, with mode 600 for the file and 700 for `.ssh`. Upgrades keep both the keys and the access. Adding `__APP__` to the `ssh.app` group by hand is not enough: YunoHost takes it out at each upgrade.

#### Where the files are

The `files` folder of the wiki is in `__DATA_DIR__`, and `__INSTALL_DIR__/files` is a symlink to it. `private` stays in `__INSTALL_DIR__`, because the ferme extension moves folders into it. YunoHost leaves the data dir out of the safety backup it makes before an upgrade, and keeps it in regular backups. SFTP users are locked in `__INSTALL_DIR__`, so they cannot follow this link.

The wikis of a farm keep their own `files`, `private` and `cache` folders. Before an upgrade, YunoHost moves them to `/var/www/.__APP__-ferme-parking`, then puts them back at the end of the upgrade, or when it restores the safety backup after a failed one. If that folder is still there after an upgrade, its content belongs to the farm wikis of the same name.

During the safety backup and the upgrade, nginx answers with an "Upgrade in progress" page (status 503) instead of the wiki, as long as the file `/var/www/.__APP__-maintenance.html` exists. If an interrupted upgrade left it behind, deleting it puts the wiki back online.
