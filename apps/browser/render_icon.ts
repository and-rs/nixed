import { execFileSync } from "node:child_process";
import { mkdirSync } from "node:fs";
import { join } from "node:path";

const [font, buildRoot] = process.argv.slice(2);
if (!font || !buildRoot) {
  throw new Error("Usage: bun render_icon.ts FONT BUILD_ROOT");
}

const glyphs = {
  "tab-search": "\uE0F6",
  "page-navigation": "\uE2D8",
  "browser-limits": "\uE72E",
};

const canvas = 512;
const center = canvas / 2;
const radius = center - 8;
// A sixth-power superellipse keeps the corners fuller at toolbar size.
const outline = Array.from({ length: 360 }, (_, degree) => {
  const angle = (degree * Math.PI) / 180;
  const [x, y] = [Math.cos(angle), Math.sin(angle)].map(
    (value) => center + radius * Math.cbrt(value),
  );
  return `${x},${y}`;
}).join(" ");

// 432 of 512 pixels maps to 13.5 pixels in the 16-pixel toolbar slot.
const glyphSize = 432;
for (const [extension, glyph] of Object.entries(glyphs)) {
  const output = join(buildRoot, extension, "src", "icons");
  mkdirSync(output, { recursive: true });
  const master = execFileSync("magick", [
    "-size",
    `${canvas}x${canvas}`,
    "xc:none",
    "-fill",
    "black",
    "-draw",
    `polygon ${outline}`,
    "(",
    "+size",
    "-background",
    "none",
    "-fill",
    "white",
    "-font",
    font,
    "-pointsize",
    `${canvas}`,
    `label:${glyph}`,
    "-trim",
    "+repage",
    "-resize",
    `${glyphSize}x${glyphSize}`,
    ")",
    "-gravity",
    "center",
    "-compose",
    "over",
    "-composite",
    "PNG32:-",
  ]);

  for (const size of [16, 32, 48, 128]) {
    execFileSync(
      "magick",
      [
        "png:-",
        "-scale",
        `${size}x${size}`,
        `PNG32:${join(output, `icon_${size}.png`)}`,
      ],
      { input: master },
    );
  }
}
