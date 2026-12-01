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
