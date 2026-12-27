# Reviewed AUR recipes

Anyone can change an AUR recipe, so the packages every ModernOS installs
are not built from there. Each folder is a copy that was read first:

- `PKGBUILD`, `.SRCINFO`: the recipe. A source without a checksum has to
  name a commit.
- `REVIEWED`: the AUR commit it was copied from.

The ISO build (`scripts/lib/iso-aur-repo.sh`), `install.sh` and
`modern update` use only these (`install/lib/aur-reviewed.sh`). A normal
`yay -Syu` leaves the packages alone inside `modern update`. The optional
apps in the other `*.aur.txt` manifests still come from the AUR.

Every Monday `scripts/aur-review-pr.sh` compares the copies with the AUR
and opens a pull request into `dev` per changed recipe. Read the changed
files: merging lets ModernOS build it, closing refuses that version. GitHub
holds the checks of such a pull request back until **Approve workflows to
run** is pressed. The repository has to allow it: Settings, Actions,
General, "Allow GitHub Actions to create and approve pull requests".

By hand:

    scripts/aur-review.sh                  # show what changed
    scripts/aur-review.sh accept yay-bin   # take it over

Before adding a package here, look whether Arch has it: the weekly check
says so too (`matugen` moved to `extra` this way).
