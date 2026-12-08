# SETUP — Roblox platform facts & Michael's one-time steps

Researched 2026-12-04 from Roblox's official documentation (URLs below),
cross-checked against independent working implementations. These facts are
recorded so they never have to be re-derived. If Roblox changes a flow,
update this file in the same change that adapts to it.

---

## Part 1 — Verified platform facts

### 1.1 Open Cloud place publishing (how CI ships a build)

- **Endpoint:**
  `POST https://apis.roblox.com/universes/v1/{universeId}/places/{placeId}/versions?versionType=Published`
  (`versionType=Saved` uploads a version without making it live;
  `Published` makes it the live version immediately.)
- **Auth:** header `x-api-key: <key>`. No account cookie is involved.
- **Body:** the raw place file. `Content-Type: application/octet-stream`
  for binary `.rbxl` (what this pipeline builds), `application/xml` for
  `.rbxlx`.
- **IDs:** every experience is a **universe** (the game) containing one or
  more **places** (the start place plus any sub-places). Both IDs are
  required. Universe ID: Creator Dashboard → the experience's **••• menu →
  Copy Universe ID**. Place ID: Dashboard → experience → **Places** → open
  the place — the number after `/places/` in the URL.
- **API key permission:** create the key **under Michael's own user
  account** in the Creator Dashboard (create.roblox.com/dashboard →
  **API Keys** page). Do **not** switch the Dashboard context to the
  community/group to create it: Roblox's place-publishing guide states
  verbatim, "Create the API key under your user account, not a group.
  Group-owned API keys can't be granted the publish permission." A
  user-owned key reaches group-owned games through the owner's role —
  per the API keys doc, a key's access "is determined by the permissions
  of the user who owns it," including "any group-owned games where they
  have the appropriate role." Under **Access Permissions** add
  **`universe-places`**, select the specific experience, and tick
  **Write** (the scope's full name is `universe-places:write`; it covers
  both `Saved` and `Published` uploads on the endpoint above, per the
  official OpenAPI spec). Scope the key to the specific experiences; do
  not grant other APIs. (Roblox's current guide also documents a newer
  Assets API publish flow gated by a separate `universe:publish`
  permission; this pipeline deliberately stays on the spec-listed
  universes endpoint above, which remains live and undeprecated.)
  IP restriction is **optional**: leave the **Restrict IP addresses**
  toggle off for GitHub-hosted CI (runner IPs rotate). Expiration is
  also optional. **One operational fact to know:** a key that goes
  unused and unedited for **60 days auto-expires**, even with no
  expiration date set (revive it by toggling it off/on or editing it).
  Regular CI use keeps a key "used"; if the key will sit idle for
  months before launch, expect to revive or regenerate it.
- **Caveat:** the publish API does not update a few instance types
  (EditableImage, EditableMesh, PartOperation / union operations,
  SurfaceAppearance, BaseWrap). This pipeline is code-first and uses none
  of them; if a future game does, those assets publish from Studio by hand.
- Sources: Roblox, "Publishing" (Open Cloud guide),
  https://create.roblox.com/docs/en-us/cloud/guides/usage-place-publishing ·
  Open Cloud reference, https://create.roblox.com/docs/cloud/reference ·
  credentials dashboard, https://create.roblox.com/dashboard/credentials

### 1.2 An experience shell can be created on the website — no Studio install

