# Ansible role

Installs and configures [Gitea](https://about.gitea.com) from the official release binary, with
defaults chosen for a private instance. It is an independently maintained, hardened derivative of
[roles-ansible/ansible_role_gitea](https://github.com/roles-ansible/ansible_role_gitea); see
[NOTICE.md](NOTICE.md) for provenance and a summary of what was changed.

Tested on Debian 12 and Ubuntu 24.04 with SQLite. The RedHat and SUSE variable files are kept from
upstream but are not tested here.

## What the role does differently from upstream

- **Verified install.** The release is checked against its SHA256 checksum and against the bundled
  Gitea release key (`7C9E68152594688862D62AF62D9AE806EC1592E2`) with `gpgv`, inside a directory only
  root can enter. No keyserver is contacted at run time.
- **Pinned version.** `gitea_version` must be an exact release. Downgrades are refused.
- **Secrets stay out of `gitea.ini` and out of Ansible output.** They live in separate files that the
  configuration refers to, and the tasks that handle them use `no_log`.
- **Closed by default.** Web and SSH listen on loopback, git over HTTP is off, new accounts need
  approval, and the role creates your administrator before the service first starts.
- **Read-only to the service.** `/etc/gitea` belongs to root; the systemd unit mounts everything except
  Gitea's data directory read-only.
- **Smaller.** Forgejo support, build-from-source and logo/footer/theme customisation were removed.

## Required variables

| variable                    | description                                                                                                     |
| --------------------------- | --------------------------------------------------------------------------------------------------------------- |
| `gitea_version`             | _(none, required)_                                                                                              | Exact release to install, e.g. `28.4.0`.                                                            |
| `gitea_allow_latest`        | `false`                                                                                                         | Accept `gitea_version: latest`.                                                                     |
| `gitea_root_url`            | `https://{{ gitea_fqdn }}/`                                                                                     | Root URL used to access your web app. Must be `https://` unless `gitea_allow_insecure_http` is set. |
| `gitea_allow_insecure_http` | `false`                                                                                                         | Allow a non-HTTPS root URL or a non-loopback plain-HTTP listener.                                   |
| `gitea_users`               | At least one entry with `admin: true` while registration is open (see [local gitea Users](#local-gitea-users)). |

## Example: private instance behind a VPN or reverse proxy

The role sets up Gitea only. Whatever provides the private network or terminates TLS (a VPN, a
reverse proxy) is configured separately.

```yaml
- name: Install gitea
  hosts: git
  become: true
  roles:
    - role: ansible_role_gitea
  vars:
    gitea_version: "28.4.0"
    gitea_fqdn: "git.example.internal"
    gitea_root_url: "https://git.example.internal/"

    # Git over SSH keys: listen on the private interface only, and start after
    # the service that brings that interface up.
    gitea_ssh_listen: "10.0.0.5"
    gitea_ssh_domain: "git.example.internal"
    gitea_systemd_after:
      - my-vpn.service

    gitea_users:
      - name: "alice"
        email: "alice@example.com"
        password: "{{ vault_gitea_admin_password }}" # keep this in Ansible Vault
        admin: true
```

Gitea's web interface stays on `127.0.0.1:3000`; put something that terminates HTTPS in front of it.
Clone URLs then look like `ssh://gitea@git.example.internal:2222/alice/repo.git`.

Optionally set `gitea_systemd_ip_allow` (for example `["localhost", "10.0.0.0/24"]`) so the service
can only exchange traffic with those peers. This also blocks outbound connections such as repository
mirrors, webhooks, mail and the breached-password check.

## Things to know

- **Initial passwords are visible briefly.** Gitea's command line accepts a new account's password
  only as an argument, so it appears in the host's process list while the account is created.
  `must_change_password` defaults to `true` so it is replaced at first login.
- **The release key expires on 2027-06-26.** If Gitea extends or replaces it, update
  `files/gitea-release-key.asc` (or point `gitea_gpg_key_file` at a new file) after checking the
  fingerprint against Gitea's documentation.
- **Approving accounts.** With `gitea_register_manual_confirm: true`, activate new accounts under
  Site Administration → Identity & Access → User Accounts.
- **Debugging.** Set `gitea_no_log: false` temporarily to see the output of secret and user tasks.

## Choosing between Gitea's built-in SSH and host SSH Server

Gitea has a built-in SSH server which is running on port 2222 (to not conflict with the host SSH server which usually running on port 22).
This one is used by default in this role and results in a SSH clone URL of `gitea@<fqdn>:2222:<user>/<repo>.git` because `gitea` is the default `RUN_AS` user.

Often enough, one wants to have a "clean" SSH URL like `git@<fqdn>:<user>/<repo>.git`.
This is possible by using the host SSH server with the following variable configuration:

```yaml
gitea_ssh_port: 22 # assuming the host SSH server is running on port 22
gitea_user: git # otherwise there will be permission issues
gitea_start_ssh: false # to not start the built-in SSH server
```

The above configuration works out of the box for new installations.
When migrating from a running instance with existing SSH keys from the built-in SSH server to the host SSH server, you need to make sure that the host SSH server is running and that the `gitea_user` has the necessary permissions to access the repository data and the keys (stored in `<gitea_home>/.ssh/`)

NB: To use `git@` as described above, `gitea_user` must be `git` and it does not suffice to set `gitea_ssh_user: git`.
See [this issue](https://github.com/go-gitea/gitea/issues/28563) for more information..

## Variables

Here is a deeper insight into the variables of this gitea role. For the exact function of some variables and the possibility to add more options we recommend a look at this [config cheat sheet](https://docs.gitea.com/administration/config-cheat-sheet).

### gitea version

`gitea_version` must name an exact release from the [gitea releases](https://github.com/go-gitea/gitea/releases).
`latest` is accepted only together with `gitea_allow_latest: true`; the release is signature-checked either way.

### gitea update

| variable name             | default value               | description                                                                                                            |
| ------------------------- | --------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `gitea_version`           | `latest`                    | Define either the exact release to install _(eg. `1.16.0`)_ or use `latest` _(default)_ to install the latest release. |
| `gitea_version_check`     | `true`                      | Check if installed version != `gitea_version` before initiating binary download                                        |
| `gitea_gpg_key_file`      | `gitea-release-key.asc`     | Armored public key that release signatures are verified against.                                                       |
| `gitea_backup_on_upgrade` | `false`                     | Optionally a backup can be created with every update of gitea.                                                         |
| `gitea_backup_location`   | `{{ gitea_home }}/backups/` | Where to store the gitea backup if one is created with this role.                                                      |
| `gitea_backup_scheduled`  | `false`                     | Set systemd service and timer units to do gitea backup.                                                                |
| `gitea_no_log`            | `true`                      | Hide secrets and passwords from Ansible output.                                                                        |

### gitea in the linux world

| variable name                        | default value          | description                                                                                               |
| ------------------------------------ | ---------------------- | --------------------------------------------------------------------------------------------------------- |
| `gitea_group`                        | `gitea`                | Primary UNIX group used by Gitea                                                                          |
| `gitea_groups`                       | null                   | Optionally a list of secondary UNIX groups used by Gitea                                                  |
| `gitea_home`                         | `/var/lib/gitea`       | Base directory to work                                                                                    |
| `gitea_user_home`                    | `{{ gitea_home }}`     | home of gitea user                                                                                        |
| `gitea_executable_path`              | `/usr/local/bin/gitea` | Path for gitea executable                                                                                 |
| `gitea_configuration_path`           | `/etc/gitea`           | Where to put the gitea.ini config                                                                         |
| `gitea_shell`                        | `/bin/false`           | UNIX shell used by gitea. Set it to `/bin/bash` if you don't use the gitea built-in ssh server.           |
| `gitea_systemd_cap_net_bind_service` | `false`                | Adds `AmbientCapabilities=CAP_NET_BIND_SERVICE` to systemd service file                                   |
| `gitea_systemd_hardening_enable`     | `true`                 | Apply the systemd sandbox settings.                                                                       |
| `gitea_systemd_after`                | `[]`                   | Units the service starts after and pulls in, e.g. the unit that brings up a VPN interface.                |
| `gitea_systemd_ip_allow`             | `[]`                   | When set, the only peers the service may exchange network traffic with (systemd `IPAddressAllow` syntax). |

### Overall ([DEFAULT](https://docs.gitea.com/administration/config-cheat-sheet#overall-default))

| variable name    | default value | description                                                                                                                   |
| ---------------- | ------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `gitea_app_name` | `Gitea`       | Displayed application name                                                                                                    |
| `gitea_user`     | `gitea `      | UNIX user used by Gitea                                                                                                       |
| `gitea_run_mode` | `prod`        | Application run mode, affects performance and debugging. Either “dev”, “prod” or “test”.                                      |
| `gitea_fqdn`     | `localhost`   | Base FQDN for the installation, used as default for other variables. Set it to the FQDN where you can reach your gitea server |

### Repository ([repository](https://docs.gitea.com/administration/config-cheat-sheet#repository-repository))

| variable name                   | default value            | description                                                                                                 |
| ------------------------------- | ------------------------ | ----------------------------------------------------------------------------------------------------------- |
| `gitea_default_branch`          | `main`                   | Default branch name of all repositories.                                                                    |
| `gitea_default_private`         | `last`                   | Default private when creating a new repository. [`last`, `private`, `public`]                               |
| `gitea_default_repo_units`      | _(see defaults)_         | Comma separated list of default repo units. See official docs for more                                      |
| `gitea_disabled_repo_units`     |                          | Comma separated list of globally disabled repo units.                                                       |
| `gitea_disable_http_git`        | `true`                   | Disable git over HTTP(S). Set to `false` for token-based HTTPS access or LFS.                               |
| `gitea_disable_stars`           | `false`                  | Disable stars feature.                                                                                      |
| `gitea_enable_push_create_org`  | `false`                  | Allow users to push local repositories to Gitea and have them automatically created for an org.             |
| `gitea_enable_push_create_user` | `false`                  | Allow users to push local repositories to Gitea and have them automatically created for an user.            |
| `gitea_force_private`           | `false`                  | Force every new repository to be private.                                                                   |
| `gitea_user_repo_limit`         | `-1`                     | Limit how many repos a user can have _(`-1` for unlimited)_                                                 |
| `gitea_repository_root`         | `{{ gitea_home }}/repos` | Root path for storing all repository data. It must be an absolute path.                                     |
| `gitea_repository_extra_config` |                          | you can use this variable to pass additional config parameters in the `[repository]` section of the config. |

### Repository - Upload ([repository.upload](https://docs.gitea.io/en-us/administration/config-cheat-sheet#repository---upload-repositoryupload))

| variable name                          | default value | description                                                                                                        |
| -------------------------------------- | ------------- | ------------------------------------------------------------------------------------------------------------------ |
| `gitea_repository_upload_enabled`      | `true`        | Whether repository file uploads are enabled                                                                        |
| `gitea_repository_upload_max_size`     | `4`           | Max size of each file in megabytes.                                                                                |
| `gitea_repository_upload_extra_config` |               | you can use this variable to pass additional config parameters in the `[repository.upload]` section of the config. |

### Repository - Signing ([repository.signing](https://docs.gitea.com/administration/config-cheat-sheet#repository---signing-repositorysigning))

| variable name                            | default value    | description                                                                                                         |
| ---------------------------------------- | ---------------- | ------------------------------------------------------------------------------------------------------------------- |
| `gitea_enable_repo_signing_options`      | `false`          | Allow to configure repo signing options                                                                             |
| `gitea_repo_signing_key`                 | `default`        | Key to sign with.                                                                                                   |
| `gitea_repo_signing_name`                |                  | if a KEYID is provided as the `gitea_repo_signing_key`, use these as the Name and Email address of the signer.      |
| `gitea_repo_signing_email`               |                  | if a KEYID is provided as the `gitea_repo_signing_key`, use these as the Name and Email address of the signer.      |
| `gitea_repo_initial_commit`              | `always`         | Sign initial commit.                                                                                                |
| `gitea_repo_default_trust_model`         | `collaborator`   | The default trust model used for verifying commits.                                                                 |
| `gitea_repo_wiki`                        | `never`          | Sign commits to wiki.                                                                                               |
| `gitea_repo_crud_actions`                | _(see defaults)_ | Sign CRUD actions.                                                                                                  |
| `gitea_repo_merges`                      | _(see defaults)_ | Sign merges.                                                                                                        |
| `gitea_enable_repo_signing_extra_config` |                  | you can use this variable to pass additional config parameters in the `[repository.signing]` section of the config. |

### CORS ([cors](https://docs.gitea.com/administration/config-cheat-sheet#cors-cors))

| variable name                  | default value             | description                                                                                           |
| ------------------------------ | ------------------------- | ----------------------------------------------------------------------------------------------------- |
| `gitea_enable_cors`            | `false`                   | enable cors headers (disabled by default)                                                             |
| `gitea_cors_scheme`            | `http`                    | scheme of allowed requests                                                                            |
| `gitea_cors_allow_domain`      | `*`                       | list of requesting domains that are allowed                                                           |
| `gitea_cors_allow_subdomain`   | `false`                   | allow subdomains of headers listed above to request                                                   |
| `gitea_cors_methods`           | _(see defaults)_          | list of methods allowed to request                                                                    |
| `gitea_cors_max_age`           | `10m`                     | max time to cache response                                                                            |
| `gitea_cors_allow_credentials` | `false`                   | allow request with credentials                                                                        |
| `gitea_cors_headers`           | `Content-Type,User-Agent` | additional headers that are permitted in requests                                                     |
| `gitea_cors_x_frame_options`   | `SAMEORIGIN`              | Set the `X-Frame-Options` header value.                                                               |
| `gitea_cors_extra_config`      |                           | you can use this variable to pass additional config parameters in the `[cors]` section of the config. |

### UI ([ui](https://docs.gitea.com/administration/config-cheat-sheet#ui-ui))

| variable name           | default value                       | description                                                                                         |
| ----------------------- | ----------------------------------- | --------------------------------------------------------------------------------------------------- |
| `gitea_show_user_email` | `false`                             | Do you want to display email addresses ? (true/false)                                               |
| `gitea_theme_default`   | `gitea-auto`                        | Default theme                                                                                       |
| `gitea_themes`          | `gitea-auto,gitea-light,gitea-dark` | List of enabled themes                                                                              |
| `gitea_ui_extra_config` |                                     | you can use this variable to pass additional config parameters in the `[ui]` section of the config. |

### UI - Meta ([ui.meta](https://docs.gitea.com/administration/config-cheat-sheet#ui---metadata-uimeta))

| variable name                | default value    | description                                                                                              |
| ---------------------------- | ---------------- | -------------------------------------------------------------------------------------------------------- |
| `gitea_ui_author`            | _(see defaults)_ | Author meta tag of the homepage.                                                                         |
| `gitea_ui_description`       | _(see defaults)_ | Description meta tag of the homepage.                                                                    |
| `gitea_ui_keywords`          | _(see defaults)_ | Keywords meta tag of the homepage                                                                        |
| `gitea_ui_meta_extra_config` |                  | you can use this variable to pass additional config parameters in the `[ui.meta]` section of the config. |

### Server ([server](https://docs.gitea.com/administration/config-cheat-sheet#server-server))

| variable name                    | default value                           | description                                                                                                                             |
| -------------------------------- | --------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| `gitea_protocol`                 | `http`                                  | Listening protocol [http, https, fcgi, unix, fcgi+unix]                                                                                 |
| `gitea_http_domain`              | `{{ gitea_fqdn }}` which is `localhost` | Domain name of this server.                                                                                                             |
| `gitea_root_url`                 | `http://{{ gitea_fqdn }}:3000`          | Root URL used to access your web app (full URL)                                                                                         |
| `gitea_http_listen`              | `127.0.0.1`                             | HTTP listen address                                                                                                                     |
| `gitea_http_port`                | `3000`                                  | Bind port _(redirect from `80` will be activated if value is `443`)_                                                                    |
| `gitea_start_ssh`                | `true`                                  | When enabled, use the built-in SSH server.                                                                                              |
| `gitea_ssh_domain`               | `{{ gitea_fqdn }} `                     | Domain name of this server, used for displayed clone URL                                                                                |
| `gitea_ssh_port`                 | `2222`                                  | SSH port displayed in clone URL.                                                                                                        |
| `gitea_ssh_listen`               | `127.0.0.1`                             | Listen address for the built-in SSH server.                                                                                             |
| `gitea_ssh_server_ciphers`       | _(see defaults)_                        | Ciphers offered by the built-in SSH server.                                                                                             |
| `gitea_ssh_server_key_exchanges` | _(see defaults)_                        | Key exchanges offered by the built-in SSH server.                                                                                       |
| `gitea_ssh_server_macs`          | _(see defaults)_                        | MACs offered by the built-in SSH server.                                                                                                |
| `gitea_offline_mode`             | `true`                                  | Disables use of CDN for static files and Gravatar for profile pictures. (true/false)                                                    |
| `gitea_landing_page`             | `home`                                  | Landing page for unauthenticated users                                                                                                  |
| `gitea_lfs_server_enabled`       | `false`                                 | Enable GIT-LFS Support _(git large file storage: [git-lfs](https://git-lfs.github.com/))_.                                              |
| `gitea_lfs_jwt_secret`           |                                         | LFS authentication secret. Can be generated with `gitea generate secret JWT_SECRET`. Will be autogenerated if not defined               |
| `gitea_redirect_other_port`      | `false`                                 | If true and `gitea_protocol` is https, allows redirecting http requests on `gitea_port_to_redirect` to the https port Gitea listens on. |
| `gitea_port_to_redirect`         | `80`                                    | Port for the http redirection service to listen on, if enabled                                                                          |
| `gitea_enable_tls_certs`         | `false`                                 | Write TLS Cert and Key Path to config file                                                                                              |
| `gitea_tls_cert_file`            | `https/cert.pem`                        | Cert file path used for HTTPS.                                                                                                          |
| `gitea_tls_key_file`             | `https/key.pem`                         | Key file path used for HTTPS.                                                                                                           |
| `gitea_enable_acme`              | `false`                                 | Flag to enable automatic certificate management via an ACME capable CA Server. _(default is letsencrypt)_                               |
| `gitea_acme_url`                 |                                         | The CA’s ACME directory URL                                                                                                             |
| `gitea_acme_accepttos`           | `false`                                 | This is an explicit check that you accept the terms of service of the ACME provider.                                                    |
| `gitea_acme_directory`           | `https`                                 | Directory that the certificate manager will use to cache information such as certs and private keys.                                    |
| `gitea_acme_email`               |                                         | Email used for the ACME registration                                                                                                    |
| `gitea_acme_ca_root`             |                                         | The CA’s root certificate. If left empty, it defaults to using the system’s trust chain.                                                |
| `gitea_server_extra_config`      |                                         | you can use this variable to pass additional config parameters in the `[server]` section of the config.                                 |

### Database ([database](https://docs.gitea.com/administration/config-cheat-sheet#database-database))

| variable name                 | default value                       | description                                                                                               |
| ----------------------------- | ----------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `gitea_db_type`               | `sqlite3`                           | The database type in use `[mysql, postgres, mssql, sqlite3]`.                                             |
| `gitea_db_host`               | `127.0.0.1:3306`                    | Database host and port, or absolute path of a unix socket. Not used with sqlite3.                         |
| `gitea_db_name`               | `gitea`                             | Database name. Not used with sqlite3.                                                                     |
| `gitea_db_user`               | `gitea`                             | Database username                                                                                         |
| `gitea_db_password`           | _(empty)_                           | Database password. Required unless the type is sqlite3.                                                   |
| `gitea_db_ssl`                | `true` (mysql) / `require` (others) | TLS mode for the database connection.                                                                     |
| `gitea_db_path`               | `{{ gitea_home }}/data/gitea.db`    | DB path, if you use `sqlite3`.                                                                            |
| `gitea_db_log_sql`            | `false`                             | Log the executed SQL.                                                                                     |
| `gitea_database_extra_config` |                                     | you can use this variable to pass additional config parameters in the `[database]` section of the config. |

### Indexer ([indexer](https://docs.gitea.com/administration/config-cheat-sheet#indexer-indexer))

| variable name                            | default value | description                                                                                                          |
| ---------------------------------------- | ------------- | -------------------------------------------------------------------------------------------------------------------- |
| `gitea_repo_indexer_enabled`             | `false`       | Enables code search _(uses a lot of disk space, about 6 times more than the repository size)._                       |
| `gitea_repo_indexer_include`             |               | Glob patterns to include in the index _(comma-separated list)_. An empty list means include all files.               |
| `gitea_repo_indexer_exclude`             |               | Glob patterns to exclude from the index (comma-separated list).                                                      |
| `gitea_repo_exclude_vendored`            | `true`        | Exclude vendored files from index.                                                                                   |
| `gitea_repo_indexer_max_file_size`       | `1048576`     | Maximum size in bytes of files to be indexed.                                                                        |
| `gitea_indexer_extra_config`             |               | you can use this variable to pass additional config parameters in the `[indexer]` section of the config.             |
| `gitea_issue_indexer_type`               | `bleve`       | Code search engine type, could be bleve or elasticsearch                                                             |
| `gitea_issue_indexer_conn_str`           |               | Issue indexer connection string, available when gitea_issue_indexer_type is elasticsearch                            |
| `gitea_queue_issue_indexer_extra_config` |               | you can use this variable to pass additional config parameters in the `[queue.issue_indexer]` section of the config. |

### Security ([security](https://docs.gitea.com/administration/config-cheat-sheet#security-security))

| variable name                 | default value       | description                                                                                                               |
| ----------------------------- | ------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| `gitea_secret_key`            |                     | Global secret key. Will be autogenerated if not defined. Should be unique.                                                |
| `gitea_disable_git_hooks`     | `true`              | Set to false to enable users with git hook privilege to create custom git hooks. Can be dangerous.                        |
| `gitea_disable_webhooks`      | `false`             | Set to true to disable webhooks feature.                                                                                  |
| `gitea_internal_token`        |                     | Internal API token. Will be autogenerated if not defined. Should be unique.                                               |
| `gitea_password_check_pwn`    | `true`              | Check [HaveIBeenPwned](https://haveibeenpwned.com/Passwords) to see if a password has been exposed. Needs outbound HTTPS. |
| `gitea_min_password_length`   | `12`                | Minimum password length.                                                                                                  |
| `gitea_password_complexity`   | `lower,upper,digit` | Required character classes.                                                                                               |
| `gitea_security_extra_config` |                     | you can use this variable to pass additional config parameters in the `[security]` section of the config.                 |

### Service ([service](https://docs.gitea.com/administration/config-cheat-sheet#service-service))

| variable name                             | default value | description                                                                                                                   |
| ----------------------------------------- | ------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `gitea_disable_registration`              | `false`       | Do you want to disable user registration? (true/false)                                                                        |
| `gitea_register_email_confirm`            | `false`       | Enable this to ask for mail confirmation of registration. Requires `gitea_mailer_enabled` to be enabled.                      |
| `gitea_require_signin`                    | `true`        | Do you require a signin to see repo's (even public ones)? (true/false)                                                        |
| `gitea_default_keep_mail_private`         | `true`        | By default set users to keep their email address privat                                                                       |
| `gitea_enable_captcha`                    | `true`        | Do you want to enable captcha's ? (true/false)                                                                                |
| `gitea_show_registration_button`          | `true`        | Here you can hide the registration button. This will not disable registration! (true/false)                                   |
| `gitea_only_allow_external_registration`  | `false`       | Set to true to force registration only using third-party services (true/false)                                                |
| `gitea_enable_notify_mail`                | `false`       | Enable this to send e-mail to watchers of a repository when something happens, like creating issues (true/false)              |
| `gitea_auto_watch_new_repos`              | `true`        | Enable this to let all organisation users watch new repos when they are created (true/false)                                  |
| `gitea_auto_watch_on_changes`             | `true`        | Enable this to make users watch a repository after their first commit to it (true/false)                                      |
| `gitea_register_manual_confirm`           | `true`        | New registrations need approval by an administrator. Requires `gitea_register_email_confirm` to be false.                     |
| `gitea_default_allow_create_organization` | `false`       | Allow new users to create organizations by default (true/false)                                                               |
| `gitea_email_domain_allowlist`            |               | If non-empty, comma separated list of domain names that can only be used to register on this instance, wildcard is supported. |
| `gitea_default_user_visibility`           | `public`      | Set default visibility mode for users, either "public", "limited" or "private".                                               |
| `gitea_default_org_visibility`            | `public`      | Set default visibility mode for organisations, either "public", "limited" or "private".                                       |
| `gitea_allow_only_internal_registration`  | `false`       | Set to true to force registration only via Gitea.                                                                             |
| `gitea_allow_only_external_registration`  | `false`       | Set to true to force registration only using third-party services.                                                            |
| `gitea_show_milestones_dashboard_page`    | `true`        | Enable this to show the milestones dashboard page - a view of all the user's milestones                                       |
| `gitea_default_user_is_restricted`        | `false`       | Give new users restricted permissions by default (true/false)                                                                 |
| `gitea_service_extra_config`              |               | you can use this variable to pass additional config parameters in the `[service]` section of the config.                      |

### Mailer ([mailer](https://docs.gitea.com/administration/config-cheat-sheet#mailer-mailer))

| variable name                          | default value                     | description                                                                                                                                        |
| -------------------------------------- | --------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| `gitea_mailer_enabled`                 | `false`                           | Whether to enable the mailer.                                                                                                                      |
| `gitea_mailer_protocol`                | `dummy`                           | Mail server protocol. One of “smtp”, “smtps”, “smtp+starttls”, “smtp+unix”, “sendmail”, “dummy”.                                                   |
| `gitea_mailer_smtp_addr`               |                                   | Mail server address. e.g. smtp.gmail.com. For smtp+unix, this should be a path to a unix socket instead.                                           |
| `gitea_mailer_smtp_port`               |                                   | Mail server port                                                                                                                                   |
| `gitea_mailer_use_client_cert`         | `false`                           | Use client certificate for TLS/SSL.                                                                                                                |
| `gitea_mailer_client_cert_file`        |                                   | Client certificate file.                                                                                                                           |
| `gitea_mailer_client_key_file`         |                                   | Client key file.                                                                                                                                   |
| `gitea_mailer_force_trust_server_cert` | `false`                           | completely ignores server certificate validation errors. This option is unsafe. Consider adding the certificate to the system trust store instead. |
| `gitea_mailer_user`                    |                                   | Username of mailing user (usually the sender’s e-mail address).                                                                                    |
| `gitea_mailer_password `               |                                   | Password of mailing user. Use `your password` for quoting if you use special characters in the password.                                           |
| `gitea_mailer_enable_helo`             | `true`                            | Enable HELO operation.                                                                                                                             |
| `gitea_mailer_from`                    | `noreply@{{ gitea_http_domain }}` | Mail from address, RFC 5322.                                                                                                                       |
| `gitea_subject_prefix`                 |                                   | Prefix to be placed before e-mail subject lines.                                                                                                   |
| `gitea_mailer_send_as_plaintext`       | `false`                           | Send mails only in plain text, without HTML alternative.                                                                                           |
| `gitea_mailer_extra_config`            |                                   | you can use this variable to pass additional config parameters in the `[mailer]` section of the config.                                            |

### Session ([session](https://docs.gitea.com/administration/config-cheat-sheet#session-session))

| variable name                   | default value                    | description                                                                                              |
| ------------------------------- | -------------------------------- | -------------------------------------------------------------------------------------------------------- |
| `gitea_session_provider`        | `file`                           | Session engine provider                                                                                  |
| `gitea_session_provider_config` | `{{ gitea_home }}/data/sessions` | Provider configuration (path for the file provider).                                                     |
| `gitea_session_cookie_secure`   | `true`                           | Send the session cookie over HTTPS only.                                                                 |
| `gitea_session_extra_config`    |                                  | you can use this variable to pass additional config parameters in the `[session]` section of the config. |

### Picture ([picture](https://docs.gitea.com/administration/config-cheat-sheet#picture-picture))

| variable name                | default value | description                                                                                              |
| ---------------------------- | ------------- | -------------------------------------------------------------------------------------------------------- |
| `gitea_picture_extra_config` |               | you can use this variable to pass additional config parameters in the `[picture]` section of the config. |

### Issue and pull request attachments ([attachment](https://docs.gitea.com/administration/config-cheat-sheet#issue-and-pull-request-attachments-attachment))

| variable name                   | default value | description                                                                                                                                                                         |
| ------------------------------- | ------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `attachment_enabled`            | `true`        | Whether issue and pull request attachments are enabled.                                                                                                                             |
| `gitea_attachment_types`        | see Docs      | Comma-separated list of allowed file extensions (`.zip,.txt`), mime types (`text/plain`) or wildcard type (`image/*`, `audio/*`, `video/*`). Empty value or `*/*` allows all types. |
| `gitea_attachment_max_size`     | `4`           | Maximum size (MB).                                                                                                                                                                  |
| `gitea_attachment_extra_config` |               | you can use this variable to pass additional config parameters in the `[attachment]` section of the config.                                                                         |

### Log ([log](https://docs.gitea.com/administration/config-cheat-sheet#log-log))

| variable name            | default value | description                                                                                          |
| ------------------------ | ------------- | ---------------------------------------------------------------------------------------------------- |
| `gitea_log_systemd`      | `false`       | Disable logging into `file`, use systemd-journald                                                    |
| `gitea_log_level`        | `Warn`        | General log level. `[Trace, Debug, Info, Warn, Error, Critical, Fatal, None]`                        |
| `gitea_log_extra_config` |               | you can use this variable to pass additional config parameters in the `[log]` section of the config. |

### Metrics ([metrics](https://docs.gitea.com/administration/config-cheat-sheet#metrics-metrics))

| variable name                | default value | description                                                                                              |
| ---------------------------- | ------------- | -------------------------------------------------------------------------------------------------------- |
| `gitea_metrics_enabled`      | `false`       | Enable the metrics endpoint                                                                              |
| `gitea_metrics_token`        |               | Bearer token for the Prometheus scrape job                                                               |
| `gitea_metrics_extra_config` |               | you can use this variable to pass additional config parameters in the `[metrics]` section of the config. |

### OAuth2 ([oauth2](https://docs.gitea.com/administration/config-cheat-sheet#oauth2-oauth2))

| variable name               | default value | description                                                                                                        |
| --------------------------- | ------------- | ------------------------------------------------------------------------------------------------------------------ |
| `gitea_oauth2_enabled`      | `true`        | Enable the Oauth2 provider (true/false)                                                                            |
| `gitea_oauth2_jwt_secret`   |               | Oauth2 JWT secret. Can be generated with `gitea generate secret JWT_SECRET`. Will be autogenerated if not defined. |
| `gitea_oauth2_extra_config` |               | you can use this variable to pass additional config parameters in the `[oauth2]` section of the config.            |

### Federation ([federation](https://docs.gitea.com/administration/config-cheat-sheet#federation-federation))

| variable name                       | default value | description                                                                                                 |
| ----------------------------------- | ------------- | ----------------------------------------------------------------------------------------------------------- |
| `gitea_federation_enabled`          | `false`       | Enable/Disable federation capabilities                                                                      |
| `gitea_federation_share_user_stats` | `false`       | Enable/Disable user statistics for nodeinfo if federation is enabled                                        |
| `gitea_federation_extra_config`     |               | you can use this variable to pass additional config parameters in the `[federation]` section of the config. |

### Packages ([packages](https://docs.gitea.com/administration/config-cheat-sheet#packages-packages))

| variable name                 | default value | description                                                                                               |
| ----------------------------- | ------------- | --------------------------------------------------------------------------------------------------------- |
| `gitea_packages_enabled`      | `true`        | Enable/Disable package registry capabilities                                                              |
| `gitea_packages_extra_config` |               | you can use this variable to pass additional config parameters in the `[packages]` section of the config. |

### LFS ([lfs](https://docs.gitea.com/administration/config-cheat-sheet#lfs-lfs))

| variable name            | default value               | description                                                                                            |
| ------------------------ | --------------------------- | ------------------------------------------------------------------------------------------------------ |
| `gitea_lfs_storage_type` | `local`                     | Storage type for lfs                                                                                   |
| `gitea_lfs_serve_direct` | `false`                     | Allows the storage driver to redirect to authenticated URLs to serve files directly. _(only Minio/S3)_ |
| `gitea_lfs_content_path` | `{{ gitea_home }}/data/lfs` | Where to store LFS files                                                                               |
| `gitea_lfs_extra_config` |                             | you can use this variable to pass additional config parameters in the `[lfs]` section of the config.   |

### Actions ([actions](https://docs.gitea.com/administration/config-cheat-sheet#actions-actions))

| variable name                       | default value | description                                                                                                                                                |
| ----------------------------------- | ------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `gitea_actions_enabled`             | `false`       | Enable/Disable actions capabilities globally. You may want to add `repo.actions` to `gitea_default_repo_units` to enable actions on all new repositories   |
| `gitea_actions_default_actions_url` | `github`      | Default address to get action plugins, e.g. the default value means downloading from `https://github.com/actions/checkout` for `uses: actions/checkout@v3` |
| `gitea_actions_extra_config`        |               | you can use this variable to pass additional config parameters in the `[actions]` section of the config.                                                   |

### Other ([other](https://docs.gitea.com/administration/config-cheat-sheet#other-other))

| variable name                                | default value | description                                          |
| -------------------------------------------- | ------------- | ---------------------------------------------------- |
| `gitea_other_show_footer_version`            | `false`       | Show Gitea and Go version information in the footer. |
| `gitea_other_show_footer_template_load_time` | `true`        | Show time of template execution in the footer.       |
| `gitea_other_enable_sitemap`                 | `true`        | Generate sitemap.                                    |
| `gitea_other_enable_feed`                    | `true`        | Enable/Disable RSS/Atom feed.                        |

### additional gitea config

| variable name        | default value | description                                                                                                                                        |
| -------------------- | ------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| `gitea_extra_config` |               | Additional gitea configuration. Have a look at the [config-cheat-sheet](https://docs.gitea.com/administration/config-cheat-sheet) before using it! |

### Fail2Ban configuration

If enabled, this will deploy a fail2ban filter and jail config for Gitea as described in the [Gitea Documentation](https://docs.gitea.io/en-us/fail2ban-setup/).

As this will only deploy config files, fail2ban already has to be installed or otherwise the role will fail.

| variable name                  | default value       | description                                  |
| ------------------------------ | ------------------- | -------------------------------------------- |
| `gitea_fail2ban_enabled`       | `false`             | Whether to deploy the fail2ban config or not |
| `gitea_fail2ban_jail_maxretry` | `10`                | fail2ban jail `maxretry` setting.            |
| `gitea_fail2ban_jail_findtime` | `3600`              | fail2ban jail `findtime` setting.            |
| `gitea_fail2ban_jail_bantime`  | `900`               | fail2ban jail `bantime` setting.             |
| `gitea_fail2ban_jail_action`   | `iptables-allports` | fail2ban jail `action` setting.              |

### local gitea Users

Accounts are created with the Gitea command line before the service is first started. While
registration is open, the role fails unless an administrator exists afterwards.

| variable      | option                 | description                                             |
| ------------- | ---------------------- | ------------------------------------------------------- |
| `gitea_users` |                        | list of accounts to create or remove                    |
|               | `name`                 | username                                                |
|               | `password`             | user for local git user                                 |
|               | `email`                | email for local git user                                |
|               | `admin`                | give user admin permissions                             |
|               | `must_change_password` | force a password change at first login (default `true`) |
|               | `state`                | set to `absent` to delete user                          |

## Requirements

Only `ansible.builtin` modules are used. The target needs `git`, `gnupg`, `gpgv` and `xz-utils`, which the
role installs.

## Development

```
python3 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt
. molecule/env.sh
yamllint . && ansible-lint && molecule test
```

The Molecule scenario needs Docker and runs the role in Debian 12 and Ubuntu 24.04 containers.

## History of this role

this ansible role was originally developed on [github.com/thomas-maurice/ansible-role-gitea](https://github.com/thomas-maurice/ansible-role-gitea.git). Since the role there has some problems like default values for the location of the gitea repositories and the merging of pull requests usually takes several months, a fork of the role was created that offers the same. Only tidier and with the claim to react faster to issues and pull requests. It is now Part of the [l3d.git](https://galaxy.ansible.com/l3d/git) Collection too.
