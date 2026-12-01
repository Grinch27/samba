# Setup 2.941 targeted distribution-material review

Status: PARTIAL — not a final licence approval. No GCC or Setup rebuild.

## Actual distribution and obligations

The released installer will be the original authenticated Cygwin Setup 2.941 executable. The separate source archive already contains the complete fixed 83-package runtime source mapping and the exact original Samba/build-project and Setup source trees (Run 46598604089; Draft asset 816424924). This review concerns only the additional libraries linked into Setup, not the compiler used to build it.

The GPL/LGPL source and static-relinking obligations apply to the actual conveyed software. GPL-compatible permissive licences do not independently require publishing all toolchain sources; retain their notices and include sources needed for the GPL-covered combined executable. The GCC Runtime Library Exception is not a blanket exception for other linked code. Do not add Fedora GCC as a runtime dependency or rebuild Setup.

References:
- https://cygwin.com/licensing.html
- https://sourceware.org/cygwin-apps/setup.html
- https://www.gnu.org/licenses/old-licenses/lgpl-2.1.en.html (section 6)
- https://www.gnu.org/licenses/gpl-faq.html
- https://www.gnu.org/licenses/gcc-exception-3.1.html

## Observed evidence

Run 46619164327 recovered the exact signed source candidates from Run 46618371515, extracted actual licence texts and packaging recipes, and resolved version-return data from the signed official uncompressed Setup PE. Artifact 15472480583: setup-required-notice-review, SHA-256 f25fbc18a58bfe25d1029e87ce8ef74737af9ca51ddaa53ebd9616ac5ae2221c.

| Linked component | Actual evidence | Required-material status |
| --- | --- | --- |
| libgcrypt | 1.10.3-unknown; 701 matched relocation-independent function prefixes, 93,953 matching bytes, against signed Fedora 1.10.3-4.fc42 static RPM | Signed SRPM, notices and recipe obtained; strongly corroborated correspondence, not bitwise full-program proof |
| libgpg-error | 1.36-unknown; 119 matched function prefixes, 14,138 matching bytes, against signed Fedora 1.36-16.fc42 static RPM | Signed SRPM, notices and recipe obtained; strongly corroborated correspondence |
| libgnurx | Linked regex symbols; zero matches in three compared functions against signed 2.5.1-38.fc42 static RPM | LGPL source candidate and notices obtained, actual linked source/patch correspondence remains unconfirmed |
| bzip2 | version return 1.0.8, 13-Jul-2019 | Signed candidate and notice extracted |
| xz/liblzma | version return 5.2.4 | Signed candidate and notices extracted; distinguish liblzma from package's GPL tools |
| libsolv | DWARF path libsolv-0.7.22 | Upstream source and BSD licence obtained; upstream Setup README references COPR build, patch correspondence unconfirmed |
| zstd | version return 1.5.5 | Upstream source and BSD/GPL notices obtained; COPR patch correspondence unconfirmed |
| zlib | version return 1.3.2 | Official tag licence retained in docs/licenses/setup-zlib-1.3.2.txt; source/patch correspondence not yet established |
| winpthreads | linked symbols; signed 12.0.0 candidate | BSD/MIT notices and recipe extracted; exact version/build remains unconfirmed |
| MinGW CRT | DWARF 12.0.0 | Signed source candidate from Run 46611210571; applicable notice/relinking requirements only |
| GCC runtime | compiler identity observed in DWARF | Existing SRPM may support notice review; do not require unrelated compiler source or acquisition merely because GCC compiled Setup |

Run 46619680027 corroborates the two LGPL library source candidates using signed binary RPM SourceRPM metadata and relocation-independent linked machine-code prefixes. A mismatch is not proof of different source: a different compiler, linker or build configuration can change instructions. The zero libgnurx matches must not be represented as a successful match.

## Remaining release decision

Provide complete required notices and source/relinking materials for the actual GPL/LGPL portions of Setup. Resolve libgnurx correspondence and any necessary modifications to the linked sources; retain the sources/recipes required to build the covered executable. Do not expand this into a toolchain audit. Do not use this partial review as deployment/release/4.25.1.json approval. Final publication remains blocked until the actual required materials are assembled and reviewed.

## 2026-12-01: required-source assembly completed

