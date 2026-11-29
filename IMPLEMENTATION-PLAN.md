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
**tests**: `tests/node-exporter-vars.yml` (arch mapping, download urls,
running-version check against a real build_info line, per-host listen
address); `--syntax-check`; yamllint; `--check --diff` against one host, then
a real run (needs ssh agent + sudo, run by hand).
**status**: in progress. playbook, templates and var tests done and passing.
not yet run against a real host: from the claude session ssh to argon can't
use the agent key and sudo on krypton needs a password.

added hosts (2026-11-28): bert (linux amd64), krypton (macos arm64, launchd),
elmo (remote vm, exporter bound to 127.0.0.1).

target list (2026-11-29), from the `node` job's static_configs in prometheus on
argon (`http://argon.botwerks.net:9090/prometheus`):

| target | state | managed by |
| --- | --- | --- |
| argon, nitrox | up, aarch64, 1.8.2 | node-exporter.yml |
| bert | down, 9100 refused | node-exporter.yml |
| adsb-zenith | down, 9100 refused | node-exporter.yml |
| usi-gw.zenith | up, freebsd, 1.11.0 | opnsense os-node_exporter plugin |
| duluth-gw | up | openwrt prometheus-node-exporter-lua |

the `node_exporter` inventory group now lists its hosts explicitly to match
that list. krypton is in the group but not yet in the prometheus config.

found while testing: inventory host vars rank below play vars_files, so a
default `node_exporter_listen_address` in the vars file would have silently
exposed elmo on 9100. the vars file now reads it with `default('')` and a test
covers it.

## stage 2b: scrape path for elmo

**goal**: prometheus scrapes elmo's loopback-only exporter without opening 9100
to the internet, and the series keep `instance="elmo.botwerks.net:9100"`.
**success criteria**: `up{job="node",instance="elmo.botwerks.net:9100"} == 1`
in grafana; `nc -z elmo.botwerks.net 9100` from outside fails.
**tests**: the playbook's closed-port check; a prometheus query.
**status**: on hold (2026-11-29). elmo is out of the `node_exporter` group
until this is picked back up.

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

- 817ac2a ansible: add botwerks inventory layout, keep real inventory out of git
- 167e495 ansible: node_exporter from upstream releases for the whole fleet
