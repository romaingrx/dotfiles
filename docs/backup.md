# Backups

Every night at 02:30, `modules/home/backup` sends a host's folders to Cloudflare R2 with
restic, encrypted before upload. Each host has its own repository, `<bucket>/<hostname>`.
It keeps 30 daily and 24 monthly snapshots.

## First setup

1. In Cloudflare, create a private R2 bucket. Do not add a lifecycle rule that deletes
   objects: restic removes its own old data, and a rule would corrupt the repository.
2. Create an R2 API token with **Object Read & Write** on that bucket only.
3. Fill in the credentials with `sops users/romaingrx/secrets/backup.yaml`:
   - `restic_bucket`: `s3:https://<account-id>.r2.cloudflarestorage.com/<bucket>`
   - `r2_access_key_id` and `r2_secret_access_key`: from the token
   - `restic_password`: a new long password
4. Save the restic password **and** the sops age key in the password manager. Without the
   password, nobody can read the backups.

## On each host

1. Set `dotfiles.backup.enable` and `dotfiles.backup.paths` in the host's `home.nix`, and switch.
2. Create the repository, once: `backup init`.
3. Start the first run from the scheduler, so macOS asks for access to the folders now:
   `launchctl kickstart gui/$(id -u)/org.nix-community.home.restic-backup`. Click Allow.
4. Read `~/Library/Logs/restic-backup.log`, then test a restore.

macOS ties that access to the exact program, so it can ask again after a Nix update. A
failed run shows a notification.

## Restore

`backup list` shows the snapshots. `backup restore <path> [snapshot]` writes a copy into
`~/Restores` and never touches the original.

On a new machine, with only the bucket, the token and the password:

```sh
export AWS_ACCESS_KEY_ID=... AWS_SECRET_ACCESS_KEY=...
restic -r s3:https://<account-id>.r2.cloudflarestorage.com/<bucket>/<hostname> restore latest --target ~/Restores
```
