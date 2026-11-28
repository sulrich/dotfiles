# import botwerks-ansible into dotfiles

start time: 2026-11-28 14:58 CST
end time:

## overview

move the home network playbooks from `~/src/personal/botwerks-ansible` (last
touched 2024-09) into `ansible/` in this repo, one piece at a time. each piece
gets modernized on the way in (named plays, fqcn modules, quoted modes,
handlers, relative file paths, 0644 unit files) and obsolete bits are dropped.

this repo is public, so the real inventory stays out of git. a placeholder
`ansible/inventory/botwerks.example.yaml` is committed instead.

first priority is node_exporter. infra-check
(`~/src/personal/infra-check`) reads the prometheus `node` job through grafana
and expects every linux host on `<fqdn>:9100` with the default collectors
(filesystem, hwmon/thermal, boot time, os/uname info). it lists missing apt
pending-update / reboot-required metrics as a coverage gap.

state found on 2026-11-28:

- argon, nitrox: aarch64, node_exporter 1.8.2, answering on :9100
- upstream latest: v1.13.1 (2026-11-19), with `sha256sums.txt`
- heliox, hifi-pi, cmonster, oscar, fr24.zenith: no longer resolve
- bert: resolves, ssh host key mismatch

dropped from the old repo:

- `ubiquiti-bonjour.yml` and the `zenith_access_points` group (unifi has an
  mdns reflector now; the sed was also wrong, `-ir` sets a backup suffix)
- `fusion_*` and `zenith_local` inventory groups
- `pi-upgrade.yml` (merged into the apt playbook)

## stage 1: inventory scaffolding

**goal**: gitignored `ansible/inventory/botwerks.yaml` with current hosts, and
a committed `botwerks.example.yaml` showing the group layout.
**success criteria**: `git check-ignore` matches the real inventory;
`ansible-inventory --graph` works against both files.
**tests**: `ansible-inventory -i inventory/botwerks.example.yaml --graph`
**status**: complete

## stage 2: node_exporter from upstream releases

**goal**: `playbooks/node-exporter.yml` installs a pinned version from the
github release for each host's architecture, checksum verified, and runs it
from one systemd unit with the same flags everywhere.
**success criteria**: on a host, `/usr/local/bin/node_exporter` points at
`/opt/node_exporter/<version>/node_exporter`, the service is enabled, and the
controller can fetch `http://<fqdn>:9100/metrics` with the expected
`node_exporter_build_info` version. a rerun reports no changes.
**tests**: `tests/node-exporter-arch.yml` (arch mapping and download urls,
runs on localhost); `--syntax-check`; yamllint; `--check --diff` against one
host, then a real run (needs sudo, run by hand).
**status**: not started

## stage 3: textfile collector for apt and reboot state

**goal**: a systemd timer writes `node_apt_upgrades_pending` and
`node_reboot_required` into the textfile directory, closing the infra-check
coverage gap.
**success criteria**: the metrics show up in `/metrics` on argon and nitrox.
**tests**: run the script against a temp dir and check the output format.
**status**: not started

## stage 4: apt updates and avahi

**goal**: one `apt-upgrade.yml` (replaces `apt-updates.yml` and
`pi-upgrade.yml`) and a modernized `avahi.yml`.
**success criteria**: syntax-check and yamllint clean; `--check` against one
host.
**tests**: `--syntax-check`, yamllint
**status**: not started

## stage 5: remaining services (snmp/unbound exporters, gitea, rsyslog)

**goal**: bring over the remaining playbooks. exporters switch to upstream
releases like node_exporter; rsyslog becomes drop-ins in `/etc/rsyslog.d/`
rather than overwriting the distro `rsyslog.conf`.
**success criteria**: syntax-check and yamllint clean; `--check` against the
target host.
**tests**: `--syntax-check`, yamllint
**status**: not started

## stage 6: docs and retire the old repo

**goal**: `ansible/README.md` covers the botwerks playbooks; the old repo gets
a "moved" note.
**status**: not started

## commits
