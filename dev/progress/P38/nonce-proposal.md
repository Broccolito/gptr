# Proposal: prove the server before sending the token (per-serve nonce)

Status: **proposal for the maintainer; nothing implemented.** Agreed with the Biorouter session
on 2026-11-22 as pending; Biorouter's GptrAgent 0.1.1 would use it once gptr ships it. Any change
to the discovery record's fields, or to what a client must send, needs the maintainer's word and
the Biorouter side's agreement (the record is a public contract, `format = 1`).

## What it protects against

Before it sends the bearer token, a client checks that the record `serve-<pid>.json` is the user's
own private file, names a loopback address, that its pid is a live process (`kill(pid, 0)`; not
asked on Windows), and that something listens on its port. Then it sends the token and the R code.

The gap is a record that outlives its server. A killed or crashed R leaves its record: gptr
1.2.0 and later remove it when gptr next loads in any R; the record `r/attach.R` writes for gptr
1.0 and 1.1 stays until then (P38 matrix check `killed_r_skipped`). If, before that, the pid is
reused by another process and another program listens on the same loopback port, the client sends
that program the dead server's token (worthless by then) and the agent's R code, and shows the
model whatever comes back as R's answer. Both coincidences are needed: the port is one of 16,384
random ones, and on one user's computer only that user's programs normally listen. The realistic
cases are a shared computer (another user can listen on any free loopback port) and a long-running
machine where pids wrap.

What does not need it: a live R holds its port, so nothing else can listen there; a stopped server
removes its record; each record is readable only by its owner.

## Options

| | What changes | Covers | Cost |
|---|---|---|---|
| A. Nonce in the record, challenge before the token (the pending proposal) | R writes a random per-serve `nonce` (new additive field). Before the first request to a port, the client sends a random challenge without the token; gptr answers with HMAC-SHA256(nonce, challenge) (for example in a header of its 401 answer); the client checks it, then sends the token | pid reuse and a foreign port, on every system | R: about 10 lines in `mcp_http_route()` and `mcp_advertise()`, `openssl` is already required for serving. Bridge: about 25 lines in `client.py` (stdlib `hmac`, `secrets`), one extra loopback round trip per connection. A new record field and a new HTTP exchange: a contract change for GptrAgent |
| B. Same challenge, keyed by the existing token | No new record field: gptr proves it knows the token with HMAC-SHA256(token, challenge) before the client sends it | the same | As A without the record change; the client must know whether to expect a proof, by gptr version (from 1.4.0; the record's version is reliable since D-410) or by an additive field. Still a new HTTP exchange |
| C. R's start time in the record | R writes its process start time (`ps::ps_create_time()`); the client compares it with the live process's | pid reuse only | Client side has no stdlib call for another process's start time: `/proc` on Linux, `ps -o lstart` (1 s resolution) on macOS, ctypes on Windows |
| D. Leave as is | none | relies on pruning at gptr's next load and the port check | none |

In every option an old gptr (no nonce, no proof) keeps working with a new client exactly as today,
and a new gptr with an old client is unchanged (an extra field and an extra header are ignored),
so the bridge and the R package stay independently releasable. A client must not refuse a record
without a nonce, or every published gptr would stop working.

## Recommendation

B if the maintainer wants the protection: it closes both coincidences without touching the
record's fields, its proof is cheap, and the client gates it on a version that D-410 made
trustworthy. A if Biorouter prefers an explicit field to a version gate. Either way: R side,
bridge and GptrAgent ship it together, the R side first (a client then starts asking for proofs
only from the version that answers them).
