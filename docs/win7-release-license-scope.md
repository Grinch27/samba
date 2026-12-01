# Windows 7 4.25.1 release licence scope

Status: scoped review, NOT final licence approval.

## Fixed distribution inputs

- Original signed Cygwin Setup 2.941; do not rebuild or replace.
- Existing Samba 4.25.1 binary and 83-package offline repository.
- Existing runtime corresponding-source candidate (Draft release asset 816424924; Run 46598604089).
- No Fedora GCC, compiler, or additional development toolchain is distributed as a runtime dependency.

## Required review only

Retain the licence notices, copyright notices, build/installation scripts and corresponding source required by the licences of the software actually conveyed. For GPL/LGPL components, assess the applicable licence version, source and any relinking obligations. For permissively licensed components, include required notices; do not require unrelated source or compiler rebuilds solely because they were used during compilation.

GCC Runtime Library Exception 3.1 applies only to covered files and eligible compilation processes. It is not a blanket exemption for Setup, its other linked libraries or separately distributed library objects. Existing signed GCC SRPM evidence (Run 46610606108) may support the targeted notice review; it is not a new runtime dependency or an independent requirement to distribute an entire GCC toolchain. Do not research Fedora GCC beyond establishing the applicable exception and required notices.

References:
- https://www.gnu.org/licenses/gcc-exception-3.1.html
- https://www.gnu.org/licenses/gcc-exception-3.1-faq.html
- https://gcc.gnu.org/onlinedocs/libstdc++/manual/license.html
- https://cygwin.com/licensing.html

Use the already collected official Setup source, signed executable evidence and linked-library version evidence (Runs 46607064351 and 46611028111). For remaining linked components, collect only what is required by their applicable distribution terms; do not treat guessed upstream versions as exact corresponding source. No compiler/Setup rebuild and no new runtime dependencies.

## Release gate

Do not create deployment/release/4.25.1.json claiming completion until actual required licence materials and the exact tested package are available. TCP 445 and one-click deployment are separate functional gates. Keep the existing single draft and its research assets until all gates pass. The final source archive may retain previously collected exact runtime sources; no new toolchain-wide source collection is necessary.
