# weregild — proof-hole ledger

Every escape hatch (FFI, unsafe, comptime trick, dependency assumption) that a weregild
obligation rests on, with its status. weregild itself declares `caps: []`, uses no FFI, no
`unsafe`, no `@ptr`, no explicit `comptime` escape: all holes are inherited from dependencies
or from the toolchain's pre-alpha status.

| ID | Hole | Where | Assumption | Status / mitigation |
|---|---|---|---|---|
| H-01 | `pkg/decimal` exactness | `decimal.Decimal` | 96-bit base-10 arithmetic is exact with the documented rounding modes | std package, `caps: []`, no FFI, no unsafe; pre-alpha (README warning) — referenced, not re-proved; T2 differential against `weregild.model` integer arithmetic (WER-06/07) |
| H-02 | `pkg/merkle` hash primitive | `HashAlg.Sha256.hash_leaf/hash_node` | SHA-256 is collision resistant; RFC 6962 domain separation holds | std package, pre-alpha warning; hash-chain logic verified at T2 (tamper model) and T3 algebraic lemma (WER-05) |
| H-03 | `pkg/pdf` validator | tests only (`weregild.pdf`, `weregild.billing`) | the validator accepts exactly well-formed PDF 1.7 | test-only, not in production path; external-oracle residue T4 (WER-16) |
| H-04 | `glotte` v0.9.1 data | `weregild.format` | CLDR-derived number data is correct for its locales | GitHub tag pin, external data; formatting golden residue T4; fallback path exact |
| H-05 | `aorte` v0.1.2 | `weregild.cli` | CLI parsing layer behaves as documented | edge-only dependency, caps declared, no library invariant depends on it |
| H-06 | `std.crypto` pre-alpha | via `pkg/merkle` | SHA-256 implementation correctness | inherited from H-02; no weregild code calls `std.crypto` directly |
| H-07 | `decimal.InvalidScale` unreachable arm | `Money.zero` fallback | a `Currency` marker has `minor_units ≤ 28` | all 27 markers checked at T2 (exhaustive over markers); a custom marker is a compile-time trait impl and can be audited by the same test |
| H-08 | pdf built-in Helvetica glyph set | `weregild.pdf` | Latin-1 text renders; non-ASCII passes through structurally | documented limitation; no invariant depends on glyph rendering |
| H-09 | `std.sys.Fs` atomicity | `weregild.store` | rename over target is atomic on the host FS | edge package with `caps: [.Fs, .Clock]`; pure library has no I/O; documented in `store.blood` |
| H-10 | toolchain version | workspace `toolchain: "0.0.30"` | the pinned compiler and its std behave as the checked artifacts | version pinned in `workspace.blood` and `package.lock` |
| H-11 | XML tokenizer totality (WER-41) | `weregild.einvoice.xml_parse` | a document read by `parse_ubl` / `parse_ubl_credit_note` is tokenized without a trap on any input: every index is guarded by the byte length, the element stack is bounded at 16 levels and 100000 elements, and the input at 4 MiB | not machine-proved over all byte strings; the importer's refusals are the residue — 27 refusal cases in `weregild/einvoice_import_tests.blood` (truncated, DOCTYPE, CDATA, unclosed tag, empty input, deep nesting through the eight-element path) and the SMT-LIB2 proof `proof/smt/wer41_ubl_import.smt2` for the entity and VAT percent round trips |

No FFI, no `unsafe`, no `@ptr` casts, no explicit comptime escapes exist in weregild source.
