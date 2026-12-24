# ansible automation

ansible automation for setting up and configuring hosts.

## inventory

the `inventory/` directory contains host definitions:

- `multipass.yaml` - defines multipass vm hosts for local development
- `botwerks.yaml` - the home network. this repo is public, so the real file is
  gitignored. `botwerks.example.yaml` shows the group layout; copy it and fill
  in the hosts.

## playbooks

the `playbooks/` directory contains the following automation:

### environment setup

- `setup-env-user-only.yml` - bootstraps a user environment without requiring
  root. installs:
  - dotfiles (from personal github)
  - go environment
  - python environment with uv package manager (uv, ruff, ty)
  - neovim (appimage + python venv)
  - rust toolchain (rustup)
  - node.js lts + npm
  - 1password cli (`op`)
  - github cli (`gh`)
  - claude code
  - ssh configuration
  - public keys

  each tool group is tagged so it can be installed/updated on its own without a
  full run. see [updating individual tools](#updating-individual-tools) below.

### server setup

- `server-acct-setup.yml` - sets up the baseline account configuration on a
  server:
  - checks out personal dotfiles
  - creates symlinks
  - installs uv package manager
  - copies public keys
  - checks out work dotfiles

### multipass vm setup

- `multipass-setup.yml` - configures multipass ubuntu vms:
  - installs containerlab
  - sets up dotfiles symlinks
  - installs uv package manager
  - copies public keys

### package management

- `package-management.yml` - installs/updates ubuntu/debian packages:
  - supports both "lite" and "standard" package lists
  - package lists defined in `vars/packages.yml` for reuse in other playbooks
  - lite: essential tools only (~15 packages)
  - standard: comprehensive development and system tools (~100+ packages)
  - updates apt cache and cleans up after installation

### home network (botwerks)

- `new-server.yml` - takes a fresh ubuntu 24.04/26.04 server to ready-to-use.
  it runs these in order, each with its own tag:

  | tag | playbook |
  | --- | --- |
  | `user` | `create-sulrich-user.yml` |
  | `locale` | `locale.yml` |
  | `packages` | `package-management.yml` |
  | `unattended_upgrades` | `unattended-upgrades.yml` |
  | `avahi` | `avahi.yml` |
  | `rsyslog` | `rsyslog-forward.yml` |
  | `node_exporter` | `node-exporter.yml` |
  | `userenv` | `setup-env-user-only.yml` |

  see [bringing up a new server](#bringing-up-a-new-server).
- `locale.yml` - generates `en_US.UTF-8` and makes it the system default on
  `botwerks_int` and `botwerks_ext` hosts
- `unattended-upgrades.yml` - turns on daily automatic security updates on
  `botwerks_int` and `botwerks_ext` hosts. it doesn't reboot them, watch
  `node_reboot_required` for that.
- `avahi.yml` - installs avahi on `botwerks_int` hosts and advertises ssh, so
  they resolve as `<hostname>.local`
- `rsyslog-forward.yml` - sends a copy of every syslog message from
  `botwerks_int` hosts to `snuffles.botwerks.net` over udp 514. it's a drop-in
  (`/etc/rsyslog.d/10-forward.conf`), local logs stay as ubuntu ships them.
  remote vms are left out: snuffles has a private address and udp syslog is
  cleartext.
- `node-exporter.yml` - installs prometheus node_exporter on every host in the
  `node_exporter` group (linux and macos):
  - pinned version in `vars/node_exporter.yml`, downloaded from the upstream
    github release for each host's os/arch and checked against the release's
    `sha256sums.txt`
  - unpacked to `/opt/node_exporter/<version>`, with
    `/usr/local/bin/node_exporter` pointing at the current one, so rolling back
    is setting the old version and rerunning
  - same flags everywhere: port 9100, textfile collector in
    `/var/lib/node_exporter/textfile`
  - systemd unit on linux, launchd daemon (`io.prometheus.node_exporter`) on
    macos
  - removes the distro `prometheus-node-exporter` package if it's there
  - on debian/ubuntu, an hourly timer (`node-apt-metrics.timer`) writes these
    to the textfile collector:
    - `node_apt_upgrades_pending` - packages `apt-get dist-upgrade` would
      install
    - `node_reboot_required` - 1 when `/run/reboot-required` exists
    - `node_apt_lists_updated_timestamp_seconds` - last successful
      `apt update`. the pending count is only as fresh as this. it's missing
      until the first update after `update-notifier-common` is installed
  - checks the host is serving the pinned version, and that `<fqdn>:9100`
    answers from the machine running ansible. hosts with
    `node_exporter_listen_address: 127.0.0.1` get the opposite check: 9100
    must be closed from outside.

  the prometheus `node` job (and infra-check, which reads it through grafana)
  expects every host as `<fqdn>:9100`.

## setup your venv

```bash
uv venv ~/.venvs/ansible
source ~/.venvs/ansible/bin/activate
uv pip install ansible passlib
```

## usage

run playbooks with:

```shell
ansible-playbook -i inventory/multipass.yaml playbooks/multipass-setup.yml
```

or for user-only setup (no sudo required):

to run against a single host without an inventory file (user-only setup):

```shell
ansible-playbook -i "hostname.example.com," playbooks/setup-env-user-only.yml
```

note the trailing comma after the hostname is required when specifying a single
host.

for package management:

```shell
# install standard package set (default)
ansible-playbook -i inventory/multipass.yaml playbooks/package-management.yml

# install lite package set only
ansible-playbook -i inventory/multipass.yaml playbooks/package-management.yml -e "lite_packages=true"

# run against a single host
ansible-playbook -i "hostname.example.com," playbooks/package-management.yml

# run against a single host with lite packages
ansible-playbook -i "hostname.example.com," playbooks/package-management.yml -e "lite_packages=true"
```

### bringing up a new server

1. add the host to `botwerks_int` and `node_exporter` in
   `inventory/botwerks.yaml` (a remote vm goes in `botwerks_ext` instead).
2. ssh to it once as `ubuntu` to accept the host key.
3. sign in to 1password (`op`), the user's public keys come from there.
4. run the playbook:

```shell
ansible-playbook -i inventory/botwerks.yaml playbooks/new-server.yml \
  --limit host.botwerks.net

# when the installer created some other account
ansible-playbook -i inventory/botwerks.yaml playbooks/new-server.yml \
  --limit host.botwerks.net -e bootstrap_user=NAME

# without the go/rust/node/neovim setup, which is the slow part
ansible-playbook -i inventory/botwerks.yaml playbooks/new-server.yml \
  --limit host.botwerks.net --skip-tags userenv
```

it won't run without `--limit`, and it's safe to rerun. add the host to the
prometheus `node` job as well, that config isn't managed here.

ubuntu 26.04 uses `sudo-rs`, and ansible-core 2.20 times out waiting for its
password prompt. passwordless sudo is fine. for hosts that ask for a password,
upgrade ansible in the venv (2.22.1 works) or add
`-e ansible_become_exe=sudo.ws` to use the classic sudo.

to add these to the hosts that are already running:

```shell
ansible-playbook -K -i inventory/botwerks.yaml playbooks/locale.yml
ansible-playbook -K -i inventory/botwerks.yaml playbooks/unattended-upgrades.yml
ansible-playbook -K -i inventory/botwerks.yaml playbooks/avahi.yml
ansible-playbook -K -i inventory/botwerks.yaml playbooks/rsyslog-forward.yml
```

syslog over udp gives no delivery confirmation, so check it by logging something
and looking for it on snuffles:

```shell
logger -t syslog-test "hello from $(hostname)"
```

for node_exporter (`-K` asks for the sudo password):

```shell
# dry run against one host
ansible-playbook -K -i inventory/botwerks.yaml playbooks/node-exporter.yml \
  --check --diff --limit argon.botwerks.net

# the whole fleet
ansible-playbook -K -i inventory/botwerks.yaml playbooks/node-exporter.yml
```

to upgrade, bump `node_exporter_version` in `vars/node_exporter.yml` and rerun.
the latest release is:

```shell
gh release view -R prometheus/node_exporter --json tagName -q .tagName
```

the tests run locally without touching any host or needing sudo:

```shell
ansible-playbook -i inventory/botwerks.example.yaml tests/node-exporter-vars.yml
ansible-playbook tests/node-exporter-reachability.yml
ansible-playbook tests/node-apt-metrics.yml
ansible-playbook tests/rsyslog-forward.yml
ansible-playbook -i inventory/botwerks.example.yaml tests/new-server-preflight.yml
```

the reachability check runs curl from the controller rather than ansible's
`uri`/`wait_for`. on krypton, python gets "no route to host" for some lan
hosts (bert) that curl and prometheus reach fine, most likely macos local
network privacy.

when we only want to run a playbook from a specific task onward, use the
`--start-at-task` flag.

```shell
ansible-playbook -i "sulrich-fml," playbooks/setup-env-user-only.yml \
  --start-at-task="check if cargo is already installed"
```

### updating individual tools

the tools installed by `setup-env-user-only.yml` are grouped by ansible tags, so
a single tool can be installed or updated without running the whole playbook.
each tag runs that tool's version check and its install/update logic, so it will
upgrade in place when a newer version is available.

available tags:

- `go`
- `nvim`
- `rust`
- `op`
- `gh`
- `node`
- `python`
- `claude`
- `lsp`

```shell
# update a single tool
ansible-playbook -i "hostname.example.com," playbooks/setup-env-user-only.yml \
  --tags go

# update several at once
ansible-playbook -i "hostname.example.com," playbooks/setup-env-user-only.yml \
  --tags nvim,rust,go

# list every available tag
ansible-playbook playbooks/setup-env-user-only.yml --list-tags
```

a full run (no `--tags`) still installs/updates everything as before.

notes:

- `python` covers the uv-managed toolchain: uv, python3, ruff, and ty.
- tags do not bootstrap runtime dependencies. `--tags lsp` installs `gopls`,
  which needs go already present, and `--tags nvim`'s python venv step needs
  `uv`. on an already bootstrapped host these exist; run a full setup first on a
  fresh host.
