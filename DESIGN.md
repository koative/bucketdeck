---
name: Bucketdeck
description: The bucket you can see into. One real sample bucket, 356 tiles, rearranged by scrolling.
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
    fontSize: "clamp(44px, 6.4vw, 92px)"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "-0.025em"
  headline:
    fontFamily: "'Funnel Display', ui-rounded, system-ui, sans-serif"
    fontSize: "clamp(36px, 5vw, 72px)"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "-0.025em"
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
  bucket: "10px 10px 44px 44px"
  bucket-small: "7px 7px 22px 22px"
  button: "8px 8px 28px 28px"
  code: "8px 8px 24px 24px"
spacing:
  gutter: "clamp(18px, 4vw, 32px)"
  measure: "1360px"
  section: "clamp(80px, 11vw, 150px)"
components:
  button:
    backgroundColor: "{colors.blue}"
    textColor: "{colors.paper}"
    typography: "{typography.button}"
    rounded: "{rounded.button}"
    padding: "6px 28px 9px"
    height: "56px"
  button-hover:
    backgroundColor: "{colors.blue-press}"
  button-on-blue:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.blue-press}"
  job:
    textColor: "{colors.paper}"
    rounded: "{rounded.bucket}"
    padding: "40px 40px 0"
  tool:
    backgroundColor: "{colors.paper}"
    rounded: "{rounded.bucket}"
  notice:
    backgroundColor: "{colors.notice}"
    rounded: "{rounded.bucket-small}"
    padding: "16px 20px"
---

# Design System: Bucketdeck

This is the website's system, in `site/`. The apps have their own, in `App/Design/`. They share the blue, the bucket hues and the kinds' colours.

## Overview

**Creative North Star: "The bucket you can see into"**

S3 shows a list of keys. Bucketdeck shows what they are. The site makes that point with one object: the sample bucket that comes with the app, drawn as 356 tiles on a canvas that stays put while the page scrolls. The same tiles are a pile in a glass bucket, a wall of keys, seven folders, photos, a map by size, the map plus what no folder shows, and a copy in another provider's bucket. Then real app windows prove it.

Every tile is a real entry of `App/Demo/DemoRepository.swift`, and every number is added up from them. If the sample changes, the page changes.

The previous world, "The Straight Mac Page" (white, grey bands, system type, blue pills), is an anti-reference. So are the dark developer-tool page and an imitation of apple.com.

## Colors

Whole sections are painted. A ground is **blue**, **deep**, **pale** or **paper**, and neighbours differ.

- **Blue** is the brand and the first thing anyone sees. It is also the only button colour, apart from Pro in the lid. On blue and deep grounds the button turns white.
- **Deep** is for the wall of keys, Pro on the home page, promises, the footer and code.
- **Violet, teal and indigo** come from the app's bucket hues, and **amber** from its pictures. One job panel each, never as text on white. Violet is also Pro’s colour, in the app and in the lid. Amber carries ink, the others white.
- **Tiles** are coloured by kind, with coral, violet and amber taken from the app icon's cards, and teal archives and blue documents as in Storage Overview. There are two sets, because the pale one disappears on blue. Both are in `site/src/story/palette.ts`.
- **Hidden orange** means stored and billed but in no folder. It is used for nothing else.

Text on a blue or deep ground is white or `on-blue-2`, never a translucent white: contrast stays at 4.5:1 or more.

## Typography

**Funnel Display**, self-hosted, at 800 for headings and 700 for buttons, labels and questions. Its cut joints hold up at 92 px and still read at 16. Body text is the system face, so the site's paragraphs look like the app's. Monospace is for keys, addresses and code, and for nothing decorative.

Headings are sentences with a full stop and balanced lines. Nothing sits above a heading: no kicker, no number.

## Layout

One measure of 1360 px, gutters of 18 to 32 px, sections 80 to 150 px apart. Text starts at the left edge of the measure; only the opening and the close are centred.

- **Story:** `.stage` is sticky inside `.stage-track`. Chapters are 200vh with sticky words on the left and the tiles on the right. On phones the words go on top. Wherever words cross tiles on their way in or out, the tiles fade under them (`fadeUnderWords`), so text always stands on its chapter's plain ground.
- **Proof:** a window stands half on the story's ground and half on the next one.
- **Jobs:** a 12-column grid of 7 and 5, each window cut off by its panel.
- **Tools:** the panel overlaps the blue head. The explanation follows, with questions beside it.

Breakpoints: 1000 px stacks the columns, 734 px is the phone layout, 1100 px brings the bucket into page heads.

## Elevation & Depth

Flat. Tiles, panels and buttons have no shadows. Two things do: app windows, which stand on the page (`drop-shadow` in deep blue), and the header, which hangs over it. Glass belongs to the story's buckets and the bucket at the close, not to panels.

## Shapes

Flat on top and round below, like the bucket in the icon. Buttons, panels, code, inputs, notices, the header and the FAQ markers all have small radii at the top and large ones at the bottom. A pill or an evenly rounded card is a mistake here.

## Components

- **Lid:** the white header hanging from the top edge, with the flat mark. Pro stands last, next to the download, as a small violet bucket with two of the icon’s cards looking out. They rise when it is pointed at, focused or the current page.
- **Button:** a small bucket. `.small` for Copy, `.quiet` for the second choice. Other links are underlined text.
- **Job:** a hue, a title, two sentences and a real window.
- **Tool:** labelled inputs on white, a result that updates as you type, code blocks with Copy. Problems are written under the field they belong to.
- **FAQ:** native `details`. The marker is a bucket that turns over when the answer is out.
- **Close:** the app icon at the size of the page. Three photo cards rise from a bucket that holds the download.
- **Share cards:** drawn at build time from the same tiles (`site/src/story/card.ts`).

**Motion.** Scrolling moves the tiles; that is the one authored moment. Its clock runs at 60 steps a second on every display, and the canvas sleeps when nothing changes. With reduced motion the tiles jump to each chapter's arrangement. Without scripts each chapter has a drawn picture. The cards at the close rise with a scroll-driven CSS animation, or simply stand there.

## Do's and Don'ts

- Do take every number and name in the story from the sample bucket.
- Do show the app only in real screenshots.
- Do say which services were tested and which weren't, next to their name.
- Do give a new page a share card and a line in `site/src/data/pages.ts`; the build fails without it.
- Don't add kickers, section numbers, gradient text, or rows of same-size icon cards.
- Don't use the hidden orange, or a tile colour, as decoration.
- Don't put text over tiles.
- Don't add a second display face or a second illustration idea. If a page needs a picture, use the bucket.
