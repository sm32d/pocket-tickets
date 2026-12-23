---
name: Pocket Tickets Website
description: A risograph print on cool pale paper; three spot inks that multiply where they overlap, with blue as the text ink.
world: "risograph-web-system"
colors:
  paper: "#eceee8"
  ink: "#16205c"
  ink-muted: "#3a4580"
  federal-blue: "#2342b8"
  fluoro-pink: "#ff4fa8"
  sunflower: "#ffc928"
  tint: "#dfe3f2"
  navy-band-muted: "#cfd4f3"
  navy-band-rule: "#4a57a8"
  screen-ground: "#240019"
  on-blue: "#f4f2ea"
  keyline: "#16205c"
  pale-butter: "#fff0a0"
  dark-keyline: "#9aa6e6"
  dark-paper: "#0e1640"
  dark-ink: "#f1f0ea"
  dark-ink-muted: "#b9c0ea"
  dark-blue: "#6a84ff"
  dark-pink: "#ff5fb0"
  dark-sunflower: "#ffd23f"
  dark-rule: "#5a68b8"
  dark-tint: "#19245c"
typography:
  display:
    fontFamily: "Bricolage Grotesque, Arial Narrow, Arial, sans-serif"
    fontSize: "6rem"
    fontWeight: 800
    lineHeight: 0.9
    letterSpacing: "-0.005em"
    fontVariation: "'wdth' 90"
  headline:
    fontFamily: "Bricolage Grotesque, Arial Narrow, Arial, sans-serif"
    fontSize: "4.2rem"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "-0.03em"
  title:
    fontFamily: "Bricolage Grotesque, Arial Narrow, Arial, sans-serif"
    fontSize: "1.5rem"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "-0.02em"
  body:
    fontFamily: "Hanken Grotesk, system-ui, -apple-system, Segoe UI, Roboto, sans-serif"
    fontSize: "1.125rem"
    fontWeight: 400
    lineHeight: 1.6
  label:
    fontFamily: "Hanken Grotesk, system-ui, -apple-system, Segoe UI, Roboto, sans-serif"
    fontSize: "1rem"
    fontWeight: 600
    lineHeight: 1.6
  button:
    fontFamily: "Bricolage Grotesque, Arial Narrow, Arial, sans-serif"
    fontSize: "1.3rem"
    fontWeight: 800
    lineHeight: 1.6
    letterSpacing: "-0.02em"
rounded:
  focus: "4px"
  code: "6px"
  skip: "8px"
  icon: "11px"
  card: "16px"
  device: "28px"
spacing:
  gutter: "clamp(20px, 5vw, 64px)"
  max-width: "1240px"
  row: "22px"
  section: "clamp(56px, 8vw, 104px)"
components:
  button-primary-plate:
    backgroundColor: "{colors.pale-butter}"
  button-primary:
    backgroundColor: "{colors.fluoro-pink}"
    textColor: "{colors.ink}"
    typography: "{typography.button}"
    rounded: "{rounded.card}"
    padding: "14px 30px"
    height: "56px"
  button-ghost:
    backgroundColor: "transparent"
    textColor: "{colors.ink}"
    typography: "{typography.button}"
    rounded: "{rounded.card}"
    padding: "14px 30px"
    height: "56px"
  button-ghost-hover:
    backgroundColor: "{colors.tint}"
  nav-link:
    textColor: "{colors.ink}"
    typography: "{typography.label}"
    height: "44px"
  note:
    backgroundColor: "{colors.tint}"
    textColor: "{colors.ink}"
    rounded: "{rounded.card}"
    padding: "18px 22px"
  inline-code:
    backgroundColor: "{colors.tint}"
    textColor: "{colors.ink}"
    rounded: "{rounded.code}"
    padding: "2px 7px"
  job-band-pink:
    backgroundColor: "{colors.fluoro-pink}"
    textColor: "{colors.ink}"
  job-band-yellow:
    backgroundColor: "{colors.sunflower}"
    textColor: "{colors.ink}"
  job-band-blue:
    backgroundColor: "{colors.federal-blue}"
    textColor: "{colors.on-blue}"
