#!/bin/bash
# Shared functions of the YesWiki Ectoplasme package: the release zip served by PHP-FPM, with its farm wikis in subfolders.

shopt -s expand_aliases
alias noooOoOOOOoOoooOoOoooPerm="chown"

# Runs the console of the main wiki, or of the farm wiki in $YESWIKI_WIKI_DIR, as the app user
yeswicli() {
  local wiki="${YESWIKI_WIKI_DIR:-$install_dir}"
  local -a environment=(
    YESWIKI_INSTANCE_DIR="$wiki"
    ASYNC_PHP_BINARY="/usr/bin/php$php_version"
  )
  if [ -n "${YESWIKI_COPY_PASSWORD:-}" ]; then
    environment+=(YESWIKI_COPY_PASSWORD="$YESWIKI_COPY_PASSWORD")
  fi
  (
    cd "$wiki"
    ynh_exec_as_app env "${environment[@]}" "php$php_version" "$install_dir/src/commands/console" "$@"
  )
}

# Runs the migrations of the main wiki, which exit 0 even when one fails
yeswiki_migrate() {
  local output
  output=$(yeswicli migrate 2>&1) || {
    echo "$output"
    ynh_die "The YesWiki migrations could not run, see the output above"
  }
  echo "$output"
  if grep -q "AU_ERROR" <<< "$output"; then
    ynh_die "A YesWiki migration failed (AU_ERROR above). Fix its cause and run the upgrade again: the failed migrations stay pending."
  fi
}

# Installs the ferme extension the package ships into the main wiki's own extensions
ferme_setup() {
  mkdir --parents "$install_dir/custom/extensions/ferme"
  ynh_setup_source --dest_dir="$install_dir/custom/extensions/ferme" --source_id="ferme" --full_replace
  chown -R $app:www-data "$install_dir/custom/extensions"
}

# Lists the farm wikis, the subfolders of the install dir whose index.php loads the main wiki's program
farm_wikis() {
  local index
  for index in "$install_dir"/*/index.php; do
    if [ -f "$index" ] && grep -q "define('YESWIKI_PROGRAM_DIR'" "$index"; then
      dirname "$index"
    fi
  done
}

# Points every farm wiki at the program in the install dir, then runs its migrations
farm_wikis_migrate() {
  local wiki output program
  program=$(realpath "$install_dir")
  for wiki in $(farm_wikis); do
    sed --in-place "s#define('YESWIKI_PROGRAM_DIR', '[^']*')#define('YESWIKI_PROGRAM_DIR', '$program')#" "$wiki/index.php"
    if [ -f "$wiki/yeswicli" ]; then
      sed --in-place "s#^[^ ]*php[0-9.]* [^ ]*/src/commands/console#php$php_version $program/src/commands/console#" "$wiki/yeswicli"
    fi
    rm --force "$wiki/worker.php" "$wiki/Caddyfile" "$wiki/private/.upgrading"
    if ! output=$(YESWIKI_WIKI_DIR="$wiki" yeswicli migrate 2>&1) || grep -q "AU_ERROR" <<< "$output"; then
      echo "$output"
      ynh_print_warn "The farm wiki $(basename "$wiki") could not be migrated, see above"
    fi
  done
}

# Moves the address of every farm wiki along with the main wiki's
farm_wikis_change_url() {
  local wiki file
  for wiki in $(farm_wikis); do
    for file in "$wiki/private/.env" "$wiki/yeswiki.config.php"; do
      if [ -f "$file" ]; then
        ynh_replace --match="https://$old_domain${old_path%/}/" --replace="https://$new_domain${new_path%/}/" --file="$file"
      fi
    done
  done
}

# The files and folders a code upgrade keeps: the wiki's own data and the farm wikis
kept_on_upgrade() {
  local wiki kept=".env yeswiki.config.php yeswiki.config.php.migrated robots.txt custom private"
  for wiki in $(farm_wikis); do
    kept="$kept $(basename "$wiki")"
  done
  echo "$kept"
}

# Root owns the install dir only when SFTP must lock users in it, the app owns it otherwise and can create farm wikis there
install_dir_owner() {
  if [ "${with_sftp:-0}" -eq 1 ]; then
    noooOoOOOOoOoooOoOoooPerm root:root "$install_dir"
    setfacl -m g:$app:r-x "$install_dir"
  else
    chown $app:www-data "$install_dir"
  fi
  setfacl -m g:www-data:r-x "$install_dir"
  chmod 750 "$install_dir"
}

# Gives the wiki and its data to the app user
set_permissions() {
  chown -R $app:www-data "$install_dir"
  install_dir_owner
  chown -R $app:www-data "$data_dir"
  if [ -f "$install_dir/private/.env" ]; then
    chmod 640 "$install_dir/private/.env"
  fi
}

# Points the CLI wrapper of the main wiki at the PHP version of the package
yeswicli_php() {
  if [ -f "$install_dir/yeswicli" ]; then
    sed --in-place "s#\bphp[0-9.]* #php$php_version #g" "$install_dir/yeswicli"
  fi
}

# Copies what is in $1 and missing from $2 into $2, then deletes $1, which is kept when the copy fails
merge_into() {
  if ! cp --archive --no-clobber "$1/." "$2/"; then
    ynh_print_warn "Could not merge $1 into $2, both are left as they are"
    return 1
  fi
  rm --recursive --force -- "$1"
}

