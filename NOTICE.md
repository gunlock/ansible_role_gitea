# Notice

This role is derived from [roles-ansible/ansible_role_gitea](https://github.com/roles-ansible/ansible_role_gitea),
which itself continues [thomas-maurice/ansible-role-gitea](https://github.com/thomas-maurice/ansible-role-gitea).

| | |
|---|---|
| Upstream repository | https://github.com/roles-ansible/ansible_role_gitea |
| Upstream version | `v3.6.3-8-g2a3159d` (8 commits after tag `v3.6.3`, branch `main`) |
| Upstream commit | `2a3159d1ebc586b61cca363b32b04b0f4e4f5565` (2026-11-19) |
| Copied on | 2026-11-27 |
| Licence | BSD 3-Clause, see [LICENSE](LICENSE) |

The original work is copyright (c) 2019 - today L3D <l3d@c3woc.de> and
copyright (c) 2019 - 2021 Thomas Maurice. The `LICENSE` file is retained unmodified.

This copy is maintained independently from that commit onwards. It is not affiliated with, endorsed by,
or supported by the original authors or contributors; changes made after the initial commit are recorded
in this repository's git history.

## Changes from upstream

Recorded in detail in this repository's git history. In summary:

- Removed Forgejo support, build-from-source, logo/footer/theme customisation and the role
  self-version check.
- Release verification uses a bundled key and `gpgv` in a root-only directory; a pinned version is required.
- Secrets moved out of `gitea.ini` into separate files; secret-handling tasks use `no_log`.
- Configuration is root-owned and read-only to the service; data directories are closed to other users.
- Safer defaults (loopback listeners, approval-required registration, no default database password,
  stronger password policy) and input validation.
- Stricter systemd sandbox, plus optional unit ordering and network peer restrictions.
- Added a Molecule test scenario.

## Files left out of the copy

Upstream repository tooling that does not affect the role's behaviour was not copied: `.github/`,
`.pre-commit-config.yaml`, `.secrets.baseline`, `.codespellignore` and the upstream `.gitignore`
(replaced by this repository's own).
