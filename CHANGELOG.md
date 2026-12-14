<!--
  ~ SPDX-FileCopyrightText: SUSE LLC
  ~ SPDX-License-Identifier: GPL-3.0-or-later
-->
# Changelog

## 3.2.1 - 2026-12-14

### What's Changed

#### Features

* Collect the other component logs, pod descriptions and events (#57) @trentobot, @nelsonkopliku

#### Bug Fixes

* Find kubectl and helm in /usr/local/bin under sudo (#66) @trentobot, @nelsonkopliku
* Read the database, vhost and port names from the Trento configuration (#62) @trentobot, @nelsonkopliku
* Use the trento-server release and name the variables when it is not found (#64) @trentobot, @nelsonkopliku
* Collect the manifest with the Go and the Python yq and mask its secrets (#61) @trentobot, @nelsonkopliku
* Default the namespace to trento (#63) @trentobot, @nelsonkopliku
* Keep every section in the trento-support output file (#60) @trentobot, @nelsonkopliku
* Run the plug-in alone with the supportconfig helpers (#59) @trentobot, @nelsonkopliku
* Read the PostgreSQL journal from the postgresql unit (#65) @trentobot, @nelsonkopliku
* Detect Kubernetes hosts by the helm and kubectl commands (#58) @trentobot, @nelsonkopliku

#### Dependencies

* Bump the common-workflows group with 4 updates (#56) @trentobot, [@dependabot[bot]](https://github.com/apps/dependabot)

**Full Changelog**: https://github.com/trento-project/support/compare/3.2.0...3.2.1

## 3.2.0 - 2026-10-20

### What's Changed

* Relicense under GPL-3.0-or-later (#40) @nelsonkopliku
* Update license in spec file (#28) @skrech

#### Maintenance

* Use automerge reusable workflow (#36) @antgamdia
* Enable backport action (#33) @skrech

#### Dependencies

<details>
<summary>8 changes</summary>
* Bump the common-workflows group with 4 updates (#39) [@dependabot[bot]](https://github.com/apps/dependabot)
* Bump endorama/asdf-parse-tool-versions from 1.6.0 to 1.7.0 (#38) [@dependabot[bot]](https://github.com/apps/dependabot)
* Bump the common-workflows group with 3 updates (#37) [@dependabot[bot]](https://github.com/apps/dependabot)
* Bump apache/skywalking-eyes/header from 0.8.0 to 0.9.0 (#35) [@dependabot[bot]](https://github.com/apps/dependabot)
* Bump the common-workflows group with 2 updates (#34) [@dependabot[bot]](https://github.com/apps/dependabot)
* Bump actions/checkout from 5.0.1 to 7.0.1 (#32) [@dependabot[bot]](https://github.com/apps/dependabot)
* Bump endorama/asdf-parse-tool-versions from 1.3.4 to 1.6.0 (#30) [@dependabot[bot]](https://github.com/apps/dependabot)
* Bump the common-workflows group across 1 directory with 2 updates (#26) [@dependabot[bot]](https://github.com/apps/dependabot)
</details>
**Full Changelog**: https://github.com/trento-project/support/compare/3.1.0...3.2.0
## 3.1.0 - 2026-05-19

### What's Changed

* Release Trigger 3.1.0 (#27) @skrech
* [TRNT-4358] Add license headers (#25) @antgamdia
* [TRNT-4358] Update LICENSE to match Apache-2.0 verbatim text (#24) @antgamdia
* Extract db usage stats (#23) @balanza
* Exclude common workflows from dependabot cooldown (#22) @skrech
* New CI (#21) @skrech
* [TRNT-4330] Add Dependabot configuration (#16) @antgamdia
* [TRNT-4317] Pin GHA to SHA instead of tags (#15) @antgamdia
* Collect scenario dump (#14) @Thr3d

**Full Changelog**: https://github.com/trento-project/support/compare/3.0.0...3.1.0

## 3.0.0 - 2025-11-27

### What's Changed

* Release version 3.0.0 (#13) @nelsonkopliku
* Setup CI and develoment tools (#11) @balanza
* Scaffold CI (#12) @balanza

**Full Changelog**: https://github.com/trento-project/support/compare/2.5.2...3.0.0

## 2.5.2 - 2025-07-31

### What's Changed

* fix missing log_cmd function (#10) @stefanotorresi
* README remove md and replace with adoc (#9) @EMaksy

#### Maintenance

* Improve CI for rolling & stable version (#8) @vicenteqa

**Full Changelog**: https://github.com/trento-project/support/compare/2.5.1...2.5.2
