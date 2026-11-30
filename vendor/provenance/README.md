# FortFront v851 vendor provenance and replay

This repairs the reproducibility gap. It does **not** claim to recover
the historical per-change patch files 0122–0174. The original three
patches from the v851 download are retained under historical-v851-patches
as an audit record. Do not replay those on top of either cumulative patch.

The v851 download carries only 0175-standard-implicit-function-result,
0176-reshape-shape-result-rank, and 0177-named-main-statement-functions.
I also checked the delivered v438, v620, v729, v755, and v758 ZIPs and
the older 0.56.0 full archive. None of those supplies the full v851
numbered history. For example, the delivered v438 ZIP has no patch files,
and the full 0.56.0 archive reaches only patch number 0117. This does not
make any claim about the extra patch files in a local Windows checkout.
Do not use a matching patch number (or filename alone) as evidence of
equivalent content or replay order.

## Three ways to integrate, choose one

1. **The project already vendors v851.** Run
   python verify_vendor.py --repo PATH_TO_PROJECT --expect v851.
   If it succeeds, commit the vendored tree as-is; do not apply any source
   patch. Copy the cumulative patch into the project's vendor/patches
   and use THIRD_PARTY_NOTICES-v851.md to update the project's FortFront
   notices (keep any local notices for other dependencies).
2. **Start from pinned upstream revision
   9a5896a1fce32c394fd02dd1da1bd261ea7a646f.** Place its src/ tree,
   LICENSE, and fpm.toml under vendor/fortfront/ in a scratch project.
   Verify --expect upstream. From the scratch project root:
       git apply --check PATH_TO_BUNDLE/vendor/patches/v851-upstream-to-vendored.reconstructed.patch
       git apply PATH_TO_BUNDLE/vendor/patches/v851-upstream-to-vendored.reconstructed.patch
   Then verify --expect v851. The patch includes the minimal vendored
   fpm.toml as well as the library edits.
3. **Start from the exact v438 delivered vendor snapshot.** Verify
   --expect v438 first. Only if it passes, use the root-level
   v438-to-v851-vendor-only.reconstructed.patch with git apply --check
   and then git apply from the project root. Verify --expect v851 after.
   Do not use the v438 delta on a tree that fails the byte check. For an
   unmatched older repo, build a clean scratch replay via option 2 to
   use as the comparison tree, and review any independent local edits
   separately before integration.

Byte checks are intentionally strict. If Git normalized line endings on
Windows, compare the unmodified ZIP-extracted trees in a scratch folder
to establish provenance; do not force-apply on a failed check.

I applied each reconstructed patch independently to its stated baseline
and compared all 457 resulting files byte for byte with the original
v851 ZIP. The upstream diff changes 118 files; the v438 delta changes 31.
The vendored FortFront trees in checkpoints v852, v853, v854, v855 and
v856 are byte-identical to v851, so this proof also covers those vendor
snapshots, not any later change to the interpreter's own source.

Recorded v851 ZIP SHA-256:
4916c05b31adae1193c2c2bff370ef9ecc1763751a1655dca4457ed66d380851

Recorded v438 ZIP SHA-256:
d70a49c641094de8b1822f518f47cbd8e3f716b3f521aefa1538fa2ed3d1883d

The original FortFront MIT license is included. No Numerical Recipes
source or data is included.
