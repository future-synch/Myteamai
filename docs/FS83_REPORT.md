# FS-83 Completion Report — Workspace Login Gate and Return-to-Page

**Written for:** John Small (Technical Adviser), reviewing before merge.

**Ticket:** FS-83 — Workspace: login lands on `/workspace`, return to the page after re-login, and no shell without a valid token (Bug under epic FS-77, Sprint 5).
**Owner:** Claude Code (build) · Manthan (review) · John (sign-off).
**Branch:** `fs-83-login-lands-on-workspace` (off `origin/fs-76-workspace-ui`; PR #5 is not merged).
**Status:** ready for review. All reported problems fixed, 87 e2e scenarios pass, no new regressions in the default suite.

---

## 1. Executive summary

Fixes all three points John raised on FS-76 on 23 November 2026, plus the four later-raised gaps (visibility before token check, fail-closed on `/auth/verify`, `workspace.js` stop-after-redirect, and extra open-redirect variants).

- **Login default now lands on `/workspace`.** `/chat` is still reachable via `/?next=/chat`.
- **`/workspace` cannot be opened without a valid session.** `<html>` is hidden before the token is even read, and the inline bootstrap in `<head>` calls `GET /auth/verify` to validate the JWT; 401 clears local storage and redirects.
- **A 401 from any backend call sends the agent back to `/workspace` after login**, not to `/chat`.
- **The return-path accepted on login is hardened against open redirects.** Full URLs, protocol-relative URLs (`//host`), URL-encoded backslash (`/%5Cevil`), and any scheme (`javascript:`, `data:`) all fall back to `/workspace`.
- **`/auth/verify` fails closed.** 5xx, network error, abort: the shell stays hidden and a "Could not verify your session" line with a **Retry** button is shown. Render's free plan can take ~50 s to wake, so the pre-verify state shows "Checking your session…" rather than freezing on a blank page.
- **`workspace.js` throws after the defensive no-token redirect** so nothing initialises against a page about to be unloaded.

No server-side gating of the HTML was added — client-side gate only, as specified. If you want server-side gating at some point, it needs your ruling.

---

## 2. Root cause (empirical, not a guess)

John's note on 23 November called out two suspects. Both confirmed at commit `2f8630f` in a throwaway worktree by running two scenarios that assert the desired post-fix behaviour and letting them fail:

- **`workspace.js` only checked for the *presence* of a token, not its validity.** The one-line `const TOKEN = localStorage.getItem('token'); if (!TOKEN) window.location.replace('/')` passed any stale, expired or garbage byte string under the `token` key. There was no `/auth/verify` endpoint. A bogus token in local storage opened the full workspace.
- **`workspace.js` ran at end of `<body>`.** By the time its check executed, the shell had already parsed, styled, laid out and painted — the flash of unauthenticated content.

Both scenarios failed on `2f8630f`; both pass on this branch.

---

## 3. What shipped

Eight commits on `fs-83-login-lands-on-workspace`, bottom → top. Granularity matches TS §13.1 — one failing-test commit, then one fix commit per behaviour.

| Commit | Description |
|---|---|
| [`cf03bc7`](https://github.com/future-synch/Myteamai/commit/cf03bc7) | **test:** failing scenarios for default landing, open-redirect hardening and shell gate. |
| [`f1cf4e2`](https://github.com/future-synch/Myteamai/commit/f1cf4e2) | **feat:** default login landing is `/workspace`; `/chat` kept reachable via `?next=/chat`. |
| [`1c0c95d`](https://github.com/future-synch/Myteamai/commit/1c0c95d) | **feat:** harden the login return path against open redirects (`safeNext()`). |
| [`63bcad1`](https://github.com/future-synch/Myteamai/commit/63bcad1) | **test:** second-pass scenarios — pagehide probe for visibility, verify-500 fail-closed, extra open-redirect variants. Also flips `login_helpers.py` default to `/workspace`. |
| [`51a0b35`](https://github.com/future-synch/Myteamai/commit/51a0b35) | **feat:** hide the workspace shell before the token check (Gap 2). |
| [`6445425`](https://github.com/future-synch/Myteamai/commit/6445425) | **feat:** fail closed on `/auth/verify` — stay hidden and offer Retry on error (Gap 3). |
| [`dc3bc62`](https://github.com/future-synch/Myteamai/commit/dc3bc62) | **feat:** stop `workspace.js` after the no-token redirect (Gap 4). |
| [`5909367`](https://github.com/future-synch/Myteamai/commit/5909367) | **docs:** document the FS-83 auth-gate scenarios and the pagehide hook in `docs/E2E.md`. |

**Files touched** (code):
- [frontend/workspace.html](../frontend/workspace.html) — rewritten inline bootstrap: hide-first, verify, fail-closed, Retry.
- [frontend/workspace.js](../frontend/workspace.js) — throw after the defensive no-token redirect.
- [frontend/index.html](../frontend/index.html) — default to `/workspace`, `safeNext()` return-path guard.
- [app/main.py](../app/main.py) — `GET /auth/verify` (from the earlier `fs-76-workspace-ui` work, unchanged here).

**Files touched** (tests + docs):
- [tests/features/e2e_workspace.feature](../tests/features/e2e_workspace.feature) — 14 new or updated scenarios.
- [tests/features/e2e_current_chat.feature](../tests/features/e2e_current_chat.feature) — valid-login scenario now goes through `/?next=/chat`.
- [tests/e2e/test_e2e_workspace.py](../tests/e2e/test_e2e_workspace.py) — step defs for the pagehide probe, the shell observer, the GET hold, fail-closed stubs, Retry click.
- [tests/e2e/conftest.py](../tests/e2e/conftest.py) — shared steps moved here; `wait_for_landing` added to `ui_login`.
- [tests/e2e/login_helpers.py](../tests/e2e/login_helpers.py) — `wait_for_chat` removed in favour of `wait_for_landing` (default `/workspace`).
- [docs/E2E.md](E2E.md) — new section on the FS-83 scenarios.

---

## 4. The fix, by point

### 4.1 Hide before token check (Gap 2)

[frontend/workspace.html](../frontend/workspace.html), inline `<head>` script, first statement:

```js
document.documentElement.style.visibility = 'hidden';
```

It runs synchronously during HTML parse, before any `<body>` content is created. The no-token branch then redirects with the document already invisible; the invalid-token branch continues to `/auth/verify` with the document already invisible. Locked in by a `pagehide` probe installed via `addInitScript` that reads `document.documentElement.style.visibility` at the moment the document is unloaded — it reads `'hidden'`, not `''`, which would be the pre-fix value on the no-token path.

### 4.2 Fail closed on `/auth/verify` (Gap 3)

[frontend/workspace.html](../frontend/workspace.html) now tracks an `authState` variable:

| `/auth/verify` response | Action |
|---|---|
| 2xx | Remove overlay, unhide shell. |
| 401 | Clear `localStorage`, redirect to `/?next=/workspace`. |
| any other status | Keep shell hidden, show "Could not verify your session." with a **Retry** button. |
| network error / abort | Same as any other status. |

While the roundtrip is in flight, the overlay shows "Checking your session…" with a secondary "The server can take up to a minute to wake." line — Render's free plan can take ~50 s to wake. Retry re-runs `verify()`, so once Render wakes the shell loads without a page reload. The token stays in `localStorage` across error states because a server problem is not a reason to log the agent out.

Every string in the overlay is written with `textContent`. No user, HubSpot or card-derived string is rendered as HTML.

A race the test suite caught: because the head bootstrap runs before `<body>` exists, `renderChecking` is deferred to `DOMContentLoaded`. If `/auth/verify` resolves quickly (stub, cached, offline), the fetch handler can set `authState = 'error'` **before** `DOMContentLoaded` fires. The deferred `renderChecking` then skips because `authState !== 'checking'` — the error overlay is not overwritten.

### 4.3 Throw after the no-token redirect in `workspace.js` (Gap 4)

[frontend/workspace.js:143-152](../frontend/workspace.js#L143-L152):

```js
const TOKEN = localStorage.getItem('token');
if (!TOKEN) {
  window.location.replace('/?next=' + location.pathname);
  throw new Error('workspace.js: no session token, bootstrap aborted');
}
```

`workspace.js` is loaded synchronously via a `<script>` tag mid-body, so the throw stops the rest of this file. The page-level runtime continues (the navigation is already queued) and the inline bootstrap in `workspace.html` keeps managing hide/overlay/redirect.

### 4.4 Default landing, allowlist and open-redirect hardening

[frontend/index.html](../frontend/index.html), login success handler. Default landing is now `/workspace`. `safeNext()` rejects anything that is not a same-origin path on the allowlist, independently of the allowlist membership check:

```js
function safeNext(raw) {
  if (typeof raw !== 'string' || raw.length === 0) return null;
  if (raw.charAt(0) !== '/') return null;                           // no bare host, no scheme
  if (raw.charAt(1) === '/' || raw.charAt(1) === '\\') return null; // no //host, no /\host
  if (raw.indexOf(':') !== -1 || raw.indexOf('\\') !== -1) return null;
  return ALLOWED.has(raw) ? raw : null;
}
```

So if the allowlist is ever widened, the shape check still prevents an open redirect. Covered by seven scenarios in [e2e_workspace.feature](../tests/features/e2e_workspace.feature): default, `/?next=/chat`, `/?next=/admin`, cross-origin HTTPS URL, `//evil.example.com`, `//evil.example.com/path`, `/%5Cevil`, `javascript:`, `data:`.

---

## 5. Test coverage

```
pytest -m e2e              → 87 passed / 0 failed  (58 s)
pytest  (default)          → 458 passed / 7 failed  (same 7 pre-existing M3 failures)
```

The seven defaults-suite failures are the pre-existing M3 HubSpot/valuation gaps that were on `fs-76-workspace-ui` before FS-83. Pass count unchanged.

FS-83-specific scenarios in [`tests/features/e2e_workspace.feature`](../tests/features/e2e_workspace.feature):

- `Signing in from / with no next lands on /workspace`
- `Signing in from /?next=/chat lands on /chat`
- `Signing in with an off-allowlist next falls back to /workspace`
- `Signing in with a cross-origin next falls back to /workspace`
- `Signing in with a protocol-relative next falls back to /workspace`
- `Signing in with a bare protocol-relative host next falls back to /workspace`
- `Signing in with a javascript: scheme next falls back to /workspace`
- `Signing in with a data: scheme next falls back to /workspace`
- `Signing in with a URL-encoded backslash next falls back to /workspace`
- `An invalid token on /workspace clears and redirects to login with next=/workspace`
- `A 401 while registering preserves the return-to-/workspace after sign-in`
- `Opening /workspace with no stored session never paints the workspace shell`
- `Opening /workspace with no stored session sets visibility:hidden before the redirect`
- `Opening /workspace with an invalid token keeps the document hidden until /auth/verify answers`
- `/auth/verify returning 500 keeps the shell hidden and offers Retry`
- `/auth/verify failing to connect keeps the shell hidden and offers Retry`
- `Retry on /auth/verify error lets the shell load once the backend recovers`

Each pure test-first commit shows every scenario failing for the right reason before the fix commit that greens it. Noted in the commit messages.

---

## 6. Design decisions that need your sign-off

1. **Default landing is `/workspace`** (changed from `/chat`). Olesya has asked to confirm this is the default; I kept `/chat` reachable via `/?next=/chat` so no automation that hard-codes the chat URL breaks.
2. **Client-side gating only.** The inline `<head>` bootstrap hides the page, validates the token, and fails closed. The HTML is still served to anyone who requests `/workspace`. If server-side gating is wanted (serve `/workspace` only when `Authorization` is present, or move to `HttpOnly` cookie auth), that is a separate piece of work — new cookie flow, FastAPI dependency on the route, different login redirect — and it needs your ruling.
3. **Fail-closed behaviour.** On any non-2xx, non-401 response, the shell stays hidden and the user sees Retry. I treated 5xx as "server problem, keep the agent's token", not as "log the agent out". Pushback welcome.

---

## 7. Follow-ups that are out of FS-83 scope

- Server-side gating of the HTML (needs the ruling above).
- Rate-limiting on `/auth/verify` (FS-25 territory).
- Replacing the MVP hardcoded login with database-backed auth at M5 (`app/auth.py`).

---

## 8. How to review

1. `git fetch origin && git switch fs-83-login-lands-on-workspace`.
2. Walk the commit list in `git log --oneline origin/fs-76-workspace-ui..HEAD`.
3. The only three code files that matter are `frontend/workspace.html` (the big one), `frontend/workspace.js` (the throw), and `frontend/index.html` (`safeNext()` and the default swap).
4. `pytest -m e2e` locally if you want (needs `pytest-playwright` and Chromium; see `docs/E2E.md`).
5. The empirical reproduction against `2f8630f` is described in §2; the worktree was removed after the run.
