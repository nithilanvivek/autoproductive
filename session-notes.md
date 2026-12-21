# Session notes

## 2026-12-21 — AutoProductive 1.2 (build 11)

- Published [v1.2](https://github.com/nithilanvivek/autoproductive/releases/tag/v1.2)
  from main commit `314fbdf`. The universal app supports Apple silicon and Intel.
  [The signed Sparkle feed](https://nithi.land/apps/autoproductive/appcast.xml)
  offers build 11 to version 1.1 (build 10).
- Feature changes now retry failed GitHub downloads from nithi.land and show
  the switch. Both architectures use the signed `1.0-release` catalog. Verified
  the two catalogs and 70 package digests against the website files.
- Isolated tests covered installation, removal, reinstallation, cancellation,
  invalid downloads and preservation of the active selection. Verified the
  code signature, disk image, feed and ZIP. Both website backups matched
  the GitHub release files.
- Next check the upgrade through Sparkle on a Mac running 1.1, then confirm
  that existing automations and selected features remain available. The
  in-place upgrade and native Intel execution were not tested.
