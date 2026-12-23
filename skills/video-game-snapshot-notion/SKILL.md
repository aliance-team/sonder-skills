---
name: video-game-snapshot-notion
description: |-
  Bridge skill that turns a requested video-game name into a verified video-game-snapshot-v5 snapshot and saves it as an item in a Notion "List of video-games" database using the Notion MCP server. Auto-detects the current workspace, checks Notion MCP availability, discovers or validates the target database and template at runtime, avoids duplicates, fills the templated page body, inserts a landscape public image below the title, verifies the result, and asks the user to review it.
  Examples:
  - user: "add Batman: Arkham City to my Notion video-games list" → snapshot + created and verified database item
  - user: "snapshot Hades and save it to Notion" → snapshot + created and verified database item
  - user: "bridge Elden Ring into Notion" → snapshot + created and verified database item
  Do NOT use to research or draft a snapshot alone (use video-game-snapshot-v5), when Notion MCP is unavailable, or when the user does not want a Notion write.
license: MIT
metadata:
  pairs_with: video-game-snapshot-v5
  requires_mcp: notion
  contract_version: "1"
---

# Video Game Snapshot - Notion Bridge

Given a video-game name, obtain the snapshot from `video-game-snapshot-v5` and persist it into a Notion database through the Notion MCP server. No account-specific values are required: resolve the workspace, database, data source, and template at runtime, using the defaults below only as discovery hints.

## Inputs

- **Required:** a video-game name from the user's request. If it is missing, ask for it before doing anything else.
- **Optional:** a destination database URL or a different workspace, if the user names one.

## Default Hints (Use Only If They Match)

These are defaults from the original setup and are never assumed to exist in another account or workspace:

| Hint | Value |
| --- | --- |
| Preferred database title | `List of video-games` |
| Preferred location hint | page named `~Box~ Fortress` |
| Preferred template name | `{videogame}` |
| Preferred data source (optional shortcut) | `collection://02ae2eb2-09bc-4032-a7fc-b4d00e601b20` |
| Preferred template ID (optional shortcut) | `380d84a1-efde-49bc-84bb-b42f45362e47` |
| Preferred page icon | `🎮` |

If the preferred database is found and matches, use it. If it does not exist, follow the bootstrap/review path below instead of failing or writing to a wrong place.

## Procedure

1. **Validate input.** Ensure the user supplied a video-game name. If not, ask for it and stop.

2. **Generate the snapshot.** Run `video-game-snapshot-v5` for that game name and extract:
   - `Title`
   - landscape public image URL (optional if unavailable)
   - `Year`, `Developer`, `Director`, one `Tag`, `Price` (optional)
   - `Synopsis`, `About`, `General Rating`

3. **Check the Notion MCP connection.**
   - Confirm the `notion` MCP tools are available.
   - Call `notion-get-self`.
   - If it fails or requires authentication, stop and tell the user to open `/mcps`, select **notion**, and complete OAuth. Never write while unauthenticated.
   - Capture the current workspace ID/name from the response. If the connection spans multiple workspaces and the target is ambiguous, ask the user which workspace to use and pass that `workspace` ID on later calls.

4. **Discover the target database.**
   - If the user provided a database URL, `notion-fetch` it and validate it.
   - Otherwise call `notion-search` for `"List of video-games"` (or the preferred title), optionally biasing toward the preferred location hint (`~Box~ Fortress`) if that page exists.
   - Prefer an exact title match. For any candidate database, `notion-fetch` the database and check:
     - title and ancestor path
     - `<data-sources>` (for the `collection://...` data source)
     - `<templates>` for the `{videogame}` template ID
     - schema/properties required to map the snapshot
   - Use the values fetched at runtime; the hint IDs above are only shortcuts when the fetched data confirms they match.

