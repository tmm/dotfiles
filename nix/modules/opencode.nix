{ lib, ... }:
let
  colors = import ./colors.nix;

  hexDigits = lib.stringToCharacters "0123456789abcdef";
  hexValues = lib.listToAttrs (
    lib.imap0 (i: c: {
      name = c;
      value = i;
    }) hexDigits
  );
  hexDigit = c: hexValues.${lib.toLower c};

  # Parse a #rrggbb color into [ r g b ].
  parseHex =
    value:
    let
      chars = lib.stringToCharacters (lib.removePrefix "#" value);
      byte =
        offset:
        let
          i = offset * 2;
        in
        hexDigit (builtins.elemAt chars i) * 16 + hexDigit (builtins.elemAt chars (i + 1));
    in
    [
      (byte 0)
      (byte 1)
      (byte 2)
    ];

  toHex =
    n:
    let
      high = builtins.div n 16;
      low = n - high * 16;
    in
    "${builtins.elemAt hexDigits high}${builtins.elemAt hexDigits low}";

  # Mix two colors in sRGB. `amount` is how far to move from `from` to `to`.
  mix =
    from: to: amount:
    let
      a = parseHex from;
      b = parseHex to;
      channel =
        i:
        let
          value = builtins.elemAt a i * (1.0 - amount) + builtins.elemAt b i * amount;
          rounded = builtins.floor (value + 0.5);
          clamped =
            if rounded < 0 then
              0
            else if rounded > 255 then
              255
            else
              rounded;
        in
        toHex clamped;
    in
    "#${channel 0}${channel 1}${channel 2}";

  # OpenCode hue scales run from light (100) to dark (900) in dark mode and
  # from dark (100) to light (900) in light mode. Anchor each hue at step 400
  # so `$hue.<name>.400` is the exact color from colors.nix.
  mkHueScale =
    mode: palette: color:
    let
      lowMix = if mode == "dark" then palette.white else palette.foreground;
      highMix = palette.background;
    in
    {
      "100" = mix color lowMix 0.55;
      "200" = mix color lowMix 0.35;
      "300" = mix color lowMix 0.18;
      "400" = color;
      "500" = mix color highMix 0.18;
      "600" = mix color highMix 0.34;
      "700" = mix color highMix 0.50;
      "800" = mix color highMix 0.68;
      "900" = mix color highMix 0.84;
    };

  mkGrayScale =
    mode: palette:
    if mode == "dark" then
      {
        "100" = palette.foreground;
        "200" = mix palette.foreground palette.brightBlack 0.25;
        "300" = mix palette.foreground palette.brightBlack 0.50;
        "400" = mix palette.foreground palette.brightBlack 0.75;
        "500" = palette.brightBlack;
        "600" = mix palette.brightBlack palette.black (1.0 / 3.0);
        "700" = mix palette.brightBlack palette.black (2.0 / 3.0);
        "800" = palette.black;
        "900" = palette.background;
      }
    else
      {
        "100" = palette.foreground;
        "200" = palette.black;
        "300" = mix palette.black palette.white 0.50;
        "400" = palette.white;
        "500" = palette.brightBlack;
        "600" = mix palette.brightBlack palette.background 0.25;
        "700" = mix palette.brightBlack palette.background 0.50;
        "800" = mix palette.brightBlack palette.background 0.75;
        "900" = palette.background;
      };

  mkMode = mode: palette: {
    hue = {
      gray = mkGrayScale mode palette;
      red = mkHueScale mode palette palette.red;
      orange = mkHueScale mode palette palette.orange;
      yellow = mkHueScale mode palette palette.yellow;
      green = mkHueScale mode palette palette.green;
      cyan = mkHueScale mode palette palette.cyan;
      blue = mkHueScale mode palette palette.blue;
      purple = mkHueScale mode palette palette.magenta;
      accent = "$hue.purple";
      interactive = "$hue.blue";
      neutral = "$hue.gray";
    };
  };

  theme = {
    "$schema" = "https://opencode.ai/theme.json";
    base = {
      categorical = [
        "blue"
        "purple"
        "green"
        "orange"
        "red"
      ];
      text = {
        base = "$hue.neutral.200";
        muted = "$hue.neutral.500";
        faint = "$hue.neutral.600";
        selection = "$hue.interactive.300";
        action = {
          primary = {
            base = "$text.base";
            "$hovered" = "$hue.interactive.300";
            "$focused" = "$text.base";
            "$pressed" = "$hue.interactive.400";
            "$selected" = "$hue.interactive.400";
            "$disabled" = "$hue.neutral.500";
          };
          secondary = {
            base = "$text.muted";
            "$hovered" = "$text.base";
            "$focused" = "$text.base";
            "$disabled" = "$hue.neutral.600";
          };
          destructive = {
            base = "$hue.red.400";
            "$hovered" = "$hue.red.300";
            "$disabled" = "$hue.neutral.600";
          };
        };
        formfield = {
          base = "$text.base";
          "$hovered" = "$hue.interactive.300";
          "$focused" = "$hue.interactive.400";
          "$pressed" = "$hue.interactive.400";
          "$selected" = "$hue.interactive.400";
          "$disabled" = "$hue.neutral.600";
        };
        feedback = {
          error = {
            base = "$hue.red.400";
            muted = "$hue.neutral.500";
          };
          warning = {
            base = "$hue.orange.400";
            muted = "$hue.neutral.500";
          };
          success = {
            base = "$hue.green.400";
            muted = "$hue.neutral.500";
          };
          info = {
            base = "$hue.cyan.400";
            muted = "$hue.neutral.500";
          };
        };
      };
      background = {
        base = "$hue.neutral.900";
        selection = "$hue.interactive.800";
        raised = {
          base = "$hue.neutral.800";
          high = "$hue.neutral.700";
          max = "$hue.neutral.600";
        };
        action = {
          primary = {
            base = "transparent";
            "$hovered" = "$hue.neutral.800";
            "$focused" = "$hue.interactive.800";
            "$pressed" = "$hue.neutral.700";
            "$selected" = "$hue.interactive.800";
            "$disabled" = "$hue.neutral.900";
          };
          secondary = {
            base = "transparent";
            "$hovered" = "$hue.neutral.800";
            "$focused" = "$hue.neutral.700";
            "$disabled" = "$hue.neutral.900";
          };
          destructive = {
            base = "$hue.red.400";
            "$hovered" = "$hue.red.300";
            "$disabled" = "$hue.red.800";
          };
        };
        formfield = {
          base = "$hue.neutral.800";
          "$hovered" = "$hue.neutral.700";
          "$focused" = "$hue.interactive.800";
          "$pressed" = "$hue.neutral.700";
          "$selected" = "$hue.interactive.800";
          "$disabled" = "$hue.neutral.800";
        };
        feedback = {
          error = {
            base = "$hue.neutral.900";
          };
          warning = {
            base = "$hue.neutral.900";
          };
          success = {
            base = "$hue.neutral.900";
          };
          info = {
            base = "$hue.neutral.900";
          };
        };
      };
      border = {
        base = "$hue.neutral.600";
      };
      scrollbar = {
        base = "$hue.neutral.500";
      };
      diff = {
        text = {
          added = "$hue.green.400";
          removed = "$hue.red.400";
          context = "$hue.neutral.400";
          hunkHeader = "$hue.cyan.400";
        };
        background = {
          added = "$hue.green.900";
          removed = "$hue.red.900";
          context = "$hue.neutral.900";
        };
        highlight = {
          added = "$hue.green.300";
          removed = "$hue.red.300";
        };
        lineNumber = {
          text = "$hue.neutral.500";
          background = {
            added = "$hue.green.800";
            removed = "$hue.red.800";
          };
        };
      };
      syntax = {
        comment = "$hue.neutral.500";
        keyword = "$hue.accent.400";
        function = "$hue.interactive.400";
        variable = "$hue.red.400";
        string = "$hue.green.400";
        number = "$hue.orange.400";
        type = "$hue.yellow.400";
        operator = "$hue.cyan.400";
        punctuation = "$hue.neutral.400";
      };
      markdown = {
        text = "$hue.neutral.200";
        heading = "$hue.accent.400";
        link = "$hue.interactive.400";
        linkText = "$hue.cyan.400";
        code = "$hue.green.400";
        blockQuote = "$hue.yellow.400";
        emphasis = "$hue.yellow.400";
        strong = "$hue.orange.400";
        horizontalRule = "$hue.neutral.500";
        listItem = "$hue.interactive.400";
        listEnumeration = "$hue.cyan.400";
        image = "$hue.interactive.400";
        imageText = "$hue.cyan.400";
        codeBlock = "$hue.neutral.200";
      };
      "@dialog" = {
        background = {
          base = "$hue.neutral.800";
          action = {
            primary = {
              "$hovered" = "$hue.neutral.700";
            };
            secondary = {
              "$hovered" = "$hue.neutral.700";
            };
          };
        };
      };
    };
    light = mkMode "light" colors.bright;
    dark = mkMode "dark" colors.dark;
  };

  cli = {
    "$schema" = "https://opencode.ai/v2/cli.json";
    animations = true;
    diffs = {
      wrap = "word";
    };
    session = {
      scrollbar = false;
      sidebar = "hide";
      thinking = "show";
    };
    theme = {
      name = "dotfiles";
      mode = "system";
    };
  };
in
{
  xdg.configFile."opencode/themes/dotfiles.json".text = builtins.toJSON theme;
  xdg.configFile."opencode/cli.json" = {
    force = true;
    text = builtins.toJSON cli;
  };
}
