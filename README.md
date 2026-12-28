<div align="center">
  <img src="SubLedger/Assets.xcassets/AppIcon.appiconset/Icon-180.png" width="76" height="76" alt="">
  <h1>Orbidue</h1>
  <p><strong>See what renews next, what you’ve paid, and what’s left this month.</strong></p>
  <p><a href="VERSION">Version 1.0.0</a> · iPhone · iOS 14.0+ · No account required</p>
  <p>
    <a href="https://orbidue-demo.russet-seal-5787.chatgpt.site/iphone/?tab=deck"><strong>Try iPhone</strong></a>
    &nbsp; · &nbsp;
    <a href="https://orbidue-demo.russet-seal-5787.chatgpt.site/?pose=regular&amp;tab=home"><strong>Try iPhone Duo</strong></a>
    &nbsp; · &nbsp;
    <a href="#run-on-iphone">Open in Xcode</a>
  </p>
</div>

[![Interactive preview showing upcoming charges on iPhone and a monthly budget with a spending breakdown on the unfolded Duo layout](Docs/images/orbidue-preview.jpg)](https://orbidue-demo.russet-seal-5787.chatgpt.site/?pose=regular&tab=home)

## Explore the demo

Start with **Vinyl Radio** in the sample ledger. Open its card to compare the original charge with the converted amount. Then open **Overview** to see how much is still due this month.

| Layout | Try it |
| --- | --- |
| [iPhone](https://orbidue-demo.russet-seal-5787.chatgpt.site/iphone/?tab=deck) | Browse the timeline and open a card to see its next charge. |
| [Duo · Closed](https://orbidue-demo.russet-seal-5787.chatgpt.site/?pose=compact&tab=deck) | Switch ledgers using the compact layout. |
| [Duo · Open](https://orbidue-demo.russet-seal-5787.chatgpt.site/?pose=regular&tab=home) | Select a category on the spending ring alongside the monthly budget. |
| [Duo · Tabletop](https://orbidue-demo.russet-seal-5787.chatgpt.site/?pose=table&tab=month) | Choose a day above the fold and inspect its charges below. |

The browser demo uses a simulated date and reference rates. It previews multiple ledgers, 72 celestial covers, and 40 interface languages. Duo simulates a folding display. Changes stay in your browser and do not affect the native app or your subscriptions.

## Inside the iPhone app

The SwiftUI app in this repository keeps your ledger on your iPhone. You can enable iCloud sync, share a summary with the Home Screen widget, and choose from 13 languages and 12 animated covers.

- **Plan for renewals.** [Add a subscription](Docs/Guide.md#get-started) from a receipt or enter it by hand. Track trial deadlines separately from the first charge.
- **Reconcile a month.** [Match a refund to a payment](Docs/Guide.md#match-a-refund-to-its-payment), keep the original currency, and compare net payments with upcoming bills.
- **Split a shared plan.** [Assign shares](Docs/Guide.md#split-a-family-bill) and record reimbursements as they arrive.
- **Compare alternatives.** [Model a price change or cancellation](Docs/Guide.md#compare-future-spending) over one, three, or five years without changing the ledger.

<details>
<summary>Native screenshots and more languages</summary>

<p align="center">
  <img src="Docs/images/dark-cards.jpg" width="31%" alt="Native subscription timeline">
  <img src="Docs/images/detail.jpg" width="31%" alt="Subscription details and a refund">
  <img src="Docs/images/covers.jpg" width="31%" alt="Choosing a planet cover">
</p>

[Light mode](Docs/images/subscriptions.jpg) · [Chinese](Docs/images/orbit-zh.jpg) · [Arabic](Docs/images/cards-ar.jpg) · [Overview](Docs/images/overview.jpg) · [Calendar](Docs/images/calendar.jpg) · [Payments](Docs/images/calendar-payment.jpg) · [Analytics](Docs/images/analytics.jpg) · [Savings](Docs/images/savings.jpg)

</details>

## Run on iPhone

1. Open [`SubLedger.xcodeproj`](SubLedger.xcodeproj) in Xcode and choose the **SubLedger** scheme.
2. Select an iPhone simulator and press **⌘R**.
3. For a physical device, [configure signing and shared capabilities](Docs/Guide.md#run-on-iphone) for the app and **OrbitWidget**.

Run `bash tests/run_tests.sh` for the Swift tests and `python3 tests/check_version.py` for the version check. [View iPhone builds](https://github.com/ygg2hb2s5m-ai/Orbidue/actions/workflows/ios.yml).

[User guide](Docs/Guide.md) · [Support](Docs/support.html) · [Privacy](Docs/privacy.html) · [Roadmap](Docs/Roadmap.md) · [Release checklist](Docs/AppStore.md)