5. **If no suitable database exists, bootstrap through the user.**
   - Do not silently create or guess a destination database.
   - Tell the user clearly what is missing and ask them to create it in Notion:
     1. A page to hold the database (for example named after their list, such as `~Box~ Fortress`).
     2. Inside that page, a database named `List of video-games` with the expected properties (`Name`, `Tags`, `Status`, `Year of Release`, `Director`, `Developers`, `Price`, `Date finished`).
     3. A database template named `{videogame}` with the desired layout (title heading, image placeholder below the title, Synopsis, Rating ⭐, About).
   - Offer the exact property/type list and template structure so the user can build it quickly, or ask whether they want you to guide step by step.
   - Wait for the user to confirm the database and template exist, then re-run discovery from step 4.
   - If the database exists but the template is missing, ask the user to create the `{videogame}` template or confirm whether to fall back to creating a plain page without a template; do not silently diverge.

6. **Prevent duplicates.**
   - Call `notion-search` restricted to the resolved data source (`data_source_url`) for the exact game title.
   - If a matching item already exists, do not create a second one. Offer to update the existing item instead, or report its URL and stop.

7. **Create the database item using the template.**
   - Call `notion-create-pages` with:
     - `parent: { data_source_id: <resolved data source>, type: "data_source_id" }`
     - `template_id: <resolved {videogame} template ID>`
     - **No `content`** when using `template_id`
     - `properties` mapped from the snapshot:
       - `Name` ← Title
       - `Tags` ← array with exactly one mapped Tag
       - `Year of Release` ← Year (number)
       - `Director` ← Director
       - `Developers` ← Developer
       - `Price` ← Price (number; omit if unverified)
     - Omit `Status` to let the database default apply; do not overwrite `Date finished`.
     - Set `icon` to `"🎮"` (or the user's existing/requested icon) and never modify the cover.
   - Tag mapping when the database uses the original options: `Role` → `Rol`, `Horror` → `Terror`, `Online` → `online`, `Souls-like` → `Soulslike`; otherwise use the closest existing option or a single new fitting tag.
   - Use `allow_async: false`.

8. **Wait for and fill the template.**
   - `notion-fetch` the new page until the template content appears (`# Title of the game`, `Synopsis`, `Rating ⭐`, `About`, `<image />`). Retry a bounded number of times and never assume success without a fetch.
   - Call `notion-update-page` with `command: "update_content"` and exact `old_str`/`new_str` pairs copied from the fetch:
     - `# Title of the game` → `# <Title>`
     - `## <span color="yellow">Synopsis</span>\n\n<p />` → synopsis heading + snapshot synopsis
     - `## <span color="yellow">Rating ⭐</span>\n\n<p />` → rating heading + snapshot general rating
     - `## <span color="yellow">About</span>\n\n<p />` → about heading + snapshot about text
     - `<image />` → `![<Title>](<landscape-public-image-url>)` if the snapshot verified a landscape (width > height) public image URL representing the game; otherwise leave the image placeholder empty.
   - Inspect the update result and warnings. If updates fail to match, fetch again and correct the anchors.

9. **Verify the result.**
   - `notion-fetch` the page again. Confirm:
     - properties match the snapshot
     - title heading is the game title
     - Synopsis, Rating, About are populated
     - image sits directly below the title (or was intentionally omitted)
     - icon is as expected and cover was not touched
   - If any check fails, report what failed; never claim success.

10. **Ask the user to review.**
    - Report the page URL, the properties written, and whether the image was inserted or omitted.
    - Explicitly ask the user to review the result, **especially the image**: whether it is the correct game, landscape orientation, and appropriate. If it is wrong or missing, offer to replace it with another verified public landscape image URL or remove it.
    - Keep the report concise; include only relevant warnings or missing fields.

## Hard Rules

- Never tie the skill to one account; discover workspace, database, data source, and template at runtime and treat the default IDs/names as hints only.
- Never write to Notion unless the user requested the save or invoked this bridge skill.
- Never create the row with plain `content` when a database template exists; use `template_id` and omit `content`.
- Never silently create a missing destination database or template; prompt the user to create page → database → item/template, then resume discovery.
- Never create duplicate rows for the same game; search the data source first.
- Never generate images, upload generated images, or insert image URLs unrelated to the game; only use a verified landscape public image URL, and omit it if unavailable.
- Preserve the snapshot skill's rules in the page body: no ordered/unordered lists, each director on its own line, silently omit unverified fields, single tag only.
- Do not change the page icon or cover unless the user asks.
- Before claiming success, verify the final page with `notion-fetch`, and always ask for a review focused on the image.
