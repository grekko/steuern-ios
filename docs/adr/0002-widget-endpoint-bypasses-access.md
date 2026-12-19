# 0002: The widget endpoint bypasses Cloudflare Access

Date: 2026-12-14. Status: accepted; its Access context is historical since Steuern ADR 0006 removed Cloudflare Access (the widget decision, the bearer token alone, stands). Decided by the Main Operator, who asked for it to be simpler: "a bypass for the Widget and a simple bearer token".

## Context

Steuern's whole `/api` sits behind a Cloudflare Access Service Auth policy (Steuern ADR 0003). The Fällig-Widget therefore needed this iPhone's own service token next to Steuern's widget bearer token. Setting it up took several steps:
- a dashboard step to create the service token and add it to the policy;
- a three-line paste of the bearer token, the Client ID and the Client Secret;
- three Keychain items;
- a token rotation that had to keep two of them.

The Mac kept no copy of the service token, so replacing an iPhone meant creating a new one.

## Decision

- Cloudflare Access gets a Bypass policy for exactly `steuern.grekko.de/api/v1/widget`.
- Every other `/api` path stays behind Service Auth, unchanged.
- The widget sends only `Authorization: Bearer <widget_api.token>`.

Steuern's `Api::V1::WidgetController` keeps every guard of a Steuern API endpoint:
- its own token, 128 hex characters (512 bits), compared in constant time;
- the 429 rate limit;
- 401 without a body;
- `GET` only;
- no parameters;
- no logging of the answer.

## Trade-off

- **Cost:** the endpoint can be reached from the internet without passing Access. One layer of defence is gone for this path: an attacker no longer needs a service token before guessing the bearer token.
- **Why that is acceptable:**
  - The endpoint is read-only.
  - It shows only what the Übersicht shows about open payments: the next five Buchungen, their total and their count. It holds no documents, no account data and no write path.
  - A 512-bit random token can't be guessed, and the rate limit caps how fast anyone can try.
  - `widget_api.token` opens no other endpoint, and the internal token gets 401 on this one.
- **Gain:**
  - The setup is one Keychain item copied from the Mac and pasted as one line.
  - There is no service token on the iPhone to lose, and no dashboard step for each device.
  - Rotating the token is the same paste.

## Consequences

- The app's Widget-Zugang is the token alone (`WidgetZugang`, `WidgetZugangStore`). At every launch the app deletes the two `cf-access-client-*` Keychain accounts that earlier builds wrote.
- A missing Bypass shows „Widget-Zugang fehlt", like a wrong token. The widget sends no CF headers, so Access answered with a 302 to its login host instead of a 403; today a 3xx is any redirect to a login page. The widget's `URLSession` follows no redirect (`Shared/NoRedirects.swift`), so `FaelligAPI.outcome` sees the 3xx and maps it, like a 401 or a 403, to „Widget-Zugang fehlt". The same rule keeps the bearer token from travelling to a redirect target. Until 2026-12-14 the widget followed the redirect and showed „nicht aktualisiert", which hid a lost Bypass; the Handoff's `curl` check still catches it first.
- Only an `application/json` answer from Steuern's host counts as Steuern's answer. An HTML page, say from Access or an error page, never reaches the decoder and keeps the last answer.
- The Handoff to Steuern adds the Bypass policy and amends Steuern ADR 0003 with this exception. Its Done when checks two things with `curl` and no CF headers: `/api/v1/widget` answers 401, and Access still refuses `/api/v1/uebersicht`.
- Moving the widget back behind Access would reverse every point above and needs the Main Operator's decision.
