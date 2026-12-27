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

`scripts/aur-review.sh` compares the copies with the AUR; the weekly
workflow runs it and opens an issue with the difference. After reading it:

    scripts/aur-review.sh accept yay-bin

Before adding a package here, look whether Arch has it: the weekly check
says so too (`matugen` moved to `extra` this way).
