# Releasing mx

Use the same clean source revision on each builder. Fetch tags first, update the version in `src/main.swift` and add a changelog entry. Run `./build.sh test` before packaging.

## Build the binaries

- **macOS** — On a Mac with Xcode, a Developer ID Application identity and an authenticated `asc` profile, set `MX_SIGN_ID` and `ASC_PROFILE` in the environment. Run `bash packaging/build-macos.sh`. Check the Apple submission status is Accepted. The script signs both architectures in one executable and checks the notarization ticket. Run `bash packaging/build-dmg.sh` to sign, notarize and staple the manual download.
- **Linux** — Run `bash packaging/build-linux.sh` separately on x86-64 and ARM64. For 0.1.1 we used Swift 6.2.4 on Ubuntu 22.04 with `build-essential`, `libsqlite3-dev` (3.37.2-2ubuntu0.13) and `gzip`. The binaries include Swift and SQLite. Inspect the printed library dependencies.

Copy all three compressed binaries and the disk image to `build/dist/`. On each target, decompress its own artifact into an empty test directory, make it executable and run the following from the source checkout. The tests need Git, Bash, Python 3, a C compiler and the SQLite CLI.

```sh
binary=/absolute/path/to/unpacked/mx
"$binary" --version
for suite in tests/test-*.sh; do bash "$suite" "$binary" || exit 1; done
python3 tests/test-concurrency.py "$binary"
```

## Publish

1. Run `python3 packaging/pin-release.py`. Check the version and hashes in `docs/install.sh` against `build/dist/SHA256SUMS`. Test again after pinning.
2. Commit the release, run CI and tag the tested commit as `vX.Y.Z`. Attach the three `.gz` files, the `.dmg`, `SHA256SUMS` and `docs/install.sh` to the matching GitHub Release. Keep published files immutable.
3. GitHub Pages serves `docs/` from main. Check the public installer matches the tagged script. Test a new installation and a second run with `MX_INSTALL_DIR` pointing to an empty temporary folder. Confirm `mx --version` and a two-worktree overlap on each target.