Run [46622232389](https://github.com/Grinch27/samba/actions/runs/46622232389) recovered all five fixed source/notice inputs, verified the signed Fedora 43 libgnurx SRPM, and compared the extracted non-spec payload with the already collected Fedora 42 SRPM. The payload including source and patches is identical. The normalized spec recipes (excluding release and changelog) are not identical. This resolves the source-payload difference between those candidates, not the provenance of the actual linked libgnurx object.

The combined review-only source archive includes the original fixed runtime/Setup sources, accepted installation project source, linked-library sources and notices, zlib v1.3.2 source, and the correspondence evidence. It is available as [Artifact 15473831227](https://github.com/Grinch27/samba/actions/runs/46622232389/artifacts/15473831227), outer SHA-256 `798fc0feea1100615f84f0ca35aa6e557fce3cc340fa50c0cc8b5a20f69e4c38`, 448296759 bytes, expires 2026-12-08T10:01:04Z. The archive explicitly identifies itself as a review candidate, not a final corresponding-source release.

Remaining actual gap: obtain reliable confirmation of the Setup 2.941 build inputs and any modifications not included in these candidates, and ensure the GPL/LGPL source and applicable relinking obligations are met. Upstream's official source/build instructions are at https://sourceware.org/cygwin-apps/setup.html. No further GCC/toolchain-wide audit or rebuild is required by this project scope. A source provenance statement from the upstream maintainer could resolve the remaining uncertainty more directly than repeating binary comparisons. No external message has been sent.

The fixed tested installation ZIP is already in Draft 464396287, asset 816768490, SHA-256 `e98fc73f4332ef206bc79f0a4c2b35189d55fe62386bb7a762cd85fcfccb2499`. Functional acceptance Run 46620210703, preservation Run 46620787682. Do not repeat functional tests or rebuild. The final source gate remains open. Do not create a final affirmative review record based only on the above candidate.

The release workflow now has separate `prepare-draft` and `publish` operations. Both require the completed source/licence gate; only the latter may delete the five enumerated research assets or make the release public, with separate explicit user authorization. Keep the original research assets and Draft unchanged unless separately authorized.

## 2026-12-01: upstream COPR source and patch collection completed

Official Setup tag release_2.941 resolves to commit 7acf6381077a05ac6f2b5c33b6d722b274ab0e24. Its README and packaging-scripts/fedora-prereqs-install.sh explicitly name jturney/mingw-libsolv and jturney/mingw-zstd. The public COPR build list establishes successful maintainer builds 4735265 (mingw-libsolv 0.7.22-2) and 6984827 (mingw-zstd 1.5.5-6), including Fedora 42 chroots. See Runs 46623003400 and 46623128245.

Run [46623410185](https://github.com/Grinch27/samba/actions/runs/46623410185) recovered the same-build source packages from surviving COPR chroot results after the original SRPM URLs returned HTTP 404. Actual source RPM metadata: mingw-libsolv-0.7.22-2.fc38 and mingw-zstd-1.5.5-6.fc40. The libsolv recipe contains 0001-Fix-building-on-MinGW-w64.patch and 0002-Ensure-duplinvolvedmap_all-is-reset-when-a-solver-is.patch. The zstd recipe retains its actual source and build instructions. Both RPM header and payload SHA-256 checks passed; signature verification reported NOKEY (key IDs c6ccd0b4674fcd59 and 8eaecab3259a27a5 respectively), not a verified signature. The retained API metadata and same-build HTTPS recovery identify the actual upstream recipe candidates. Do not substitute a different build merely to obtain a signature.

The updated combined review archive is [Artifact 15473133113](https://github.com/Grinch27/samba/actions/runs/46623410185/artifacts/15473133113), outer SHA-256 `5a9297fd704cc9d6afea399462ce20137398cb8cab56a518319c061a4225397f`, 454614317 bytes, expires 2026-12-08T10:08:37Z. It supersedes Artifact 15473831227 for source review only. No final approval has been recorded.

The specifically identified COPR material-collection task is complete. A release-specific upstream build input statement is still missing: in particular, the actual libgnurx source/recipe and any remaining modifications to the linked libraries. LGPL 2.1 section 6(a) permits complete application source instead of application object files if it enables relinking with modified library code; this does not demand a bit-identical rebuild or collection of the whole GCC toolchain. See https://www.gnu.org/licenses/old-licenses/lgpl-2.1.en.html and https://www.gnu.org/licenses/gpl-faq.html. The existing complete Setup source and build scripts are relevant to that requirement; the completeness of the actual linked inputs has not been established. Prefer a bounded upstream maintainer confirmation rather than more speculative package versions or repeated binary comparisons. No message was sent upstream.

**Disposition:** required COPR collection complete, final licence gate still open. Do not invoke prepare-draft with an affirmative licence record until the remaining concrete provenance gap is resolved. The accepted installation ZIP remains Draft asset 816768490; the five original research assets are not to be backed up, deleted, or published without separate user authorization.