# Keeps the wiki's files/ in the data dir behind a symlink
files_link() {
  local files="$install_dir/files"
  if [ -d "$files" ] && [ ! -L "$files" ]; then
    if [ -z "$(ls -A "$data_dir/files" 2>/dev/null)" ]; then
      rmdir "$data_dir/files" 2>/dev/null || true
      mv --no-target-directory "$files" "$data_dir/files"
    else
      merge_into "$files" "$data_dir/files" || ynh_die "$files could not be moved to $data_dir/files"
    fi
  fi
  mkdir --parents "$data_dir/files"
  ln --symbolic --force --no-dereference "$data_dir/files" "$files"
}

# Writes the settings YunoHost owns into the wiki's private/.env, which wins over the wiki's settings, and keeps every other line
env_write() {
  local file="$install_dir/private/.env"
  local key
  local -A values=(
    [DB_DRIVER]="pgsql"
    [DB_HOST]="127.0.0.1"
    [DB_PORT]="5432"
    [DB_DATABASE]="$db_name"
    [DB_USER]="$db_user"
    [DB_PASSWORD]="$db_pwd"
    [BASE_URL]="https://$domain${path%/}/?"
    [ASYNC_PHP_BINARY]="/usr/bin/php$php_version"
    [CONTACT_MAIL_FUNC]="smtp"
    [CONTACT_SMTP_HOST]="127.0.0.1"
    [CONTACT_SMTP_PORT]="587"
    [CONTACT_SMTP_USER]="$app"
    [CONTACT_SMTP_PASS]="$mail_pwd"
    [CONTACT_SMTP_SECURE]="tls"
    [CONTACT_SMTP_VERIFY_PEER]="false"
    [CONTACT_FROM]="$app@$domain"
  )
  mkdir --parents "$(dirname "$file")"
  touch "$file"
  for key in "${!values[@]}" YESWIKI_QUEUE_CONSUMER TRUSTED_PROXIES; do
    sed --in-place "/^$key=/d" "$file"
  done
  for key in $(printf '%s\n' "${!values[@]}" | sort); do
    printf '%s=%s\n' "$key" "${values[$key]}" >> "$file"
  done
  chown $app:www-data "$file"
  chmod 640 "$file"
}

# Whether the install dir still holds a YesWiki 4.x (Doryphore) wiki
is_doryphore() {
  [ -f "$install_dir/wakka.config.php" ] || [ -f "$install_dir/wakka.php" ]
}

# Whether the Doryphore wiki is the master of a farm, which this package cannot move
doryphore_is_farm() {
  [ -d "$install_dir/tools/ferme" ] && compgen -G "$install_dir/*/wakka.config.php" >/dev/null
}

# Gets rid of what the yunohost and importer extensions needed under 4.x
doryphore_cleanup() {
  ynh_safe_rm "/etc/sudoers.d/$app"
  ynh_safe_rm "/etc/yunohost/hooks.d/post_app_install/${app}_sync_app_importer.sh"
  ynh_safe_rm "/etc/yunohost/hooks.d/post_app_remove/${app}_sync_app_importer.sh"
  ynh_safe_rm "/etc/yunohost/hooks.d/post_user_create/${app}_sync_user_importer.sh"
  ynh_safe_rm "/etc/yunohost/hooks.d/post_user_delete/${app}_sync_user_importer.sh"
  ynh_app_setting_delete --key=with_app_importer
  ynh_app_setting_delete --key=protect_against_basic_auth_spoofing
}

# Drops the MariaDB database and account the 4.x wiki used, once its rows are in PostgreSQL
doryphore_drop_mysql() {
  if ynh_mysql_database_exists "$db_name"; then
    ynh_mysql_drop_db "$db_name"
  fi
  if ynh_mysql_user_exists "$db_user"; then
    ynh_mysql_drop_user "$db_user"
  fi
}

# Whether the install dir holds the layout of the alpha package, where a binary served wiki/
is_binary_layout() {
  [ -d "$install_dir/wiki" ] && [ -d "$install_dir/bin" ]
}

# Stops the binary's service and brings the wiki and its farm wikis up from wiki/ to the install dir
binary_layout_move() {
  local entry
  if [ -f "/etc/systemd/system/$app.service" ]; then
    ynh_config_remove_systemd
  fi
  if ynh_hide_warnings yunohost service status "$app" >/dev/null 2>&1; then
    yunohost service remove "$app"
  fi
  ynh_safe_rm "/var/log/$app"
  ynh_safe_rm "/etc/logrotate.d/$app"
  rm --recursive --force -- "$install_dir/bin" "$install_dir/program" "$install_dir/caddy"
  rm --recursive --force -- "$install_dir/wiki/Caddyfile" "$install_dir/wiki/worker.php" "$install_dir/wiki/index.php" "$install_dir/wiki/src"
  shopt -s dotglob
  for entry in "$install_dir"/wiki/*; do
    mv -- "$entry" "$install_dir/"
  done
  shopt -u dotglob
  rmdir "$install_dir/wiki"
  ynh_app_setting_delete --key=port
}

# Puts up the page nginx serves instead of the wiki while it is being upgraded
maintenance_on() {
  cp "$(dirname "${BASH_SOURCE[0]}")/../conf/maintenance.html" "/var/www/.$app-maintenance.html"
  chmod 644 "/var/www/.$app-maintenance.html"
}

# Takes the maintenance page down
maintenance_off() {
  rm --force "/var/www/.$app-maintenance.html"
}