---

# Design System: Pocket Tickets Website

Scope: the public static site only (home, guide, privacy, terms). The Flutter app has its own Material 3 Expressive system and is not described here.

## Overview

**Creative North Star: "The Spot-Ink Print Run"**

The site looks printed, not rendered. Cool pale paper carries three spot inks (fluoro pink, federal blue, sunflower) that multiply where they overlap, so overlaps become new colours the way they do on a risograph. Blue is the text ink for headlines; deep navy is the text ink for reading. A fine paper grain sits over everything, sparse paper-coloured flecks show where ink failed to take on the big ink shapes and bands, and ink layers are deliberately printed slightly off register: a pale-butter plate slips behind each button, a ghost copy in a second ink slips behind the hero's last word and behind each band's verb, a flat plate slips behind each phone screenshot.

Density is generous on the home page (full-bleed colour bands, one huge verb per band) and calmer on the reading pages (guide, privacy, terms), which keep the same paper, rules and type at a 70ch measure. One bold display grotesque carries every headline; a quiet humanist-leaning grotesque carries everything else. The dark variant prints the same inks on deep blue stock, switching the blend from multiply to screen.

**Key Characteristics:**
- Three spot inks plus paper and one text ink; no fourth hue.
- Overprint is the depth model: layers multiply (light) or screen (dark), never cast shadows.
- Misregistration is deliberate and small (4 to 9px offsets).
- Speckle flecks on every large ink field; the one loud face runs at 90% width.
- Heavy 3px ink rules and thin 1px rules divide content like printed table rules.
- Real screenshots only, set into the print with a 3px navy keyline.

## Colors

Cool paper, navy ink, and three loud spot inks used flat, each as a whole band or as an overprinting shape.

