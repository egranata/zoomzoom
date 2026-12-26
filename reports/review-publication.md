# Publication review

## Repository and history

I examined the four existing revisions ending at `7cf6fa5` and the staged documentation, licenses and export script. Commands included `git rev-list --objects --all` piped to `git cat-file --batch-check`, `git log --all --pretty=format: --name-only`, `git ls-files --stage` and `git diff --cached --check`.

- The 427 historical blobs totaled 106,437,987 bytes before compression. The largest was `game/city.json` at 17,930,268 bytes. The binary scenery files were under `game/m3/`. I found no checked-in engine download, export executable, build tree, dependency cache, editor cache or private-key file by path. Selected small text files showed no personal home-directory paths. The public reports include hardware details. The inspection covered filenames, file sizes and selected metadata.
- All 186 relative links checked in the 43 Markdown files before adding this report resolved locally, including 14 in the root README. I resolved link destinations from each document, checked tracked files and headings, and verified the four embedded raster images with Pillow. The six project URLs in the third-party guide point to existing paths on the local master branch.
- The root Apache text matched the installed Apache 2.0 text in two local packages after normalizing whitespace. The godot-cpp license matched the pinned checkout byte for byte. The credits identify Godot, OSM-derived databases, public elevation and imagery, municipal data, the sky texture, generated interiors, branding and the underlying sculpture separately from project code. The packaged notices include the engine license and dependency list, binding license and ODbL text.

## Build and distribution

I extracted `git archive HEAD` to a temporary directory containing a space and assigned empty XDG data, config and cache directories. I supplied the already downloaded Godot archives and pinned godot-cpp checkout in `.deps/`. No build, export, map source archive or editor cache was supplied. I then overlaid the staged publication files with `git checkout-index --all --force --prefix` in this disposable directory and exercised the documented rebuild. The following reproduces the launch and comparison from a prepared checkout.

```bash
fixture=$(mktemp -d)
printf 'W\n%.0s' {1..150} > "$fixture/drive.txt"
./drive.sh --headless --fixed-fps 60 -- --elko --approach 3 \
  --replay "$fixture/drive.txt" --record "$fixture/before.csv"
tools/bootstrap.sh
tools/export.sh
./drive.sh --headless --fixed-fps 60 -- --elko --approach 3 \
  --replay "$fixture/drive.txt" --record "$fixture/after.csv"
cmp "$fixture/before.csv" "$fixture/after.csv"
for file in LICENSE THIRD_PARTY.md licenses/*
do
  cmp "$file" "dist/$file" || exit 1
done
cat dist/SOURCE.txt
```

Both builds completed. Each produced 150 driving records and a header. The CSV files matched exactly and all six notice files matched the sources. The archive had no Git metadata, so the generated source link used the documented repository's master branch. Rebuild from the intended commit when distributing a revision-specific binary.

The sandbox denied editor socket creation during import and export. The engine still produced a working release. Fresh network acquisition, the remote repository, external links, interactive rendering and legal clearance were outside this local check. No remote writes were performed.
