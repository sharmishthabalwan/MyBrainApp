# Test fixtures

Synthetic data only.

- `V6Backup/`: a backup written by the version 6 app (portable format `jot.snapshot.v1`). It was generated on 30 November 2026 by running the version 6 backup exporter (`main` plus pull request 6) on the Simulator, with synthetic notes and a generated 440 Hz test tone. `LocalBackupTests.testVersion6BackupFixtureStillRestores` checks that later versions still restore it. Do not edit or regenerate it: its value is that older code wrote it.
