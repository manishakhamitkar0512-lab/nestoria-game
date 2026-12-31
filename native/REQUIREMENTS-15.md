# Nestoria — 15-area delivery checklist

All 13 previously approved requirements remain mandatory; this checklist expands them, rather than replacing them. Status distinguishes implementation from release readiness.

| Area | Current implementation evidence | Remaining work / release gate |
|---|---|---|
| 1. Core merge | estate.gd: 7×9, drag/merge/swap, frost and webs, tutorial, undo; game and economy tests | Fresh board has the center 3×3 pocket plus an adjacent locked tutorial cobweb (START_POCKET and START_WEB); expand onboarding and player testing |
| 2. Premium 2.5D graphics | art/ illustrated sprites, portraits, maps, story art, seasonal atlas; native game.gd: slate-blue backdrop, approved checkerboard, item art, blue generator symbols, illustrated dock | Bespoke cabinet and cabin sprites, larger premium animation set, asset provenance and visual acceptance |
| 3. Generators and chains | estate.gd: five generators, five six-level chains, cooldown and upgrades; animal sanctuary event | Requested bowl/whisk/mixer/oven visual evolution and more chains/levels |
| 4. Orders / rewards | Three customer slots, requirements, coins, event energy, smileys, sanctuary points, green completion | Requested order reward animation and additional direct festival progress; balance |
| 5. One island and restoration | Eight repairs, before/after and overlays; full restoration tested | More decoration choices and content |
| 6. Characters / story | Three illustrated portrait characters, three replayable story scenes including chapter two | Approved Barnaby/Pippa/Clara cast and cinematic animation need further artwork and story production |
| 7. Events / challenges | Daily, weekly, monthly, five-day and 48-hour events, Frosty, sanctuary, deluxe pass, album/packs, puzzles, Smiley Exchange; tablet event rail | More event themes, actual competitive service and seasonal tuning |
| 8. Economy | Energy, coins, gems, stars, storage expansion to 18, cooldown, bonuses, milestones | Exact initial storage occupancy/capacity preference and recharge tuning; anti-abuse/balance |
| 9. Animation / audio | Merge bursts, story camera, repair animations, four WAVs, sound toggle | Additional animation, production audio and device verification |
| 10. Screens and navigation | Native board, menu, character scenes, centered popups, shop, storage, item info, island, event boards and illustrated dock | Physical iPad safe-area/touch review, bespoke art on remaining screens |
| 11. Real monetization | store.gd native StoreKit and Google Play Billing adapters, two non-consumables, restore flow, disconnected purchases disabled; rewarded ads adapter | Configure actual storefront products, sandbox transaction/restore, SDK/units for optional rewarded ads; no live charges |
| 12. Technical | Godot portrait app, local save with backup, offline play, native iOS/Android export configuration | Signed iPad install, Android physical device, performance and reliability |
| 13. Architecture | Game view separated from estate rules, collection, store, rewarded ads; native tests and CI | Greater modularization, content authoring and optional cloud sync |
| 14. Testing | Four automated suites, tested 120 orders and eight repairs, native CI and captured game frames | Real iPad touch/audio, regression across devices and store sandbox QA |
| 15. Long-term game | Five progressive difficulty levels, multi-item orders, restoration, rotation of seasonal challenges, achievements and collection | Large content roadmap (additional chains, chapters, decorations, events), ongoing playtesting and balance; not a claim of unlimited content |

Baseline f4414990311f87f211329beec06fc2ba45640080: verified successful Android debug workflow run 52636532332 and unsigned iOS compile workflow run 52636532319. These are build/test checks, not signed installs. The present changes must pass fresh CI. Main and production must remain untouched. No store publication or charges.
