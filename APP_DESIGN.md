# LBank Futures Android — UI and Application Architecture

Branch: `feature/manual-futures-trading-v2`

This document defines the approved eight-page product structure. It is an implementation specification, not a claim that all pages or live trading endpoints are already implemented.

## Product scope

- Android-first Flutter application.
- LBank Contract API V2 initially; isolate exchange-specific code behind an adapter so a future V3 adapter can be added without rewriting UI.
- Manual trading only. No strategy engine, bot, scheduled trading, or unattended order execution in this phase.
- Dedicated API key with read + Futures trade permissions only. Withdrawal and transfer permissions must remain disabled.
- Every live order requires a human review and explicit confirmation.
- No live order is sent until the current official private Contract API schemas, signing procedure, and response semantics have been verified and covered by tests.

## Navigation

Use a persistent bottom navigation bar with five primary destinations:
1. Dashboard
2. Markets
3. Trade
4. Positions
5. More

The More destination opens a secondary list for Active Orders, Trade History, API Connection, and Settings. This keeps the primary navigation usable on small Android screens while preserving all eight functional pages.

## Page 1 — API Connection and Access

Purpose: add, replace, test, and revoke locally stored API credentials.

Layout:
- Connection status: Not configured / Credentials saved / Authenticated / Permission error / Network error.
- API Key input.
- Secret Key input, masked by default with a visibility toggle.
- Save securely action.
- Test connection action (disabled until credentials exist).
- Permission diagnostics: account read, Futures read, Futures trade, IP allowlist status when the API exposes it.
- Replace credentials and Delete credentials actions.
- Security notice: never enable withdrawal or transfer; never display or log secrets.

Behavior:
- Store credentials only with the platform secure-storage facility.
- Clear text controllers immediately after saving.
- Never put credentials in source code, GitHub Actions variables for a mobile-only client, analytics, crash reports, or logs.
- Distinguish a successful local save from a successful signed private API request.

## Page 2 — Dashboard

Purpose: concise account overview.

Layout:
- Exchange connection indicator and last successful refresh time.
- Futures wallet balance, available margin, used margin, unrealized PnL (only when returned by verified private endpoints).
- Open position count.
- Active order count.
- Selected contract watch card and 24-hour market summary (only from public market data).
- Clear empty/error/loading states.

Behavior:
- No fabricated balances or sample values presented as live account data.
- If private API is not verified/authenticated, show a connection prompt and do not infer account status.

## Page 3 — Markets

Purpose: browse and select supported Futures contracts.

Layout:
- Searchable contract list.
- Symbol, last price, 24-hour change, and available market fields.
- Refresh control and data timestamp.
- Contract detail view with tick size, volume step, min/max quantity, and contract leverage ceiling when supplied by instrument metadata.

Behavior:
- Use public endpoints only for public market information.
- Do not infer a contract is tradable solely because a ticker exists; use instrument metadata and current contract status.
- Keep symbol metadata as the source of truth for quantity and price precision.

## Page 4 — Manual Trade Ticket

Purpose: prepare and submit one explicitly confirmed order.

Layout:
- Selected contract and live quote freshness indicator.
- Long / Short direction.
- Open / Close intent, with reduce-only semantics where supported and verified.
- Market / Limit order type; only expose additional types after their API schemas are verified.
- Quantity input with contract minimum, maximum, and step.
- Limit price input when applicable.
- Leverage and margin mode controls, displaying exchange-supported limits.
- Optional Stop Loss and Take Profit inputs only when the exchange's supported order semantics are verified.
- Estimated notional, margin estimate, and fee estimate only when reliable inputs are available.
- Review Order button, followed by a confirmation sheet that repeats every order parameter.

Safety:
- Manual confirmation is always on and cannot be disabled in this phase.
- Require fresh quote/account data before submission.
- Validate quantity and price precision, min/max, leverage ceiling, available margin, position mode, and close/reduce-only rules.
- Use an idempotency strategy where the API supports it; otherwise prevent double taps and reconcile uncertain network outcomes before retry.
- Never automatically retry a possibly accepted live order.
- A timeout must show "status unknown — reconcile with exchange" rather than blindly resubmit.

## Page 5 — Positions

Purpose: inspect and manage open positions.

Layout:
- Open positions grouped by contract.
- Direction, size, entry price, mark/last price (label exact source), leverage, margin mode, unrealized PnL, and liquidation price when available.
- Position detail: verified TP/SL state and close controls.
- Close full / close partial flows with a confirmation review.

Safety:
- Do not present locally configured preferences as exchange-applied settings.
- Verify position mode and close semantics before exposing close actions.
- Closing is a live order and requires explicit confirmation.

## Page 6 — Active Orders

Purpose: inspect and cancel working orders.

Layout:
- Open/pending orders with symbol, side, type, price, remaining quantity, creation time, and status.
- Order detail with exchange order ID and original parameters.
- Cancel action with confirmation.

Safety:
- Cancellation must target the exact exchange order ID and show the exchange response.
- Do not assume a timed-out cancellation succeeded; refresh and reconcile.

## Page 7 — Trade History

Purpose: review completed and cancelled activity.

Layout:
- Filters by symbol, date range, side, and status.
- Executions/fills separate from order records.
- Realized PnL and fees only when returned by authoritative exchange records.
- Empty, loading, pagination, and API error states.

## Page 8 — Settings and Security

Purpose: app preferences and operational safeguards.

Layout:
- Default symbol and display preferences.
- Refresh interval (respect exchange rate limits).
- Risk limits: maximum order notional and maximum leverage; defaults conservative and enforced locally.
- Session lock / biometric gate where supported.
- Connection diagnostics and API credential management shortcut.
- Emergency trading lock (blocks new order submissions; does not claim to close existing positions).
- App version and diagnostics export with secrets and sensitive account identifiers redacted.

## Code architecture

Keep presentation, domain validation, and exchange transport separate:

- `lib/screens/`: one screen per page; navigation shell in its own file.
- `lib/models/`: typed account, instrument, order, position, and fill models.
- `lib/services/`: application use cases, local settings, and order preflight validation.
- `lib/exchanges/lbank_v2/`: V2 public/private transport, signing, DTOs, and endpoint adapters.
- `lib/exchanges/`: exchange-neutral interfaces used by UI and domain services.
- `lib/security/`: secure credential storage and redaction utilities.
- `test/`: unit tests for signing vectors, parsing, precision, order validation, duplicate-submit protection, and error mapping.

The UI must call exchange-neutral services, not construct URLs or signatures itself. All V2-specific paths and payloads stay inside the V2 adapter.

## Delivery sequence

1. Build the navigation shell and page layouts using explicit disconnected/loading/empty states.
2. Finish credential lifecycle and verify the exact current V2 private authentication contract.
3. Implement read-only private account access and reconcile responses against the LBank account UI.
4. Implement contract-specific order preflight and order review, with submission still disabled.
5. Implement live order submission behind a hard feature gate only after authoritative endpoint schemas and tests exist.
6. Implement positions, close flows, active-order cancellation, and history with reconciliation tests.
7. Run Flutter analyze, unit tests, Android debug build, and manual device testing.
8. Keep the work on this feature branch; do not merge to `main` until the user reviews the APK and explicitly approves the merge.

## Current repository facts

The current connection page already combines credential entry, public contract selection, and local trading preferences. The current order preflight is local validation only. The signer creates a signature but deliberately does not send private requests. No verified live order submit, cancel, or close operation exists. The current Android workflow does not trigger on `feature/manual-futures-trading-v2`; update its branch filters before relying on CI for this branch.
