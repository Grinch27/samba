# Samba Win7 maintenance context

## Objective

Maintain Samba 4.25.1 for Windows 7 SP1 x64 from the accepted offline installation ZIP and existing Release Draft. Complete the first pre-release only when actual corresponding-source, licence and release requirements are satisfied. Do not rebuild or substitute the accepted ZIP.

## Context

- Repository: Grinch27/samba; branch: main. Target Samba 4.25.1, Cygwin 3.4.10, official original Cygwin Setup 2.941 x86_64, local offline repository (83 runtime packages; 69 deduplicated source archives). No Python/GCC runtime build tools.
- Default root `C:\Samba`, shared directory `C:\Samba\smb`, Cygwin path `/smb`, share `smb`. SMB user root maps to nonprivileged Windows smbshare; smbguest/anonymous access denied. User sets initial password. SCM/cygrunsrv service runs as LocalSystem, manual start; TCP 445, SMB 2.1–3.1.1, signing, no SMB1. IPv4/IPv6 loopback default and explicit dual-stack allowlist. Installer does not change native SMB/firewall. Uninstall retains shared data, account SID, config and passdb. Case-sensitive share behavior is a known constraint.
- Historical Actions evidence (not re-run in round 16): compile [45965674410](https://github.com/Grinch27/samba/actions/runs/45965674410); identity/NTFS [46332790595](https://github.com/Grinch27/samba/actions/runs/46332790595); offline dependencies 46335697162; installation candidate 46593820425; TCP 1445 46595945101; native TCP 445 46617124376 (overall unsuccessful due to host port conflict); isolated container [46619282804](https://github.com/Grinch27/samba/actions/runs/46619282804), job 142544453593, commit b048ec6684a87976c22ffc5452969643b7e48305, actual TCP 445 dual-stack authentication, signing, file operations and anonymous denial passed on Windows Server 2022 runner/process-isolated container, not Win7 hardware.
- Installation evidence: run [46620210703](https://github.com/Grinch27/samba/actions/runs/46620210703), artifact 15472461824 (historical expiry 2026-12-08 09:48:39 UTC), head 4dfe75041d35a96a200339d7588881c1185c339e, outer 57473411 bytes, SHA-256 dd9eccafa9cf71b7d308b85bae25f7512277960c697b47645772d93732efd28d. Preservation run [46620787682](https://github.com/Grinch27/samba/actions/runs/46620787682), head 2e79f21e66f261aa7ba6684a64f615b2922b01e3, historically uploaded and byte-verified the exact ZIP.
- Historical Draft identity: release 464396287, name/tag 4.25.1, draft/prerelease true; no published release evidenced. Fixed asset 816768490, samba-4.25.1-win7-x64.zip, 57472289 bytes, uploaded, SHA-256 e98fc73f4332ef206bc79f0a4c2b35189d55fe62386bb7a762cd85fcfccb2499. Release target commit 015dbd341133af04a3f71a45ffaaf3a079c87e50. Samba upstream 02e8e3f93f4af787bcb3389cbff9e22e74567eb2; original build project c6d2bdec8af0c5c6cad2bb210741bc51babd3416.
- Licence review: docs/win7-setup-licence-review.md, status PARTIAL, not approval. Official Setup tag release_2.941, commit 7acf6381077a05ac6f2b5c33b6d722b274ab0e24. Static-library actual build inputs remain incompletely established (including libgnurx); COPR mingw-libsolv build 4735265 and mingw-zstd build 6984827 provide historical source/patch candidates, not proven Setup binary inputs. RPM NOKEY is not signature verification. Do not treat candidate materials as final source.
- Research archive [46623410185 / artifact 15473133113](https://github.com/Grinch27/samba/actions/runs/46623410185/artifacts/15473133113), job 142558757175, head 86e789965b61354f53f7fec7914b650e499f0b6c, 454614317 bytes, SHA-256 5a9297fd704cc9d6afea399462ce20137398cb8cab56a518319c061a4225397f, historical expiry 2026-12-08 10:08:37 UTC. Outer ZIP contains samba-4.25.1-corresponding-source-review.zip; intended Draft name research-samba-required-source-upstream-review-run-46623410185.zip. No actual preservation run or assigned asset ID evidenced.

## Decisions

- `.github/workflows/win7-release.yml` is manual-only, main-only; prepare-draft fills missing formal attachments and never deletes/publishes; publish uses staged formal source ZIP, verifies actual bytes and requires explicit approval. It must not depend on unexpired temporary source artifact during publish.
- Formal five: samba-4.25.1-win7-x64.zip, samba-4.25.1-corresponding-source.zip, RELEASE-EVIDENCE.json, LICENSE-REVIEW.md, SHA256SUMS. Review `deployment/release/4.25.1.json` and referenced regular nonempty committed docs Markdown are exact attachment bytes, bound to GITHUB_SHA. Source workflow `.github/workflows/win7-source-final.yml`, job sources, artifact samba-corresponding-source-final, exact unique top-level regular formal ZIP. Review must satisfy existing evidence fields, including actual licence completeness and win7_real_machine=not-tested.
- Preserve fixed install ID, digest, size and uploaded state; compare formal metadata and per-run byte-verified asset IDs. Reuse exact already-verified Release ZIPs only; never substitute Artifact bytes for Release verification. POST and DELETE are single-attempt, with existing Draft read-back recovery; no conflict overwrite or repeated mutation. Tag must be absent before publication/deletion gates, and final tag must target the tested revision.
- Original research deletion allowlist (IDs/names; exact digest/size in workflow): 816219839 research-provenance.json; 816219598 research-samba-win7-compiled-inputs-run-45965674410.zip; 816219716 research-samba-offline-repository-candidate-run-46593820425.zip; 816219894 research-SHA256SUMS.txt; 816424924 research-samba-corresponding-source-run-46598604089.zip. Extra upstream-review archive is allowed only in prepare-draft and is not automatically deletable.
- `.github/workflows/win7-source-review-preserve.yml` is manual-only, main-only; preserve original outer Artifact bytes, verify identity/download, no overwrite/deletion/publication. Existing win7-source-preserve.yml has a push trigger; do not move preservation logic there.
- GitHub GET/POST/DELETE/PATCH are not a transaction; workflow concurrency does not exclude external changes. Retain existing checks without unnecessary API calls.

## Constraints & Authorization

- Preserve all evidence, licence, identity, tag and approval gates. The publish input `DELETE_5_RESEARCH_ASSETS_AND_PUBLISH_4.25.1` is a workflow condition, not authorization. Actual Actions dispatch, attachment changes, tag changes, public release, or other external writes require explicit current approval. Do not fabricate review records or weaken gates to resolve missing licence evidence.
- Do not resume Cygwin upstream contact or speculative Setup 2.941 build-input research. No automatic release/monitoring or unrelated rebuilds.
- Keep changes narrowly scoped; inspect relevant push rules before committing; use non-force main updates and [gpt-chat] commit prefix for Chat changes. Remote uses references only @main or @master if upstream has no main. Maintain root AGENTS.md each implementation round in the same commit where possible; preserve prior progress and distinguish actual tests from historical reports. Never record the current commit's own SHA in its contents; use `git log -1 -- AGENTS.md`.

## Progress

Historical baseline 83ed36e63f9126f9d148b480458c55f98f64490f; rounds 1–15 culminated in 758b1ef38a8345fa091ea800ddc4920957dc1150. Only win7-release.yml and win7-source-review-preserve.yml changed in that series. Historical reports, not independently reproduced in round 16:

| Round | Commit | Change |
| --- | --- | --- |
| 1 | 3140932b265f390f6d680eaa7b56f575c5e40753 | Manual review archive preservation |
| 2 | 2777faa2075f284b11adee1956d5cdee8b0d40f3 | Staged formal identity checks |
| 3 | e99c07598db3852018c20513de258144a4df5470 | Reuse staged source ZIP in publish |
| 4 | 76c05c732df2a684767adfeb29804399c8f4bb5e | Complete formal five at prepare finish |
| 5 | 3a86c9a6ab1d42aedd46a06fee3e97e1e7b7edc8 | Bind verified IDs before PATCH |
| 6 | cde11e3e6c2abb1652f37eb6278b803e2388a1fc | Eliminate duplicate verified ZIP downloads |
| 7 | 88538559d18b7254092562e54839ab4d111a7b01 | Recheck absent tag before mutations |
| 8 | a02ef2870ac260477dfc4c670769fc892306b3af | Single POST reconciliation |
| 9 | 91954fcbd13241dea09c918a609ede3c0b078f22 | Exact streaming formal ZIP extraction |
| 10 | 650cf04b8e4a1b78e37c329c67d3ca04068a183b | Review archive POST reconciliation |
| 11 | 462b1bc099016a1a7911aea9132e99f417a0130b | Verified IDs before each DELETE |
| 12 | 36bda2b56b467b26cd79be770df465f45ffe36ff | Source Run/Artifact identity binding |
| 13 | 5145befc68d597a966d36e4487f0889db88c253a | Single initial Draft GET |
| 14 | cfe69d6dbf5f6d64d9290a30fab7973e0bec4d12 | Review attachment Git Blob binding |
| 15 | 758b1ef38a8345fa091ea800ddc4920957dc1150 | Single DELETE reconciliation |

Rounds 2–15 previously reported local predicate/synthetic tests passing; no complete modified release Runner acceptance established.

### Round 16 — 2026-12-02 (Asia/Shanghai)

- Verified live main parent: [758b1ef38a8345fa091ea800ddc4920957dc1150](https://github.com/Grinch27/samba/commit/758b1ef38a8345fa091ea800ddc4920957dc1150); parent release workflow Blob 773966527817d74399568d8ec1fb41961e102113. Root AGENTS.md did not exist. Read trigger headers of all 28 workflows at this parent; neither target path matches existing push filters.
- Move unchanged check_verified_formal_ids definition above the final check_assets true; call it in prepare-draft before success logging/exit, reusing that same release.json. Existing prepare-draft research allowlist and publish deletion/strict pre-PATCH checks unchanged; no new API or network requests.
- Local Bash/jq simulation of the copied existing metadata and ID predicates plus revised completion sequence, with draft() replaced by a file-backed mock: 3/3 passed. Complete formal set rc=0; same name/digest/size with changed formal ID rc=1 and no PASS log; formal set plus permitted original and upstream-review research attachments rc=0. Each used exactly one mock GET. No real Actions/Release operations performed; not full workflow validation.
- This record and the workflow change belong to the same implementation round; locate the actual resulting commit via git history rather than embedding its own SHA.

### Round 17 — 2026-12-02 (Asia/Shanghai)

- Verified live main parent: [3187c961a02b6c85f416f3e10f757955b8161780](https://github.com/Grinch27/samba/commit/3187c961a02b6c85f416f3e10f757955b8161780); parent workflow Blob a81c419839b445be6298b2efd0ff77f46c558dc5. The round 16 comparison contains only the release script body change and root AGENTS.md; workflow trigger header is unchanged, so the 28-workflow push-rule check remains applicable.
- Separate pure local check_asset_metadata from the existing draft()/check_assets wrapper and parameterize check_verified_formal_ids with a response filename (default release.json). After the single publication PATCH, validate published.json release identity/status (explicit prerelease=true), complete formal metadata, fixed installation ID and exact verified ID set with no extra assets. Retain the existing tag-target GET and all prior approval, deletion and pre-PATCH checks. No new request, retry, or rollback. A failed post-PATCH check does not undo publication.
- Actual local Bash/jq simulation of copied revised predicates and post-PATCH sequence: 10/10 passed; bash -n on local helper and test scripts passed. Complete set passed (one mocked existing tag GET); changed ID, missing asset, extra whitelisted research asset, wrong digest, size, upload state, fixed installation ID, still-draft response and non-array assets each failed before success logging (zero mocked tag GETs). No Release GET, real network request, Actions run or actual Release mutation in the simulation. Not a complete Runner test.
- Preserve both files in the same round; use git log -1 -- AGENTS.md for the resulting commit.

### Round 18 — skipped, 2026-12-02 (Asia/Shanghai)

- Publication PATCH recovery was prepared but the GitHub write call was blocked by platform safety checks. No main update was made. Historical local simulation reported 9/9; the change is not part of the repository. The user subsequently elected to skip this round without counting it as a completed commit. Do not retry the blocked change.

### Round 19 — 2026-12-02 (Asia/Shanghai)

- Verified live main parent: [76ee6f6ad09a74e1baa8c2ff4094dd6fcc4c4977](https://github.com/Grinch27/samba/commit/76ee6f6ad09a74e1baa8c2ff4094dd6fcc4c4977); parent review-preservation workflow Blob 954bc8bde33ac347faddf90d1e847418d95cbc1c. Rulesets returned []; main branch reported protected=false and protection.enabled=false. The comparison from round 15 shows only release script body and AGENTS.md changes, not trigger changes. The 28-workflow trigger review and current manual-only review workflow exclude both target paths from existing push filters.
- Validate the repository response's original JSON ID as a positive integer number before using it as repo_id; bind the Run response ID to fixed Run 46623410185; require explicit true booleans for draft/prerelease and an assets array. Existing requests, fixed identities, source digest and workflow triggers remain unchanged.
- Actual local validation: the copied parent YAML matched the parent Git Blob; full updated Bash step, extracted response-check prefix and mock gh passed bash -n. File-backed Bash/jq simulation of the exact revised prefix through the first Draft check passed 19/19: valid response (4 existing mocked GETs); wrong or string Run ID (2 GETs); seven invalid repository ID cases (1 GET); six invalid Draft/prerelease status cases and three non-array/missing assets cases (4 GETs). No actual network requests in simulation, no Actions dispatch or Release mutation; not full Runner validation. The tested revised workflow Blob is 21321f01d65eb3d97e22c53a11b3c38ec2d43e6e.
- This is the first implementation round of the new three-commit batch. Keep the skipped round 18 separate; use git history to locate the actual resulting commit.

### Round 20 — 2026-12-02 (Asia/Shanghai)

- Verified live main parent: [c8fe3203bc0c9753dd94bd88cf36eee7233421bb](https://github.com/Grinch27/samba/commit/c8fe3203bc0c9753dd94bd88cf36eee7233421bb); parent review-preservation workflow Blob 21321f01d65eb3d97e22c53a11b3c38ec2d43e6e. Comparison with round 15 confirms only the two release/review workflow bodies and AGENTS.md changed, with no trigger changes. The prior 28-workflow push-rule check remains applicable to these two target paths.
- Move the existing post-upload draft() call into the actual POST branch, immediately after the POST status log. If no POST occurs, consume the last validated response. Retain all source, Draft, asset metadata, byte verification and final Draft checks; actual POST success and nonzero recovery retain the existing requests. No new requests or mutations.
- Actual local validation: parent YAML Git Blob matched; full revised Bash step passed bash -n. Full-step Bash/jq simulation with file-backed gh/curl and synthetic bytes (only size and SHA-256 constants substituted in the simulation; real stat and sha256sum checks retained) passed 6/6. Counts (exit code, Draft GETs, POSTs, asset downloads, Artifact downloads): existing (0,2,0,1,0); appeared at second Draft read (0,3,0,1,1); successful POST (0,4,1,1,1); nonzero POST with matching asset (0,4,1,1,1); nonzero POST with missing asset (1,3,1,0,1); final changed ID (1,2,0,1,0). First test invocation timed out near the last case; a complete subsequent run passed all six, including expected rejection and success-log assertions. No actual network calls, dispatch or Release/attachment/tag operations; no full Runner test. Tested workflow Blob bc6a71e81b295f73063bfbef750b9ace8b61f8df.
- Round 19 is the parent above; round 18 remains skipped. This is the second implementation round of the current batch. Locate this round's resulting commit via git history.

### Round 21 — 2026-12-02 (Asia/Shanghai)

- Verified live main parent: [a216b411ad2abdb8b42ad4da1d0986e55d0cec0c](https://github.com/Grinch27/samba/commit/a216b411ad2abdb8b42ad4da1d0986e55d0cec0c); parent review-preservation workflow Blob bc6a71e81b295f73063bfbef750b9ace8b61f8df. Comparison from round 15 shows only script-body changes in the two manual workflows and AGENTS.md, with no trigger changes; the prior 28-workflow push-rule check remains applicable.
- Share the local review_asset_id() predicate before download and after the final existing Draft GET. Require unique target name, positive integer numeric ID, matching digest/size/uploaded state, and exactly one occurrence of the target ID across assets. Compare the final returned ID with the ID actually downloaded. Preserve all existing requests, byte checks and POST recovery; no new remote calls.
- Actual local validation: copied parent YAML matched the parent Git Blob; full revised Bash step and synthetic-byte mock step passed bash -n. Full-step Bash/jq simulation with file-backed gh/curl, synthetic bytes and real stat/sha256sum checks passed 18/18. The six round-20 scenarios retained their expected exit codes and request counts: existing (0,2,0,1,0), appeared (0,3,0,1,1), successful POST (0,4,1,1,1), recovered POST (0,4,1,1,1), missing asset after failed POST (1,3,1,0,1), final changed ID (1,2,0,1,0), ordered as exit code, Draft GETs, POSTs, asset downloads, Artifact downloads. Six additional conflict types (duplicate name, different name sharing target ID, digest, size, state, string ID) each correctly failed both before download (1,1,0,0,0) and after download (1,2,0,1,0). All success-log assertions passed. Only synthetic bytes and their size/hash constants were substituted; actual 454614317-byte archive, real network and Runner not exercised. Tested revised workflow Blob 4947a5c18d2edb32136df252d4367319d114985d.
- Round 20 is the parent above; round 18 remains skipped. This is the third and final authorized implementation round of the batch. Determine its actual resulting commit via git history and independent main read-back; no automatic subsequent implementation.

## Open Issues

- Licence remains PARTIAL; final source workflow/ZIP and genuine final review record not established. Public pre-release blocked. Historical Draft/Artifact availability has not been refreshed in round 16.
- Review archive preservation not actually run; historical expiry above. Additional preserved research attachment would block publish until separately resolved.
- Complete modified Runner workflows and real ambiguous network mutation cases not exercised. Win7 real installation/UAC/PowerShell/SCM and LAN TCP 445 remain untested; do not conflate hosted runner with Win7.
- Round 16 open issue (post-PATCH asset identity missing) addressed in round 17 by validating the existing published.json response. A nonzero PATCH response still stops immediately; publication may already have occurred. Round 18 proposed a read-back but was skipped after a platform block; the existing publication workflow remains unchanged. Do not retry that blocked change.

## Handoff

Read live main and relevant files before a new authorized change. Use `git log -1 -- AGENTS.md` for the latest recorded round and append actual results. Preserve the accepted installation ZIP/Draft and existing gate logic. No automatic next round. Source preservation and release actions require separate authorization and satisfaction of existing conditions; otherwise report the blocker. Round 17 now compares the existing published response with exact formal name/ID/digest/size/state and requires the complete five with no extras. Rounds 19–21 strengthen review-preservation response validation, eliminate one unnecessary Draft GET on no-POST paths and unify the asset identity checks without changing the release workflow. The three-round implementation batch ends with round 21, subject to actual commit acceptance; further work requires new authorization. Do not resume the skipped round 18 change.
