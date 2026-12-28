# Orbidue roadmap

Orbidue 1.0.0 (build 51) targets iPhone with a minimum of iOS 14.0. The [user guide](Guide.md) explains how to use the features. The [release handoff](AppStore.md) covers signing, capabilities and device verification.

## Currency and payment checks

- [Choose currencies independently](Guide.md#see-one-monthly-total). Try a Chinese interface and CNY totals with USD and EUR cards. Switch to English and verify the same amounts. Then choose TWD and check the NT$ amounts.
- [Check the monthly total](Guide.md#explore-this-months-spending). Record a refund and compare net payments plus the remaining balance across Overview, Calendar and the combined Analytics view. Check the original schedule separately.
- Open a trial card, check its dates and scroll through all detail actions. Check the card conversion toggle in both appearances.

## Feature checks

| Priority | Change | What to try |
| --- | --- | --- |
| 19 | Interruptible card motion | Catch a card before it settles, reverse direction and release it at a different speed. Check the date rail and the focused card together. |
| 20 | Card materials | Drag an Orbit card and watch the foreground glint and stardust shift against the artwork. Check the price in increased contrast. |
| 21 | Twelve animated covers | Compare each cover’s arrival, selection, idle motion, transition and [dissolve preview](Guide.md#try-the-12-orbit-covers). |
| 22 | Subscription details | Open a card and watch the background adopt its tint as billing details and actions appear. Swipe back to the deck. |
| 23 | [Overview](Guide.md#explore-this-months-spending) | Compare planned charges, recorded net payments and unpaid balances due through month-end. Check a quiet week and a week with a priority bill. |
| 24 | [Calendar](Guide.md#follow-a-bill-from-your-card-to-calendar) | Switch between the grid and timeline. Check service icons, busy days, linked payments and the monthly forecast against budget. |
| 25 | First card | Start from a screenshot, enter a plan with Quick add or restore a backup. Time a first entry on a small iPhone against the 30-second goal. |
| 26 | Accessibility and languages | Check large text, non-color status cues, VoiceOver, reduced motion and Arabic reading order across the 13 app languages. |
| 27 | [Year in review](Guide.md#look-back-at-a-year) | Select a year and explore monthly net payments, the largest subscription, categories, price changes and discounts on fully paid bills. |
| 28 | [Family split](Guide.md#split-a-family-bill) | Assign equal or weighted shares. Record a partial reimbursement, change the group and verify that saved bills retain their original split. |
| 29 | [Siri and Shortcuts](Guide.md#use-siri-and-shortcuts) | Check upcoming charges or monthly spending and start drafts for a subscription or payment. App Intents require iOS 16 or later. On iOS 14 and 15, voice shortcuts open matching screens. |
| 30 | [Future spending](Guide.md#compare-future-spending) | Combine cancellations, downgrades, price increases and annual contracts. Compare one, three and five years without editing the ledger. |

## Core workflows

<details>
<summary>Earlier priorities and links to the ongoing workflows</summary>

- **1–4 · Import, sync, reminders and privacy.** [Scan receipts](Guide.md#get-started) on the iPhone, opt into private [iCloud sync](Guide.md#sync-and-recover-your-ledger), check [notification coverage](Guide.md#schedule-renewal-reminders) and enable [app lock](Guide.md#keep-your-ledger-personal).
- **5–8 · Recovery and reliability.** Save a separate recovery point, rehearse a restore, adapt display refresh to power and temperature, [lock settlements](Guide.md#see-one-monthly-total) and run the [billing tests](../tests/run_tests.sh).
- **9–14 · Renewals.** Preview [three Home Screen widget sizes](Guide.md#keep-your-ledger-personal). Use [Subscription review](Guide.md#review-your-subscriptions) to check savings opportunities, overlap, trials, cancellation requests and possible price increases.
- **15–18 · Plan management.** Find a service, [customize a billing schedule](Guide.md#set-a-custom-billing-schedule), select up to four reminder days and change several subscriptions together.

</details>

## Also available

[Compare months](Guide.md#see-why-spending-changed) · [Log a refund](Guide.md#match-a-refund-to-its-payment) · [Search and export statements](Guide.md#review-a-month-of-payments) · [Plan a price change](Guide.md#plan-for-a-price-change) · [Explore Year Orbit](Guide.md#explore-the-renewal-map)

## Verify before distribution

The [automated checks](Guide.md#builds-and-checks) cover ledger calculations, builds and simulator scenarios. The following checks require devices and configured services.

- Use two signed iPhones on the same iCloud account. Make offline edits, resolve a conflict, switch accounts, test low cloud storage and restore an independent recovery point. Check family bill data after the restore.
- Test widget privacy, expiry and time-zone changes. Try Face ID, Touch ID, passcode fallback and relocking while a draft is open. Confirm that app lock prevents spoken totals.
- Try all four shortcuts from Siri on a locked phone and while editing another card. Verify that abandoning a draft leaves the ledger unchanged.
- Schedule more alerts than fit in the queue. Check actual delivery, snoozes and queue recovery across daylight saving changes with background refresh both enabled and disabled.
- Measure startup, memory, frame pacing and heat on a small iPhone, an older iOS 14 device and a ProMotion iPhone. Repeat quick reversals and verify rounded corners during motion. Test large text, VoiceOver, Differentiate Without Color and Reduce Motion.
- Exercise recognition with consented receipts in different languages. Recover v1–v8 test ledgers and check linked payments, refunds, annual totals and saved family splits.

Orbidue writes v8 ledgers. Keep the original export for older builds that cannot read v8 data. App Groups and CloudKit require matching capabilities and provisioning. See [Run on iPhone](Guide.md#run-on-iphone) for the project defaults.

## Under consideration

Payment accounts, category budgets and transaction tags remain open for evaluation.
