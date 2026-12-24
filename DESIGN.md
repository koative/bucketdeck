---
name: Bucketdeck
description: The light is the app. One rendered set, one bucket, one take; scrolling moves the light.
colors:
  blue: "#1160ea"
  blue-press: "#0c4fc7"
  deep: "#08215a"
  pale: "#e8f0ff"
  paper: "#ffffff"
  ink: "#0a1d48"
  ink-2: "#465780"
  on-blue-2: "#ecf2ff"
  line: "rgb(10 29 72 / 0.16)"
  pro: "#640bae"
  pro-off: "#3e0278"
  light: "#ffc53d"
  light-lip: "#d98a06"
  hidden: "#d8420f"
  violet: "#7f3fcf"
  teal: "#067a8e"
  amber: "#ffb61f"
  indigo: "#4f4ad6"
  tile-video: "#f4544d"
  tile-image: "#7d45f5"
  tile-audio: "#f79d00"
  tile-archive: "#00827b"
  tile-document: "#1160ea"
  tile-other: "#7088b4"
  tile-video-on-blue: "#ff766e"
  tile-image-on-blue: "#d0bcff"
  tile-audio-on-blue: "#ffb61f"
  tile-archive-on-blue: "#6fe3cf"
  tile-document-on-blue: "#ffffff"
  tile-other-on-blue: "#c3d5f8"
  notice: "#fff1d6"
  good: "#dcf5e6"
typography:
  display:
    fontFamily: "'Funnel Display', ui-rounded, system-ui, sans-serif"
    fontSize: "clamp(44px, min(6.1vw, 10.6svh), 100px)"
    fontWeight: 800
    lineHeight: 0.95
    letterSpacing: "-0.035em"
  headline:
    fontFamily: "'Funnel Display', ui-rounded, system-ui, sans-serif"
    fontSize: "clamp(42px, 6.6vw, 104px)"
    fontWeight: 800
    lineHeight: 0.96
    letterSpacing: "-0.03em"
  title:
    fontFamily: "'Funnel Display', ui-rounded, system-ui, sans-serif"
    fontSize: "clamp(25px, 2.4vw, 34px)"
    fontWeight: 700
    lineHeight: 1.08
    letterSpacing: "-0.025em"
  button:
    fontFamily: "'Funnel Display', ui-rounded, system-ui, sans-serif"
    fontSize: "19px"
    fontWeight: 700
    lineHeight: 1.1
    letterSpacing: "-0.01em"
  lede:
    fontFamily: "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif"
    fontSize: "clamp(18px, 1.5vw, 21px)"
    fontWeight: 400
    lineHeight: 1.45
  body:
    fontFamily: "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif"
    fontSize: "18px"
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: "-0.008em"
  fine:
    fontFamily: "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif"
    fontSize: "14px"
    lineHeight: 1.5
  code:
    fontFamily: "ui-monospace, 'SF Mono', Menlo, Consolas, monospace"
    fontSize: "14px"
    lineHeight: 1.6
rounded:
  panel: "26px"
  key: "14px"
  key-small: "12px"
spacing:
  gutter: "clamp(18px, 4vw, 32px)"
  measure: "1360px"
  section: "clamp(80px, 11vw, 150px)"
components:
  button:
    backgroundColor: "{colors.blue}"
    textColor: "{colors.paper}"
    typography: "{typography.button}"
    rounded: "{rounded.key}"
    padding: "4px 26px 11px"
    height: "60px"
  button-on-ground:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.blue-press}"
  button-pro:
    backgroundColor: "{colors.light}"
    textColor: "{colors.ink}"
  notice:
    backgroundColor: "{colors.notice}"
    rounded: "{rounded.key}"
    padding: "16px 20px"
---

# Design System: Bucketdeck

This is the website's system, in `site/`. The apps have their own, in `App/Design/`. They share the blue, the bucket hues and the kinds' colours.

**Where it stands:** the opening, Pro, the keys, the header and the buttons follow this document. The other home sections, the inner pages and the share cards still have the layout of the design before it ("The bucket you can see into") and are next.

## Overview

**Creative North Star: "The light is the app"**

S3 keeps your files in the dark: it knows their keys and nothing else. Bucketdeck turns the light on. The site is one product shoot of that sentence. A glass bucket stands on blue paper with everything in the app's sample bucket inside. The light closes until only keys can be read, goes from thing to thing, and opens again; then the things leave the bucket and land in their own thumbnails, in a real app window.

