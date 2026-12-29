lib:
let
  tuning = {
    lightSurfaceSteps = [
      0.02
      0.05
      0.10
      0.16
      0.66
      0.72
    ];
    darkSurfaceSteps = [
      0.02
      0.04
      0.08
      0.16
      0.32
      0.64
    ];
    darkTint = {
      base = 0.03;
      slope = 0.2;
      maximum = 0.16;
    };
    diffTint = 0.25;
    diffLightnessStep = 0.06;
    achromaticCutoff = 0.01;
    luminanceWeights = [
      0.2126
      0.7152
      0.0722
    ];
    lightnessThreshold = 0.5;
    hueTurn = 1.0;
    hueWrap = 0.5;
    hueChannelOffset = 1.0 / 3.0;
    hueSixth = 1.0 / 6.0;
    hueHalf = 0.5;
    hueTwoThirds = 2.0 / 3.0;
  };

  surfaceNames = [
    "surface0"
    "surface1"
    "surface2"
    "surface3"
    "surface4"
    "surface5"
  ];

  min2 = a: b: if a < b then a else b;
  max2 = a: b: if a > b then a else b;

  parseColor =
    color:
    let
      hex = lib.removePrefix "#" color;
    in
    if builtins.match "^[0-9a-fA-F]{6}$" hex == null then
      throw "invalid RGB color: ${color}"
    else
      [
        ((lib.fromHexString (builtins.substring 0 2 hex)) / 255.0)
        ((lib.fromHexString (builtins.substring 2 2 hex)) / 255.0)
        ((lib.fromHexString (builtins.substring 4 2 hex)) / 255.0)
      ];

  toHexByte =
    n:
    let
      clamped =
        if n < 0 then
          0
        else if n > 255 then
          255
        else
          n;
      hex = lib.toLower (lib.toHexString clamped);
    in
    if builtins.stringLength hex == 1 then "0${hex}" else hex;

  formatColor =
    rgb: "#" + lib.concatMapStrings (channel: toHexByte (builtins.floor (channel * 255.0 + 0.5))) rgb;

  rgbToHsl =
    rgb:
    let
      r = builtins.elemAt rgb 0;
      g = builtins.elemAt rgb 1;
      b = builtins.elemAt rgb 2;
      max = max2 r (max2 g b);
      min = min2 r (min2 g b);
      lightness = (max + min) / 2.0;
    in
    if max == min then
      {
        h = 0.0;
        s = 0.0;
        l = lightness;
      }
    else
      let
        delta = max - min;
        saturation = if lightness > 0.5 then delta / (2.0 - max - min) else delta / (max + min);
        hue =
          if max == r then
            ((g - b) / delta + (if g < b then 6.0 else 0.0)) / 6.0
          else if max == g then
            ((b - r) / delta + 2.0) / 6.0
          else
            ((r - g) / delta + 4.0) / 6.0;
      in
      {
        h = hue;
        s = saturation;
        l = lightness;
      };

  hslChannel =
    p: q: t0:
    let
      t =
        if t0 < 0.0 then
          t0 + tuning.hueTurn
        else if t0 > tuning.hueTurn then
          t0 - tuning.hueTurn
        else
          t0;
    in
    if t < tuning.hueSixth then
      p + (q - p) * 6.0 * t
    else if t < tuning.hueHalf then
      q
    else if t < tuning.hueTwoThirds then
      p + (q - p) * 6.0 * (tuning.hueTwoThirds - t)
    else
      p;

  hslToRgb =
    hsl:
    let
      q = if hsl.l < 0.5 then hsl.l * (1.0 + hsl.s) else hsl.l + hsl.s - hsl.l * hsl.s;
      p = 2.0 * hsl.l - q;
    in
    [
      (hslChannel p q (hsl.h + tuning.hueChannelOffset))
      (hslChannel p q hsl.h)
      (hslChannel p q (hsl.h - tuning.hueChannelOffset))
    ];

  isLightRgb =
    rgb:
    (
      (builtins.elemAt rgb 0) * (builtins.elemAt tuning.luminanceWeights 0)
      + (builtins.elemAt rgb 1) * (builtins.elemAt tuning.luminanceWeights 1)
      + (builtins.elemAt rgb 2) * (builtins.elemAt tuning.luminanceWeights 2)
    ) > tuning.lightnessThreshold;

  isLight = color: isLightRgb (parseColor color);

  surfaceColors =
    bg: accent:
    let
      bgRgb = parseColor bg;
      accentRgb = parseColor accent;
    in
    if isLightRgb bgRgb then
      builtins.listToAttrs (
        lib.imap0 (
          idx: step:
          lib.nameValuePair (builtins.elemAt surfaceNames idx) (
            formatColor (map (channel: channel * (1.0 - step)) bgRgb)
          )
        ) tuning.lightSurfaceSteps
      )
    else
      let
        bgHsl = rgbToHsl bgRgb;
        accentHsl = rgbToHsl accentRgb;
        tintProfile = tuning.darkTint;
      in
      builtins.listToAttrs (
        lib.imap0 (
          idx: amount:
          let
            lightness = min2 1.0 (bgHsl.l + amount);
            tint = min2 tintProfile.maximum (tintProfile.base + amount * tintProfile.slope);
            rawHueDistance = accentHsl.h - bgHsl.h;
            hueDistance =
              if rawHueDistance > tuning.hueWrap then
                rawHueDistance - tuning.hueTurn
              else if rawHueDistance < -tuning.hueWrap then
                rawHueDistance + tuning.hueTurn
              else
                rawHueDistance;
            hsl =
              if bgHsl.s > tuning.achromaticCutoff then
                {
                  h = bgHsl.h + hueDistance * tint;
                  s = min2 1.0 (bgHsl.s + (accentHsl.s - bgHsl.s) * tint);
                  l = lightness;
                }
              else
                {
                  inherit (bgHsl) h s;
                  l = lightness;
                };
          in
          lib.nameValuePair (builtins.elemAt surfaceNames idx) (formatColor (hslToRgb hsl))
        ) tuning.darkSurfaceSteps
      );

  diffBackground =
    bgHsl: bgLight: accent:
    let
      accentHsl = rgbToHsl (parseColor accent);
      lightness =
        if bgLight then
          max2 0.0 (bgHsl.l - tuning.diffLightnessStep)
        else
          min2 1.0 (bgHsl.l + tuning.diffLightnessStep);
      saturation = min2 1.0 (bgHsl.s + (accentHsl.s - bgHsl.s) * tuning.diffTint);
    in
    formatColor (hslToRgb {
      h = accentHsl.h;
      s = saturation;
      l = lightness;
    });

  diffBackgrounds =
    bg: red: green:
    let
      bgRgb = parseColor bg;
      bgHsl = rgbToHsl bgRgb;
      bgLight = isLightRgb bgRgb;
    in
    {
      diff_red_bg = diffBackground bgHsl bgLight red;
      diff_green_bg = diffBackground bgHsl bgLight green;
    };

  # x^2.4 = x^2 * (x^(1/5))^2 for x in (0, 1]
  fifthRoot = x: builtins.foldl' (y: _: (4.0 * y + x / (y * y * y * y)) / 5.0) 1.0 (lib.range 1 16);

  pow24 =
    x:
    let
      r = fifthRoot x;
    in
    x * x * r * r;

  relativeLuminance =
    rgb:
    builtins.foldl' (acc: x: acc + x) 0.0 (
      lib.zipListsWith (
        channel: weight:
        let
          linear = if channel <= 0.04045 then channel / 12.92 else pow24 ((channel + 0.055) / 1.055);
        in
        linear * weight
      ) rgb tuning.luminanceWeights
    );

  contrast =
    first: second:
    let
      hi = max2 first second;
      lo = min2 first second;
    in
    (hi + 0.05) / (lo + 0.05);

  # Keep the palette color when it is readable; otherwise move only its HSL lightness
  # toward the contrasting end. Leave a small margin for rounding to hex.
  readableLightness =
    color: surface: target:
    let
      background = relativeLuminance surface;
      minimumContrast = 4.55;
    in
    if contrast (relativeLuminance (hslToRgb color)) background >= minimumContrast then
      color.l
    else
      (builtins.foldl'
        (
          state: _:
          let
            middle = (state.from + state.to) / 2.0;
            sample = hslToRgb (color // { l = middle; });
          in
          if contrast (relativeLuminance sample) background >= minimumContrast then
            state // { to = middle; }
          else
            state // { from = middle; }
        )
        {
          from = color.l;
          to = target;
        }
        (lib.range 1 12)
      ).to;

  # OpenCode reads 400 for agent indicators and 700 for our quiet focus fill.
  hueScale =
    color: bg: surface:
    let
      hsl = rgbToHsl (parseColor color);
      background = parseColor bg;
      target = if isLightRgb background then 0.0 else 1.0;
      anchor = readableLightness hsl (parseColor surface) target;
      rgb = hslToRgb (hsl // { l = anchor; });
      foregrounds =
        map
          (
            amount:
            let
              lightness = anchor + (target - anchor) * amount;
            in
            formatColor (hslToRgb (hsl // { l = lightness; }))
          )
          [
            0.60
            0.30
            0.15
            0.0
          ];
      backgrounds =
        map (amount: formatColor (lib.zipListsWith (c: b: c + (b - c) * amount) rgb background))
          [
            0.22
            0.44
            0.72
            0.84
            1.0
          ];
    in
    builtins.listToAttrs (
      lib.imap0 (idx: shade: lib.nameValuePair (toString ((idx + 1) * 100)) shade) (
        foregrounds ++ backgrounds
      )
    );

  neutralScale =
    bg: surface:
    let
      rgb = parseColor bg;
      lightness = (rgbToHsl rgb).l;
      gray = formatColor [
        lightness
        lightness
        lightness
      ];
      ink = if isLightRgb rgb then "#404040" else "#bfbfbf";
    in
    hueScale ink gray surface;

  enrich =
    p:
    let
      surfaces = surfaceColors p.bg p.blue;
      diffs = diffBackgrounds p.bg p.red p.green;
    in
    p
    // surfaces
    // diffs
    // {
      isLight = isLightRgb (parseColor p.bg);
    };
in
{
  inherit
    isLight
    surfaceColors
    diffBackgrounds
    hueScale
    neutralScale
    enrich
    ;
}
