# Backup controls · visual review

23 November 2026 · Ready for your review.

Open **All → drive icon → Backups**. Export saves a new dated folder; restore opens a **separate, read-only recovered library**. Your current notes stay intact.

| Step | Actual Simulator screenshot |
| --- | --- |
| 1. Choose Export or Restore | ![Backup controls](Images/BackupControls/Backup-01-Controls.png) |
| 2. Export: choose the parent folder, then Open | ![System folder picker](Images/BackupControls/Backup-02-System-folder-picker.png) |
| 3. Confirm the saved backup | ![Export saved](Images/BackupControls/Backup-03-Export-saved.png) |
| 4. Restore: select that dated backup folder, then Open | ![Recovered copy ready](Images/BackupControls/Backup-04-Recovered-copy-ready.png) |
| 5. Open the recovered library | ![Recovered library](Images/BackupControls/Backup-05-Recovered-library.png) |
| 6. Check the note, pin and Area | ![Read-only note](Images/BackupControls/Backup-06-Read-only-note.png) |
| 7. Swipe down to cancel folder selection; history remains | ![Cancelled selection](Images/BackupControls/Backup-07-Cancel-retains-history.png) |
| 8. A wrong restore folder shows an error | ![Wrong folder error](Images/BackupControls/Backup-08-Wrong-folder-keeps-library.png) |

**Try:** export a saved test note, restore it, reopen the app and check both your original and recovered copy. Unsaved drafts and pending shares are excluded. Copies cannot yet replace or merge into your current library.

**Passed:** 75 unit/integration tests, four focused Simulator UI checks across runs and a Release build. [Verification and largest-text screenshots](BACKUP_CONTROLS_VERIFICATION.md).

Real iCloud transfer and phone testing remain pending. Automatic backups and two-way Obsidian editing are separate checkpoints; Obsidian editing remains required for the first usable release.

**Next proposed checkpoint:** review the two-way Obsidian reconciliation design, especially conflicts and safe external edits. Await owner review before implementation.