- **Thesis:** you can't work with what you can't see.
- **World:** a tabletop set. Matte and glossy toys, coloured paper, one warm key light, real shadows. Rendered in Blender by us, in one material language.
- **Story:** light on, light off, light on in the app; then what the free app does, Pro, the keys, the proof, the way out.
- **First viewport:** the headline on the left, the bucket at almost full height on the right, Download and Pro under the words. The things drop in once.
- **Form:** one set, one camera, one take (`seed:15d59eb2ade60d66`).

The bucket holds the sample's 356 files: 14 campaign things and 342 blocks, coloured by kind. If the sample changes, render it again.

Anti-references: a dark developer-tool page, an imitation of apple.com, flat tiles next to rendered things, and a heading with a list under it, section after section.

## Colors

Whole sections are painted, and neighbours differ. The rendered sets stand on exactly these colours: `docs/demo-assets/pack.ts` reads them from the stylesheet and takes the paper there.

- **Blue** is the brand, and the light being on. **Deep** is the same paper with the light off, and the footer.
- **Pro violet** is one room, Pro's, and `pro-off` is that room before its light is on.
- **Light** (amber) is Pro's button, its price and nothing else on the page. That's why Pro is found at once without shouting.
- **Pale and paper** are for reading.
- **Violet, teal, amber and indigo** are the app's bucket hues, one job panel each.
- Coral, mint, pink and the rest belong to things, not to the page.
- **Hidden orange** means stored and billed but in no folder. It is used for nothing else.

Text on a coloured ground is white or a named tint, never a translucent white: contrast stays at 4.5:1 or more.

## Typography

**Funnel Display**, self-hosted, at 800 for headings, 700 for buttons and 600 for labels. It is set big and tight: up to 104 px, line height 0.96, tracking never below -0.04em. Body text is the system face, so the site's paragraphs look like the app's. Monospace is for keys, addresses and code.

Headings are sentences with a full stop. Nothing sits above a heading: no kicker, no number.

## Layout

One measure of 1360 px, gutters of 18 to 32 px, sections 80 to 160 px apart. Text starts at the left edge; only Pro's price and the close are centred.

- **Take** (`Take.astro`, `story/take.ts`): a sticky stage, 680svh long. On a wide screen words are left and the bucket right; upright, words are on top. Text never stands on a thing: words leave before things arrive, and nothing flies higher than the last heading.
- **Pro** (`Pro.astro`): the price is the lamp. Under it four real windows in two uneven columns, each a shelf with one thing standing on its top edge.
- **Keys** (`Keys.astro`): keycaps in rows as wide as real ones.

Breakpoints: 900 px puts Pro in one column, 734 px is the phone layout. The take goes by orientation, not by width.

## Elevation & Depth

Things have weight. They stand on something, they cast a shadow there, and they land when they arrive. App windows have a soft shadow in the ground's colour. Panels are flat.

## Shapes

Even corners: 26 px for panels, 14 px for controls. The bucket shape belongs to the bucket.

## Components

- **Header:** a strip in the colour of the section under it, clear over the take. Pro is an amber key next to Download on every screen. `plain`, for /privacy/ and /support/, has the brand and nothing else: App Review requires it.
- **Button:** a key. A top, a slope under it, and it goes down 2 px when pointed at and all the way when pressed. White on coloured grounds, amber for Pro. `.small` in the header and for Copy, `.quiet` for the second choice. Other links are underlined text.
- **Shot:** a real window, never redrawn.
- **Tool:** labelled inputs on white, a result that updates as you type, code blocks with Copy. Problems are written under the field they belong to.
- **FAQ:** native `details`.
- **Share cards:** drawn at build time (`site/src/story/card.ts`).

## Motion

- One take for the opening. Scrolling is the only clock; it follows with a short lag and stops when the page does.
- Gravity: down with acceleration, one small bounce, still. Nothing floats in, and sections don't fade in.
- A thing moves the way it would: coins drop, the van brakes, the clock rings, a lamp catches on the second try. Once, and again when it is pointed at.
- Transform and opacity only, and one canvas for what flies. It sleeps when nothing changes.
- With reduced motion, or without scripts, the take is three still shots and Pro's light is on. Nothing is missing.

## Do's and Don'ts

- Do render a new thing in `docs/demo-assets/studio.py` when a page needs a picture. Never draw one in another style.
- Do show the app only in real screenshots.
- Do say which services were tested and which weren't, next to their name.
- Do give a new page a share card and a line in `site/src/data/pages.ts`; the build fails without it.
- Do render the price again when `site/src/data/pro.ts` changes; the build fails without it.
- Don't add kickers, section numbers, gradient text, or rows of same-size icon cards.
- Don't use amber for anything that isn't Pro or a light.
- Don't put text over things, or things over text.
