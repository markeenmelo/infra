(() => {
  const marked = /NOCTALIA-BEGIN \*\/([\s\S]*?)\/\* NOCTALIA-END/;
  const style = document.createElement("style");
  const apply = (colors) => {
    style.textContent = `:root {${Object.entries(colors)
      .filter(([, hex]) => /^[0-9a-f]{6}$/i.test(hex))
      .map(
        ([key, hex]) =>
          `--spice-${key}: #${hex} !important; --spice-rgb-${key}: ${[0, 2, 4]
            .map((i) => parseInt(hex.slice(i, i + 2), 16))
            .join(",")} !important;`,
      )
      .join(" ")}}`;
    document.head.appendChild(style);
  };
  const colors = /* NOCTALIA-BEGIN */ {
    "text": "{{colors.on_surface.default.hex_stripped}}",
    "subtext": "{{colors.on_surface_variant.default.hex_stripped}}",
    "main": "{{colors.surface.default.hex_stripped}}",
    "main-elevated": "{{colors.surface_container.default.hex_stripped}}",
    "highlight": "{{colors.surface_container_high.default.hex_stripped}}",
    "highlight-elevated": "{{colors.surface_container_highest.default.hex_stripped}}",
    "sidebar": "{{colors.surface_container_low.default.hex_stripped}}",
    "player": "{{colors.surface_container_low.default.hex_stripped}}",
    "card": "{{colors.surface_container.default.hex_stripped}}",
    "shadow": "{{colors.shadow.default.hex_stripped}}",
    "selected-row": "{{colors.on_surface.default.hex_stripped}}",
    "button": "{{colors.primary.default.hex_stripped}}",
    "button-active": "{{colors.primary_fixed_dim.default.hex_stripped}}",
    "button-disabled": "{{colors.outline.default.hex_stripped}}",
    "tab-active": "{{colors.surface_container_high.default.hex_stripped}}",
    "notification": "{{colors.tertiary.default.hex_stripped}}",
    "notification-error": "{{colors.error.default.hex_stripped}}",
    "misc": "{{colors.outline_variant.default.hex_stripped}}"
  } /* NOCTALIA-END */;
  let last = JSON.stringify(colors);
  apply(colors);
  setInterval(async () => {
    try {
      const response = await fetch(`extensions/noctalia.js?${Date.now()}`, { cache: "no-store" });
      const marker = (await response.text()).match(marked)?.[1];
      const next = marker && JSON.stringify(JSON.parse(marker));
      if (next && next !== last) {
        last = next;
        apply(JSON.parse(next));
      }
    } catch {}
  }, 5000);
})();