- Creator Dashboard → **Creations**
  (https://create.roblox.com/dashboard/creations) → **Create Experience**
  creates an empty experience (universe + start place) entirely in the
  browser. Studio is not required for the shell, and this pipeline never
  needs Studio afterwards either: Rojo builds the full place file and the
  Open Cloud API publishes it into the shell.
- To own the shell under a **group**, switch the creator selector at the
  top of the Dashboard to the group **before** creating the experience.
- A new experience starts **Private**. It must be published once before it
  gets a Playability setting; Public/Private is then an experience setting
  in the Dashboard.
- Region note: some accounts/regions must complete age/ID verification
  before publishing unlocks; if a publish control is blocked, the Dashboard
  prompts for that verification — it is an owner-only step when it appears.

### 1.3 Groups and ownership — read before creating anything

- **Creating a group costs 100 Robux**, charged once, **non-refundable**.
  Requires an account with a verified email. The creator becomes the
  group owner. **Naming note (corrected 2026-12-04):** Roblox renamed
  Groups to **Communities** (announced Nov 2024) — the same feature
  under a new label. In the current UI you create one via roblox.com →
  **Communities** → **Create Community** (the Creator Dashboard creator
  selector may still say "Group"). "Group" throughout this document
  means the Community that owns the experiences.
- **The community name CAN be changed — for 100 Robux**, with a 90-day
  cooldown between changes, and members are notified. (An earlier draft
  of this document said it could never be changed; that was wrong.)
  Still pick it like a brand name: a rename costs real Robux and is
  publicly visible.
- **Experiences must be created under the group from the start.** Roblox
  has **no transfer** of an existing experience from a personal account to
  a group. The only workaround — republishing the place under the group —
  creates a **brand-new experience**: visits, favorites, revenue history,
  and DataStore player data do **not** carry over. This is why the group
  comes before the first game shell, not after.
- Group members' ability to edit/publish group experiences is governed by
  group role permissions ("Edit and publish all group experiences"), not
  per-game settings. Not needed for the solo pipeline, but it's how a
  future collaborator would be added.
- Sources: Roblox Creator Documentation on group experiences (via
  https://create.roblox.com/docs) · group creation flow on roblox.com.

### 1.4 DevEx (cashing out) — only relevant later

- Earnings from a group-owned experience accrue to **group funds**; the
  group owner draws them out and cashes out through DevEx on the owner's
  account. Robux paid out to group *members* does not count as "earned"
  for those members.
- **Eligibility (per Roblox's DevEx documentation):** 13 or older (an
  adult owner clears this trivially); verified email; a DevEx portal
  account; an IRS **W-9** on file for a U.S. taxpayer (W-8 outside the
  U.S.), submitted through Tipalti onboarding in Creator Hub →
  Finances → Taxes; account in good standing; and at least **30,000
  Earned Robux** in balance. Only *earned* Robux count — bought Robux,
  gift-card Robux, and subscription grants never do.
- **Roblox Premium is NOT a DevEx requirement** (older guides say it is;
  the current requirements don't list it).
- **Rate:** $0.0038 per Earned Robux (30,000 = $114); a higher $0.0054
  rate applies to qualifying purchases by verified U.S. 18+ players.
  Cash-outs are monthly; DevEx income is taxable (1099-MISC over $600/yr).
- None of this is needed to build, publish, or earn — only to cash out.
  Source: Roblox DevEx documentation,
  https://create.roblox.com/docs/production/monetization/developer-exchange

### 1.5 Observability — debugging a published build (added 2026-12-08)

Roblox's Observability suite (announced 2026-12-07) is the standard
debugging layer for every build this pipeline ships, test or live:

- **Where it lives:** Creator Hub → **Observability → Sessions** (the
  Session Browser), with **Server Management** in the same section.
- **What the human surface shows:** every session with status
  (Active / Ended / Crashed), device / platform / OS, duration, min FPS,
  max memory, and place name + version — filterable by place version,
  device, and funnel/custom events — plus that session's **client logs**,
  readable without asking the player for anything. Server Management
  adds live server health and server logs.
- **What the agent checks (Open Cloud, no browser needed):** the same
  facts via the server-management API against the exact published
  version — list game servers per place version
  (`GET /server-management/v1/universes/{u}/places/{p}/versions/{v}/game-servers`),
  read a server's logs (`…/game-servers/{jobId}/logs`), and read one
  client session's logs
  (`…/game-servers/{jobId}/client-sessions/{sessionId}/logs`).
  Rate limit: 100 requests/min per API-key owner. All of these
  endpoints are marked **Beta** in the official OpenAPI spec; the
  Creator Hub surface above is the fallback if one misbehaves.
- **Post-launch checklist step:** after any publish (and at the first
  sign of trouble), check Sessions for crashed sessions on the new
  place version before anything else. When Michael playtests on his
  phone and hits a problem, he says what he did and roughly when —
  Jeff pulls that session's client logs (matched by place version,
  device, and time) instead of asking him to describe the error.
- **Key permission:** every server-management read endpoint accepts
  API-key auth with the single scope **`universe:read`** (verified
  2026-12-08 against the official OpenAPI spec, `x-roblox-scopes`).
  Step 5 grants it. The one write endpoint — `POST …/universes/{u}/restarts`,
  launching a server restart — needs `universe:write`; it is
  deliberately **not** granted: the pipeline reads logs, it does not
  restart servers without a specific decision.
- Sources: Roblox DevForum, "Observability: A New Set of Tools to
  Debug with Session Browser, Client Logs and Server Management"
  (2026-12-07) · Open Cloud reference (Observability),
  https://create.roblox.com/docs/cloud/reference/features/observability

---

## Part 2 — Michael's one-time step list (batched, in order)

Everything else is already built. These are the only steps that require
Michael personally (account ownership and secrets never go through Jeff).
Estimated total: ~15 minutes, once. Do them in this order — the group must
exist before the game shell, and the shell before the API key.

### Step 1 — Create the Roblox account (~4 min)
1. Go to https://www.roblox.com and sign up.
2. **Username = your public developer identity.** Pick it like a brand
   name; it is changeable later only for a Robux fee.
3. Use the developer email (sportfolioholdings@gmail.com, per the house
   side-work convention) and a strong unique password — save it in
   Bitwarden when prompted.
4. Verify the email address from the confirmation email (required for
   group creation and DevEx later).
5. Turn on **2-Step Verification**: Settings (gear) → Security →
   enable Authenticator App, and save the recovery codes in Bitwarden.

### Step 2 — Buy a small Robux bundle (~2 min)
1. On roblox.com, click the Robux icon → buy the smallest web bundle
   (400 Robux, ~$5). This covers the 100 Robux group fee in Step 3 with
   plenty left over. No subscription (Premium) is needed.

### Step 3 — Create the owning community (~2 min)
1. On roblox.com: **Communities** (left menu; this is what Groups are
   now called) → **Create Community**.
2. **Name: your call.** It can be renamed later for 100 Robux (90-day
   cooldown, members notified), so pick a good one but don't agonize.
   Description can be anything for now; it can be edited anytime.
3. Pay the **100 Robux** fee (non-refundable) and confirm. You are the
   owner.

### Step 4 — Create the first experience shell under the group (~3 min)
1. Go to https://create.roblox.com/dashboard/creations and switch the
   **creator selector at the top to your group** (not your personal
   account — this choice is the one that can't be undone, see §1.3).
2. Click **Create Experience**. Name it for the pilot game (the name is
   editable later; the ownership is not).
3. Copy two numbers and send them to Jeff in chat (IDs are not secrets):
   - **Universe ID:** the experience's **••• menu → Copy Universe ID**
   - **Place ID:** open the experience → **Places** → open the start
     place → the number after `/places/` in the address bar.
4. Leave the experience **Private** for now — going Public is a separate,
   later decision at the delivery gate.
5. **Repeat this step once more to create a separate TEST experience**
   (name it the same + " TEST"). CI runs its in-engine SelfTest tasks
   against the TEST universe only — task DataStore access is real, so
   tests never touch the live game's data. Send Jeff its Universe ID
   and Place ID too.

### Step 5 — Create the Open Cloud API key (~5 min)
1. Go to https://create.roblox.com/dashboard/credentials — signed in as
   **your own account** (do NOT switch the Dashboard context to the
   community: group-owned keys can't be granted the publish permission;
   your personal key reaches the community's games because you own it).
   Open the **API Keys** tab, then **Create API Key**.
2. Name it `roblox-pipeline-ci` (or similar).
3. Under **Access Permissions** (use **Select API System** for each):
   - add **`universe-places`** → select the live experience from Step 4
     → under **Select Operations** tick **Write** (publishing). Add the
     same system a second time for the **TEST** experience → **Write**
     (CI uploads test builds there as saved versions);
   - add **`universe.place.luau-execution-session`** → select the TEST
     experience → tick **Write** (headless in-engine testing, added
     2026-12-04);
   - add **`universe`** → select the live experience → tick **Read**
     (the scope's full name is `universe:read`; it covers the
     Observability server-management reads — game-server lists, server
     logs, and client-session logs, §1.5; added 2026-12-08). Do NOT
     tick Write for this system: `universe:write` would also allow
     launching server restarts, which the pipeline does not do.
     Grant nothing else.
4. In **Security**: leave **Restrict IP addresses** OFF (the restriction
   is optional; CI runners rotate IPs, so any allowlist would break
   CI). Expiration is optional — leaving it unset is fine and is what
   Roblox recommends for long-running automation; note a key left
   completely unused for 60 days auto-expires and needs a toggle/edit
   to revive (Jeff watches for this).
5. Copy the key — it is shown **once**. Hand it to Jeff **only** through
   the Secure Vault flow he opens for you. **Never paste it in chat,
   email, or a file.** Jeff stores it as the game repo's
   `ROBLOX_API_KEY` GitHub secret; the key itself never appears in code,
   logs, or reports.

### Later — only when there's something to cash out (not now)
- DevEx onboarding (Creator Hub → Finances): identity verification +
  W-9 via Tipalti, once the balance approaches 30,000 earned Robux
  (§1.4). Jeff will flag it when a game gets close; it is nobody's job
  before then.

### Owner-only extras that may appear (Jeff cannot do these for you)
- **Age/ID verification** if the Dashboard blocks publishing in your
  region (§1.2) — the Dashboard prompts in place when required.
- **Content maturity questionnaire** for each experience at its first
  public release — answers come from the approved game brief; Jeff will
  hand you the exact answers to enter, so it's clicks-only.
- **Making an experience Public** (Dashboard → experience → Playability)
  — a deliberate launch decision, always yours.
