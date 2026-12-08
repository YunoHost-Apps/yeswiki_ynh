#!/bin/bash
# Shared functions of the YesWiki Ectoplasme package: one binary serves the wiki in $install_dir/wiki behind nginx.

shopt -s expand_aliases
alias noooOoOOOOoOoooOoOoooPerm="chown"

# Runs the YesWiki binary as the app user, with its program and Caddy's state under the install dir
yeswiki_exec() {
  local -a environment=(
    YESWIKI_PROGRAM_ROOT="$install_dir/program"
    XDG_DATA_HOME="$install_dir/caddy"
    XDG_CONFIG_HOME="$install_dir/caddy"
  )
  local name
  for name in YESWIKI_COPY_PASSWORD PHP_INI_SCAN_DIR; do
    if [ -n "${!name:-}" ]; then
      environment+=("$name=${!name}")
    fi
  done
  (
    cd "$install_dir/wiki"
    ynh_exec_as_app env "${environment[@]}" "$install_dir/bin/yeswiki" "$@"
  )
}

# Runs a command of the wiki's own console, through the binary
yeswicli() {
  yeswiki_exec --instance "$install_dir/wiki" "$@"
}

# Writes the new program for the wiki and runs its migrations, which exit 0 even when one fails
yeswiki_migrate() {
  local output
  output=$(yeswiki_exec migrate "$install_dir/wiki" 2>&1) || {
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
  mkdir --parents "$install_dir/wiki/custom/extensions/ferme"
  ynh_setup_source --dest_dir="$install_dir/wiki/custom/extensions/ferme" --source_id="ferme" --full_replace
  chown -R $app:$app "$install_dir/wiki/custom/extensions"
}

# Writes the Caddyfile the binary uses instead of its own, which refuses the farm wikis in subfolders
caddyfile_write() {
  ynh_config_add --template="Caddyfile" --destination="$install_dir/wiki/Caddyfile"
  chown $app:$app "$install_dir/wiki/Caddyfile"
  chmod 640 "$install_dir/wiki/Caddyfile"
}

# Lists the farm wikis, the subfolders of the main wiki that hold a configuration and an index.php
farm_wikis() {
  local config
  for config in "$install_dir"/wiki/*/yeswiki.config.php; do
    if [ -f "$config" ] && [ -f "$(dirname "$config")/index.php" ]; then
      dirname "$config"
    fi
  done
}

# Points every farm wiki at the program the main wiki runs, then runs its migrations
farm_wikis_migrate() {
  local program wiki output
  program=$(grep -oP "define\('YESWIKI_PROGRAM_DIR', '\K[^']+" "$install_dir/wiki/index.php")
  [ -n "$program" ] || ynh_die "Could not read the program the main wiki runs from $install_dir/wiki/index.php"
  for wiki in $(farm_wikis); do
    sed --in-place "s#define('YESWIKI_PROGRAM_DIR', '[^']*')#define('YESWIKI_PROGRAM_DIR', '$program')#" "$wiki/index.php"
    if [ -f "$wiki/yeswicli" ]; then
      sed --in-place "s#^[^ ]*php [^ ]*/src/commands/console#$install_dir/program/php $program/src/commands/console#" "$wiki/yeswicli"
    fi
    if ! output=$(yeswiki_exec migrate "$wiki" 2>&1) || grep -q "AU_ERROR" <<< "$output"; then
      echo "$output"
      ynh_print_warn "The farm wiki $(basename "$wiki") could not be migrated, see above"
    fi
    rm --force "$wiki/private/.upgrading"
  done
}

# Moves the address of every farm wiki along with the main wiki's
farm_wikis_change_url() {
  local wiki
  for wiki in $(farm_wikis); do
    ynh_replace --match="https://$old_domain${old_path%/}/" --replace="https://$new_domain${new_path%/}/" --file="$wiki/yeswiki.config.php"
  done
}

# Creates the folders of the binary, of the program it writes out, of Caddy's state and of the wiki
layout_create() {
  mkdir --parents "$install_dir/bin" "$install_dir/program" "$install_dir/caddy" "$install_dir/wiki/private"
}

# Root owns the binary so the wiki cannot replace it, the app owns what the binary writes
layout_permissions() {
  noooOoOOOOoOoooOoOoooPerm root:root "$install_dir" "$install_dir/bin" "$install_dir/bin/yeswiki"
  chmod 750 "$install_dir"
  chmod 755 "$install_dir/bin" "$install_dir/bin/yeswiki"
  setfacl -m g:$app:r-x "$install_dir"
  chown -R $app:$app "$install_dir/program" "$install_dir/caddy" "$install_dir/wiki" "$data_dir"
  chmod 750 "$install_dir/wiki/private"
  if [ -f "$install_dir/wiki/private/.env" ]; then
    chmod 600 "$install_dir/wiki/private/.env"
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
  local files="$install_dir/wiki/files"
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

# Writes the settings YunoHost owns into the wiki's private/.env, which wins over yeswiki.config.php, and keeps every other line
env_write() {
  local file="$install_dir/wiki/private/.env"
  local key
  local -A values=(
    [DB_DRIVER]="pgsql"
    [DB_HOST]="127.0.0.1"
    [DB_PORT]="5432"
    [DB_DATABASE]="$db_name"
    [DB_USER]="$db_user"
    [DB_PASSWORD]="$db_pwd"
    [BASE_URL]="https://$domain${path%/}/?"
    [TRUSTED_PROXIES]="127.0.0.1,::1"
    [YESWIKI_QUEUE_CONSUMER]="worker"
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
  for key in "${!values[@]}"; do
    sed --in-place "/^$key=/d" "$file"
  done
  for key in $(printf '%s\n' "${!values[@]}" | sort); do
    printf '%s=%s\n' "$key" "${values[$key]}" >> "$file"
  done
  chown $app:$app "$file"
  chmod 600 "$file"
}

# Whether the install dir still holds a YesWiki 4.x (Doryphore) wiki served by PHP-FPM
is_doryphore() {
  [ ! -d "$install_dir/wiki" ] && { [ -f "$install_dir/wakka.config.php" ] || [ -f "$install_dir/wakka.php" ]; }
}

# Where the Doryphore program waits during the move, deleted once the wiki is on PostgreSQL
doryphore_dir() {
  echo "${install_dir%/}.doryphore"
}

# Whether the Doryphore wiki is the master of a farm, which this package does not serve
doryphore_is_farm() {
  [ -d "$install_dir/tools/ferme" ] && compgen -G "$install_dir/*/wakka.config.php" >/dev/null
}

# Moves a Doryphore wiki's own content into wiki/, where Ectoplasme sets its custom code aside on first run
doryphore_move() {
  local old entry
  old=$(doryphore_dir)
  if [ -e "$old" ]; then
    ynh_die "$old already exists, from an earlier attempt: look at it, move it away and retry"
  fi
  mv --no-target-directory "$install_dir" "$old"
  mkdir --parents "$install_dir/wiki"
  for entry in custom tools themes private; do
    if [ -e "$old/$entry" ]; then
      mv -- "$old/$entry" "$install_dir/wiki/$entry"
    fi
  done
  if [ -d "$old/files" ] && [ ! -L "$old/files" ]; then
    mv -- "$old/files" "$install_dir/wiki/files"
  fi
  mv -- "$old/wakka.config.php" "$install_dir/wiki/yeswiki.config.php"
}

# Points the binary's PHP at Debian's MariaDB socket, which the 4.x configuration reaches as localhost
doryphore_mysql_socket() {
  local ini_dir
  ini_dir=$(mktemp --directory)
  echo "pdo_mysql.default_socket=/run/mysqld/mysqld.sock" > "$ini_dir/mysql-socket.ini"
  chmod 755 "$ini_dir"
  chmod 644 "$ini_dir/mysql-socket.ini"
  export PHP_INI_SCAN_DIR=":$ini_dir"
}

# Gets rid of what PHP-FPM, the yunohost and importer extensions and the farm needed under 4.x
doryphore_cleanup() {
  ynh_safe_rm "$(doryphore_dir)"
  if [ -n "${php_version:-}" ]; then
    ynh_safe_rm "/etc/php/$php_version/fpm/pool.d/$app.conf"
    if systemctl list-unit-files "php${php_version}-fpm.service" >/dev/null 2>&1; then
      systemctl reload "php${php_version}-fpm" || true
    fi
    ynh_app_setting_delete --key=php_version
    ynh_app_setting_delete --key=php_upload_max_filesize
  fi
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

# Puts up the page nginx serves instead of the wiki while it is being upgraded
maintenance_on() {
  cp "$(dirname "${BASH_SOURCE[0]}")/../conf/maintenance.html" "/var/www/.$app-maintenance.html"
  chmod 644 "/var/www/.$app-maintenance.html"
}

# Takes the maintenance page down
maintenance_off() {
  rm --force "/var/www/.$app-maintenance.html"
}