### Primary
- **Federal Blue** (#2342b8): the text ink for display headlines (hero, start, reading-page h1 and h2), step numerals and ordered-list markers, current-page nav underline, scrollbar, focus ring in light mode, and the blue job band. Dark stock lifts it to Periwinkle Blue (#6a84ff).

### Secondary
- **Fluoro Pink** (#ff4fa8): the primary button face (multiplied over its plate), link underlines, unordered-list markers, hover underline in nav, the pink job band, and the hero and reading-page circle. Dark stock: #ff5fb0.
- **Sunflower** (#ffc928): text selection, the yellow job band, the closing call band, the hero and reading-page rounded square, and band ghost copies. Dark stock: #ffd23f, also the focus ring.
- **Pale Butter** (#fff0a0): the button plate under the pink face (pure white on the yellow closing band), a tint of the yellow ink so the multiplied overlap reads as warm orange.

### Neutral
- **Cool Paper** (#eceee8): page ground. Dark stock: Deep Blue Stock (#0e1640).
- **Navy Ink** (#16205c): body text, rules, keylines, and text on pink and yellow. Dark stock: Warm Paper Ink (#f1f0ea).
- **Slate Blue** (#3a4580): secondary text (fine print, meta, figure captions). Dark: #b9c0ea.
- **Pale Tint** (#dfe3f2): note boxes, inline code, table headers, ghost-button hover, TOC hover. Dark: #19245c.
- **Cream on Blue** (#f4f2ea): text on the blue band.
- **On the navy band**, which stays navy in both schemes: secondary text #cfd4f3, row rules #4a57a8.
- **Screen Ground** (#240019): behind a screenshot while it loads; the app's own dark ground.
- Rules use Navy Ink in light and #5a68b8 in dark.
- **Keyline** (#16205c, dark stock #9aa6e6): every 3px keyline (button faces, screenshot borders) so dark stock never prints navy on navy.

### Named Rules
**The Three Inks Rule.** Only pink, blue and yellow appear as colour. Any new surface picks from these; a fourth hue breaks the print.
**The Multiply Rule.** Overlapping inks use `mix-blend-mode: multiply` on paper and `screen` on dark stock, driven by one `--blend` variable. Overlaps are never faked with a flat third colour.
**The Ink Is Text Rule.** Headlines are blue ink or navy ink on paper, navy on pink and yellow, cream on blue. Never pink text on paper. The only coloured text beside these is the aria-hidden ghost copy, a second ink printed off register behind a headline.

## Typography

**Display Font:** Bricolage Grotesque (with Arial Narrow, Arial, sans-serif), variable 200-800, self-hosted woff2
**Body Font:** Hanken Grotesk (with system-ui stack), variable 100-900, self-hosted woff2
**Label/Mono Font:** body face for labels; `ui-monospace, Cascadia Mono, Consolas` for code and the site URL

**Character:** A heavy, condensed-leaning display face (the width axis is live; h1 to h3 run at 90% width) against a plain, readable text face. Headlines are shouted in single words ("Check.", "Act.", "Read.", "Find."); body copy stays calm. Tabular numerals are on globally.

### Hierarchy
- **Display** (800, clamp(3.5rem, 10.5vw, 6rem), 0.9, -0.005em, 90% width): the hero headline, max 9ch. Job-band verbs use the same weight at clamp(3.4rem, 11vw, 6rem), -0.04em.
- **Headline** (800, clamp(2.6rem, 6vw, 4.2rem) down to clamp(2.4rem, 5vw, 3.6rem), 1, -0.03em): section h2 for start, trust, edges, final; reading-page h1 runs clamp(3rem, 9vw, 5.5rem) at 14ch.
- **Title** (800, 1.5rem, 1, -0.02em): step titles, trust fact headings; prose h3 is 1.45rem.
- **Body** (400, 1.125rem, 1.6): running text, 1.06rem under 520px; lede copy 1.2-1.45rem at 1.5; reading prose capped at 70ch, job copy at 40ch.
- **Label** (600, 1rem): nav links, TOC, bold list items. No uppercase and no letter-spaced small caps anywhere.

### Named Rules
**The One Loud Face Rule.** Display is always Bricolage 800 at 90% width; headings track negative (the hero only slightly); no second display face, no light weights.
**The Short Measure Rule.** Ledes 34-40ch, headings 9-14ch, prose 70ch. Lines never run to the container width.

## Layout

A single centred `.wrap` of at most 1240px, with a fluid gutter of clamp(20px, 5vw, 64px). The home page alternates full-bleed colour bands (pink, yellow, blue, paper, then trust navy and closing yellow) with inner two-column grids; even bands swap column order. Hero is 1.02fr / 0.98fr; start and edges are 0.8fr / 1.2fr; trust is 1fr / 1fr. Section vertical padding is clamp(56px, 8vw, 104px) (up to 120px for start and trust). Column gaps run clamp(28px, 6vw, 96px).

Reading pages use a 250px sticky table of contents beside a 70ch prose column. At 900px and below every grid collapses to one column, the TOC unsticks and becomes a horizontally scrolling row of pill links, and the footer goes two-up; at 520px buttons go full width and the footer goes one column. Header nav stays on one wrapping line with 44px minimum touch targets. Print hides the grain, the press sheet and the skip link.

### Named Rules
**The Band Rhythm Rule.** On the home page each job gets one full-bleed ink band with one verb and one cropped screenshot; bands are not nested or carded.

## Elevation & Depth

The site is flat with no `box-shadow` at all. Depth comes from overprint: ink shapes with blend modes, plates printed a few pixels off register, a speckle layer of paper-coloured flecks on the big ink fields (hero inks, pink, yellow and blue bands, closing band, reading-page shapes), and the paper grain overlay (a fixed noise layer at 0.2 opacity light, 0.1 dark, never intercepting clicks). A raised element is an extra ink plate behind it, not a blur.

### Named Rules
**The Off-Register Plate Rule.** Depth is a second printed layer offset by roughly 4-9px in a different ink (pale butter behind pink buttons, blue behind phones, a second-ink ghost behind the hero word and each band verb). It is crisp-edged and flat-coloured, and it moves on hover as print would not, only to confirm interaction.
**The No-Blur Rule.** No soft shadows, glows or backdrop blurs.

## Shapes

Printed-sheet geometry: large soft corners (16px) on buttons and note boxes, a 28-30px device radius on screenshots, a full circle and a tilted rounded square (12-14%) for ink shapes, pill links (999px, 2px rule) for the narrow-screen contents row, and a 4-6px radius on code chips and focus rings. Every object that carries an ink edge gets a 3px keyline (buttons, screenshots); containers use 2px rules. Shapes sit slightly rotated (-4 to 3.5 degrees) on the press sheet; text and grids never rotate. Screenshots in job bands are cropped at the bottom edge so they read as sheets sliding off the page.

## Components

### Buttons
- **Shape:** 16px radius, 56px minimum height, 3px keyline on the face, Bricolage 800 at 1.3rem.
- **Primary:** a true overprint. A borderless pale-butter plate (offset 6px, 5px) sits under a fluoro pink face that multiplies over it, so the overlap prints darker; navy text; padding 14px 30px; leading download glyph is an inline SVG at 24px. On the yellow closing band the plate is white.
- **Hover / Focus:** face lifts (-1px, -1px) while the plate slides out to (9px, 7px) over 0.35s on the expo-out curve; active presses to (2px, 2px). Focus is a 3px outline (blue light, sunflower dark; sunflower on the navy band and navy on the yellow band in both) at 3px offset. Reduced motion removes the movement.
- **Ghost:** no plate, transparent face, 3px ink keyline; hover fills with Pale Tint. Inside the navy trust band the keyline and text turn warm paper.

### Navigation
Single-line header: icon (40px, 11px radius) plus Bricolage 800 wordmark at 1.45rem left, links right at 600 weight. Links have no underline at rest, a 3px pink bottom border on hover, a 3px blue border for the current page, and a 44px touch height. A skip link drops in at the top on focus.

### Job Band
Full-bleed speckled colour band with a huge single-word h2 carrying an off-register ghost copy in a second ink (yellow on pink and paper, pink on yellow and blue), one 40ch paragraph and a cropped screenshot with a 30px top radius and a 3px keyline; a flat ink plate sits 12px right and 8px down behind it. Plate ink differs per band (yellow on pink and paper, pink on yellow and blue).

### Rule List (steps, facts, edges, TOC)
A 3px top rule and 1px row rules in the rule colour, 16-22px row padding, no boxes. Step numerals are 3rem Bricolage in blue; ordered-list markers are blue and unordered-list markers pink. On narrow screens the TOC variant becomes a row of 2px-ruled pill links.

### Reading-Page Head
The one spot-ink moment on guide, privacy and terms: a pink circle and a tilted yellow rounded square, both speckled and blended, overlap behind the right of the blue h1 (z-index below the text), over a 3px rule.

### Notes, Code and Tables
Note: Pale Tint ground, 2px rule border, 16px radius, 18px 22px padding. Inline code: Pale Tint chip, 6px radius, monospace at 0.88em. Tables: 2px outer rule, 16px radius, tinted display-face header row, 1px row rules.

### Press Sheet (signature)
The hero art: a speckled pink circle, a speckled tilted yellow rounded square and a blue bar overprinted with the blend variable, a halftone dot patch at 0.35 opacity, and two tilted real screenshots each with its own blue plate. On load the inks land in sequence (0.9s, staggered 0.12s) through a small translate and fade; this is the one authored motion.

### Made in Singapore Line
The footer's brand column ends, on every page, with "Made with [heart] in Singapore" in Bricolage 800 at 1.25rem. The heart is an inline SVG, never an emoji: a sunflower heart and a pink heart printed 2.4 units off register and multiplied into red. It multiplies on dark stock too, isolated from the page, so it stays red. It is the site's own mark, so it uses no flag, lion head or Merlion.

## Do's and Don'ts

### Do:
- **Do** take every colour from the three inks, Cool Paper and Navy Ink (and their dark-stock counterparts), switching `--blend` between multiply and screen with the scheme.
- **Do** build depth as an offset second ink plate (4-9px), with a 3px keyline using `--keyline` so it stays visible on dark stock.
- **Do** set headlines in Bricolage Grotesque 800 at 90% width with negative tracking (hero only slightly), blue on paper, navy on pink and yellow, cream on blue.
- **Do** underline links with a 2px pink line that thickens to 4px on hover.
- **Do** keep touch targets at 44px minimum and honour `prefers-reduced-motion`.
- **Do** use real app screenshots, labelled SAMPLE where the data is made up.

### Don't:
- **Don't** add soft shadows, glows, gradients or glass; overprint and plates are the only depth.
- **Don't** introduce a fourth spot colour or put pink text on paper.
- **Don't** use light display weights, uppercase letter-spaced labels or a second display face.
- **Don't** wrap content in rounded cards on coloured bands; rules and bands do the dividing.
- **Don't** reach for a dark phone-mockup landing page; screenshots are printed onto ink, not floated in device chrome.
- **Don't** use the page's grain or ink shapes as anything that intercepts input.

## Android app motion

Keep the tapped card still. Reveal the next screen from its rounded bounds over 320 ms and fold it back over 240 ms. Use the same ease-in-out curve in both directions so a quick reversal follows the same path. Keep text stationary and fade the cover as the screen expands. Skip the reveal when Android's Remove animations setting is on.

Embedded Jira results use a horizontally scrolling Material table with five rows at first, a tappable key, summary and status.

Attachments shows a leading paperclip action, an indeterminate progress bar while busy and a confirmation dialog naming the ticket, file and size.

The ticket overflow uses the same Material 3 Expressive menu as status and priority, with a rounded surface and a leading icon for each action. Pinning is available in both modes. Link actions appear on live tickets.

Inbox uses one tonal view selector and a bottom sheet with a check beside the active view. A short line explains the scope above the existing grouped ticket rows.

A saved ticket shows its local fetch time and a Refresh action above the summary. The composer explains when posting is unavailable. Confirm a repeat submission in a dialog.

My Tickets reports search progress beside Clear all. Partial comment counts and retry guidance appear above the composer.

Notifications uses a chronological list grouped by day. The leading icon identifies the event. A filled dot and bold action mark unread rows. An outlined dot marks read rows. All and Unread sit above the feed. View-specific sheets keep Reset and Apply visible while options scroll.

The inline composer groups formatting below the text and keeps Send visible while the tools scroll horizontally. The compact state keeps the paperclip and full-screen control visible. A tonal fill indicates active formatting. Pending files show their size, placement and a remove action. Ticket attachments use four rows per page with range and arrow controls. Owned items expose actions in the Expressive overflow menu.

The expand button in the field opens a full-screen composer with the ticket key and Post in the top bar. The rounded toolbar sits above the keyboard. The composer uses the same rounded reveal as ticket navigation. The toggle travels between the field and app bar. Return to ticket restores the inline draft. Comment editing uses a full-screen route with the ticket key below the title. A rounded tonal toolbar keeps formatting and Save changes above the keyboard. Mentions and attachments stay in reading order.

Help & Support keeps its contents scrollable on short desktop screens. At 520px and below the decorative shapes yield space to the full heading. Website and Play screenshots use the same dark Material You palette, captured on a physical phone with sample tickets.
