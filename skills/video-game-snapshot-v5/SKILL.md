---
name: video-game-snapshot-v5
description: |-
  Generates straight, concise snapshots of video games using web search with clean Markdown formatting, bold labels, spacing instead of lists, separate lines for multiple directors, silent omission of unverified fields, custom tag fallback, optional price, a landscape public image of the game placed below the title, and no generated images.
  Examples:
  - user: "give me a snapshot of Hades" → verified game snapshot
  - user: "quick info on Elden Ring" → verified game snapshot
  - user: "details for <game title>" → verified game snapshot
  Do NOT use for reviews, guides, walkthroughs, trivia, lore dumps, or patch notes.
---

# Video Game Snapshot Generator

Provide a concise, strictly scoped snapshot of a requested video game using web search.

## When to Use

- The user asks for info, details, or a quick overview of a specific video game.
- Consistency and brevity matter more than reviews, guides, or trivia.

Do NOT use when the user asks for reviews, guides, walkthroughs, trivia, lore dumps, or patch notes.

## Procedure

1. Search the web for the requested video game to verify:
   - Year of development or release.
   - Director, developers, or development house.
   - General rating (for example, Metacritic or OpenCritic score if available).
   - Price (when verified).
   - A landscape public image URL representing the game (official cover art, key art, or gameplay screenshot).
2. Pick exactly one primary tag. Prefer `Role`, `Low Requirements`, `Adventure`, `Open World`, `RPG`, `Shooter`, `Horror`, `Online`, or `Souls-like`; if none represents the game's category properly, choose one new tag that fits best.
3. Draft the response in Markdown using bold labels and blank lines for spacing instead of ordered or unordered lists:
   - **Title**
   - Image (landscape public image URL, Markdown image syntax, placed directly below the title)
   - **Year:** ...
   - **Developer:** ...
   - **Director:** ... (if there are two or more directors, place each on its own separate line instead of merging them on the same line)
   - **Tag:** ...
   - **Price:** ... (omit if unverified)
   - **Synopsis:** ... (under 500 words)
   - **About:** ... (short explanation of what the game is about)
   - **General Rating:** ...

## Output Template

```markdown
**Title**

![Alt text describing the game](https://public-image-url)

**Year:** ...

**Developer:** ...

**Director:** ...

**Tag:** ...

**Price:** ...

**Synopsis:** ...

**About:** ...

**General Rating:** ...
```

When a game has multiple directors, repeat the Director label on its own line per director:

```markdown
**Director:** First Director

**Director:** Second Director
```

## Hard Rules

- Never merge two or more directors on the same line; put each director on its own separate line.
- Never use ordered or unordered lists in the snapshot output.
- Silently omit any field that cannot be verified from search results; never write "not verified" or "could not be verified".
- Place the image directly below the title.
- Use a landscape aspect-ratio image (width greater than height, such as 16:9 or 2:1) that represents the specific video game, preferably from a public URL.
- Never generate images or use generated images; only use an existing public image URL related to the game.
- Silently omit the image if no verified public landscape image URL is available; never invent or hotlink an unverified URL.
- Omit all extra commentary, lore dumps, patch notes, or unrequested recommendations.
- Enforce the single-tag rule strictly; do not output comma-separated genres.
- Keep **Synopsis** under 500 words.
