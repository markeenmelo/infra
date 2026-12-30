import { readFileSync } from "node:fs";
import hosts from "./hosts.mjs";

const channels = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
const rgb = (hex) => channels(hex).join(", ");
const mix = (a, percent, b) => `color-mix(in srgb, ${a} ${percent}%, ${b})`;

const telegram = (c) => ({
  // Telegram A
  "--color-background": c.surface,
  "--color-background-secondary": c.surface_container,
  "--color-background-secondary-accent": c.surface_container_high,
  "--color-background-sidebar": c.surface_container,
  "--color-background-selected": c.surface_container_high,
  "--color-background-own": c.primary_container,
  "--color-background-own-selected": c.primary_container,
  "--color-chat-hover": c.surface_container_high,
  "--color-text": c.on_surface,
  "--color-text-rgb": rgb(c.on_surface),
  "--color-text-own": c.on_primary_container,
  "--color-text-own-rgb": rgb(c.on_primary_container),
  "--color-text-secondary": c.on_surface_variant,
  "--color-text-secondary-rgb": rgb(c.on_surface_variant),
  "--color-icon-secondary": c.on_surface_variant,
  "--color-text-meta": c.on_surface_variant,
  "--color-text-meta-rgb": rgb(c.on_surface_variant),
  "--color-borders": c.outline_variant,
  "--color-borders-input": c.outline_variant,
  "--color-dividers": c.outline_variant,
  "--color-composer-button": c.on_surface_variant,
  "--color-primary": c.primary,
  "--color-primary-foreground": c.on_primary,
  "--color-primary-shade": c.primary,
  "--color-links": c.primary,
  "--color-error": c.error,
  "--color-error-rgb": rgb(c.error),
  // Telegram K
  "--body-background-color": c.surface,
  "--background-color": c.surface,
  "--surface-color": c.surface,
  "--border-color": c.outline_variant,
  "--primary-color": c.primary,
  "--primary-color-rgb": rgb(c.primary),
  "--primary-text-color": c.on_surface,
  "--secondary-text-color": c.on_surface_variant,
  "--link-color": c.primary,
  "--input-search-background-color": c.surface_container_high,
  "--message-background-color": c.surface_container,
  "--message-out-background-color": c.primary_container,
  "--message-out-primary-color": c.on_primary_container,
});

const discord = (c) => ({
  "--background-base-lowest": c.surface_container_low,
  "--background-base-lower": c.surface,
  "--background-base-low": c.surface_container,
  "--background-surface-high": c.surface_container,
  "--background-surface-higher": c.surface_container_high,
  "--background-surface-highest": c.surface_container_highest,
  "--background-gradient-chat": c.surface,
  "--chat-background-default": c.surface,
  "--channeltextarea-background": c.surface_container,
  "--background-mod-subtle": mix(c.on_surface, 5, "transparent"),
  "--background-mod-muted": mix(c.on_surface, 8, "transparent"),
  "--background-mod-normal": mix(c.on_surface, 12, "transparent"),
  "--background-mod-strong": mix(c.on_surface, 16, "transparent"),
  "--border-subtle": c.outline_variant,
  "--border-muted": c.outline_variant,
  "--border-normal": c.outline_variant,
  "--border-strong": c.outline,
  "--border-focus": c.primary,
  "--text-default": c.on_surface,
  "--text-strong": c.on_surface,
  "--text-subtle": c.on_surface_variant,
  "--text-muted": c.on_surface_variant,
  "--text-link": c.primary,
  "--text-brand": c.primary,
  "--interactive-text-default": c.on_surface_variant,
  "--interactive-text-hover": c.on_surface,
  "--interactive-text-active": c.on_surface,
  "--mention-background": mix(c.primary, 22, "transparent"),
  "--mention-foreground": c.primary,
  "--brand-500": c.primary,
});

const aurral = (c) => ({
  "--aurral-chrome": c.surface_container_low,
  "--aurral-surface": c.surface,
  "--aurral-surface-raised": c.surface_container,
  "--aurral-surface-popover": c.surface_container_high,
  "--aurral-surface-hover": c.surface_container_highest,
  "--aurral-surface-selected": c.surface_container_highest,
  "--aurral-text": c.on_surface,
  "--aurral-text-muted": c.on_surface_variant,
  "--aurral-text-subtle": c.on_surface_variant,
  "--aurral-accent": c.primary,
  "--aurral-accent-contrast": c.on_primary,
  "--aurral-control-on": c.primary,
  "--aurral-control-on-contrast": c.on_primary,
});

const paseo = (c) => ({
  "--colors-surface0": c.surface,
  "--colors-surface1": c.surface_container_low,
  "--colors-surface2": c.surface_container,
  "--colors-surface3": c.surface_container_high,
  "--colors-surface4": c.surface_container_highest,
  "--colors-surface-hover": c.surface_container_high,
  "--colors-surface-selected": c.surface_container_highest,
  "--colors-surface-sidebar": c.surface_container_low,
  "--colors-surface-sidebar-hover": c.surface_container_high,
  "--colors-surface-sidebar-selected": c.surface_container_highest,
  "--colors-surface-workspace": c.surface,
  "--colors-background": c.surface,
  "--colors-popover": c.surface_container,
  "--colors-popover-foreground": c.on_surface,
  "--colors-foreground": c.on_surface,
  "--colors-foreground-muted": c.on_surface_variant,
  "--colors-foreground-extra-muted": c.on_surface_variant,
  "--colors-muted-foreground": c.on_surface_variant,
  "--colors-border": c.outline_variant,
  "--colors-border-accent": c.outline,
  "--colors-accent": c.primary,
  "--colors-accent-bright": c.primary,
  "--colors-accent-foreground": c.on_primary,
  "--colors-primary": c.primary,
  "--colors-primary-foreground": c.on_primary,
  "--colors-ring": c.primary,
  "--colors-destructive": c.error,
});

const hermes = (c) => ({
  "--theme-foreground": c.on_surface,
  "--theme-primary": c.primary,
  "--theme-secondary": c.secondary_container,
  "--theme-accent-soft": c.surface_container_high,
  "--theme-midground": c.primary,
  "--theme-warm": c.tertiary,
  "--theme-background-seed": c.surface,
  "--theme-sidebar-seed": c.surface_container_low,
  "--theme-card-seed": c.surface_container,
  "--theme-elevated-seed": c.surface_container_high,
  "--theme-bubble-seed": c.surface_container_high,
  "--theme-neutral-chrome": c.surface,
  "--theme-neutral-sidebar": c.surface_container_low,
  "--theme-neutral-card": c.surface,
  "--ui-bg-input": c.surface_container,
  "--dt-primary-foreground": c.on_primary,
  "--dt-secondary-foreground": c.on_secondary_container,
  "--dt-accent-foreground": c.on_surface,
  "--dt-border": c.outline_variant,
  "--dt-input": c.outline_variant,
  "--dt-ring": c.primary,
  "--dt-muted": c.surface_container,
  "--dt-midground-foreground": c.on_primary,
  "--dt-destructive": c.error,
  "--dt-destructive-foreground": c.on_error,
  "--dt-sidebar-border": c.outline_variant,
});

const ramp = (name, colour, steps, towards) =>
  Object.fromEntries(
    steps.map((percent, i) => [`${name}-${i + 1}`, mix(colour, percent, towards)]),
  );
const alphas = (name, colour) =>
  Object.fromEntries(
    [10, 20, 30, 40, 50, 60, 70, 80, 90].map((n) => [
      `${name}-alpha-${n}`,
      mix(colour, n, "transparent"),
    ]),
  );

const forgejo = (c) => ({
  "--color-primary": c.primary,
  "--color-primary-contrast": c.on_primary,
  ...ramp("--color-primary-dark", c.primary, [90, 80, 70, 60], c.on_surface),
  ...ramp("--color-primary-light", c.primary, [90, 80, 70, 60, 50, 40, 30], c.surface),
  ...alphas("--color-primary", c.primary),
  "--color-secondary": c.outline_variant,
  ...ramp(
    "--color-secondary-dark",
    c.outline_variant,
    [92, 84, 76, 68, 60, 52, 44, 36, 28, 20, 12, 4, 0],
    c.on_surface,
  ),
  ...ramp("--color-secondary-light", c.outline_variant, [80, 60, 40, 20], c.surface),
  ...alphas("--color-secondary", c.outline_variant),
  "--color-secondary-bg": c.surface_container_high,
  "--color-body": c.surface,
  "--color-box-header": c.surface_container_high,
  "--color-box-body": c.surface_container_low,
  "--color-box-body-highlight": c.surface_container_high,
  "--color-text-dark": c.on_surface,
  "--color-text": c.on_surface,
  "--color-text-focus": c.on_surface,
  "--color-text-light": c.on_surface,
  "--color-text-light-1": c.on_surface_variant,
  "--color-text-light-2": c.on_surface_variant,
  "--color-text-light-3": c.on_surface_variant,
  "--color-footer": c.surface_container_low,
  "--color-timeline": c.outline_variant,
  "--color-input-text": c.on_surface,
  "--color-input-background": c.surface_container,
  "--color-input-toggle-background": c.surface_container_highest,
  "--color-input-border": c.outline_variant,
  "--color-input-border-hover": c.outline,
  "--color-header-wrapper": c.surface,
  "--color-nav-bg": c.surface_container_low,
  "--color-nav-hover-bg": c.surface_container_high,
  "--color-hover": c.surface_container_highest,
  "--color-active": c.surface_container_highest,
  "--color-menu": c.surface_container,
  "--color-card": c.surface_container,
  "--fancy-card-bg": c.surface_container,
  "--fancy-card-border": c.outline_variant,
  "--color-markup-code-block": c.surface_container,
  "--color-markup-code-inline": c.surface_container_high,
  "--color-button": c.surface_container_high,
  "--color-code-bg": c.surface_container_low,
  "--color-expand-button": c.surface_container_high,
  "--color-editor-line-highlight": c.surface_container_high,
  "--color-label-text": c.on_surface,
  "--color-label-bg": c.surface_container_highest,
  "--color-label-hover-bg": c.outline_variant,
  "--color-label-active-bg": c.outline_variant,
  "--color-label-bg-alt": c.outline_variant,
  "--color-selection-bg": c.primary,
  "--color-selection-fg": c.on_primary,
});

const miniflux = (c) => ({
  "--body-color": c.on_surface,
  "--body-background": c.surface,
  "--hr-border-color": c.outline_variant,
  "--title-color": c.on_surface,
  "--link-color": c.primary,
  "--link-focus-color": c.on_surface,
  "--link-hover-color": c.on_surface,
  "--link-visited-color": c.secondary,
  "--header-list-border-color": c.outline_variant,
  "--header-link-color": c.on_surface,
  "--header-link-focus-color": c.primary,
  "--header-link-hover-color": c.primary,
  "--header-active-link-color": c.primary,
  "--page-header-title-color": c.on_surface,
  "--page-header-title-border-color": c.outline_variant,
  "--logo-color": c.on_surface,
  "--logo-hover-color-span": c.primary,
  "--table-border-color": c.outline_variant,
  "--table-th-background": c.surface_container_high,
  "--table-th-color": c.on_surface,
  "--table-tr-hover-background-color": c.surface_container_high,
  "--table-tr-hover-color": c.on_surface,
  "--button-primary-border-color": c.primary,
  "--button-primary-background": c.primary,
  "--button-primary-color": c.on_primary,
  "--button-primary-focus-border-color": c.outline,
  "--button-primary-focus-background": mix(c.primary, 85, c.on_surface),
  "--input-border": `1px solid ${c.outline_variant}`,
  "--input-background": c.surface_container,
  "--input-color": c.on_surface,
  "--input-placeholder-color": c.on_surface_variant,
  "--input-focus-color": c.on_surface,
  "--input-focus-border-color": c.primary,
  "--input-focus-box-shadow": "none",
  "--alert-color": c.on_surface,
  "--alert-background-color": c.surface_container,
  "--alert-border-color": c.outline_variant,
  "--alert-success-color": c.on_surface,
  "--alert-success-background-color": c.surface_container,
  "--alert-success-border-color": c.primary,
  "--alert-error-color": c.on_surface,
  "--alert-error-background-color": mix(c.error, 20, c.surface),
  "--alert-error-border-color": c.error,
  "--alert-info-color": c.on_surface,
  "--alert-info-background-color": c.surface_container,
  "--alert-info-border-color": c.outline_variant,
  "--panel-background": c.surface_container,
  "--panel-border-color": c.outline_variant,
  "--panel-color": c.on_surface,
  "--pagination-link-color": c.primary,
  "--pagination-border-color": c.outline_variant,
  "--category-color": c.on_surface,
  "--category-background-color": c.surface_container_high,
  "--category-border-color": c.outline_variant,
  "--category-link-color": c.on_surface_variant,
  "--category-link-hover-color": c.primary,
  "--item-border-color": c.outline_variant,
  "--item-status-read-title-link-color": c.on_surface_variant,
  "--item-status-read-title-focus-color": c.primary,
  "--item-meta-focus-color": c.primary,
  "--item-meta-li-color": c.on_surface_variant,
  "--current-item-border-color": c.primary,
  "--current-item-box-shadow": "none",
  "--entry-header-border-color": c.outline_variant,
  "--entry-header-title-link-color": c.on_surface,
  "--entry-content-color": c.on_surface,
  "--entry-content-code-color": c.on_surface,
  "--entry-content-code-background": c.surface_container_high,
  "--entry-content-code-border-color": c.outline_variant,
  "--entry-content-quote-color": c.on_surface_variant,
  "--entry-content-abbr-border-color": c.outline,
  "--entry-content-aside-border-color": c.outline,
  "--entry-enclosure-border-color": c.outline_variant,
  "--parsing-error-color": c.on_surface,
  "--feed-parsing-error-background-color": mix(c.error, 20, c.surface),
  "--feed-parsing-error-border-color": c.error,
  "--feed-has-unread-background-color": c.surface_container_low,
  "--feed-has-unread-border-color": c.primary,
  "--category-has-unread-background-color": c.surface_container_low,
  "--category-has-unread-border-color": c.primary,
  "--keyboard-shortcuts-li-color": c.on_surface_variant,
  "--counter-color": c.on_surface_variant,
});

const jellyfin = (c) => ({
  "--jf-palette-primary-main": c.primary,
  "--jf-palette-primary-mainChannel": rgb(c.primary).replaceAll(",", ""),
  "--jf-palette-primary-dark": mix(c.primary, 85, c.on_surface),
  "--jf-palette-primary-light": mix(c.primary, 85, c.on_surface),
  "--jf-palette-primary-contrastText": c.on_primary,
  "--jf-palette-secondary-main": c.primary,
  "--jf-palette-secondary-contrastText": c.on_primary,
  "--jf-palette-background-default": c.surface,
  "--jf-palette-background-paper": c.surface_container,
  "--jf-palette-background-paperChannel": rgb(c.surface_container).replaceAll(",", ""),
  "--jf-palette-text-primary": c.on_surface,
  "--jf-palette-text-secondary": c.on_surface_variant,
  "--jf-palette-divider": c.outline_variant,
  "--jf-palette-AppBar-defaultBg": c.surface_container_low,
  "--jf-palette-AppBar-transparentBg": mix(c.surface, 60, "transparent"),
  "--jf-palette-Button-inheritContainedBg": c.surface_container_high,
  "--jf-palette-Button-inheritContainedHoverBg": c.surface_container_highest,
  "--jf-palette-FilledInput-bg": c.surface_container,
  "--jf-palette-FilledInput-borderColor": c.outline_variant,
  "--jf-palette-SnackbarContent-bg": c.surface_container_highest,
  "--jf-palette-SnackbarContent-color": c.on_surface,
  "--jf-palette-error-main": c.error,
  "--jf-palette-error-contrastText": c.on_error,
});

const jellyfinRules = (c) => `
.collapseContent, .formDialogHeader:not(.formDialogHeader-clear), .formDialogFooter:not(.formDialogFooter-clear),
.paperList, .visualCardBox, .cardBox:not(.visualCardBox) .cardPadder {
  background-color: ${c.surface_container} !important;
}
.cardPadder .cardImageIcon { color: ${c.on_surface_variant} !important; }
* { scrollbar-color: ${c.outline_variant} transparent !important; }`;

const grafanaRules = (c) => `
body, [class*="-dashboard-controls"], [class*="input-input"], [class*="input-wrapper"] {
  background-color: ${c.surface} !important;
  color: ${c.on_surface} !important;
}
header, [data-testid="data-testid navigation mega-menu"], [data-testid="data-testid Sidebar container"],
[class*="page-wrapper-pri"], [data-testid*="Panel header"], [data-viz-panel-key] section {
  background-color: ${c.surface_container_low} !important;
  border-color: ${c.outline_variant} !important;
}
[class*="toolbar-button"], [role="menu"], [role="listbox"], [role="dialog"], [role="tooltip"] {
  background-color: ${c.surface_container_high} !important;
  color: ${c.on_surface} !important;
  border-color: ${c.outline_variant} !important;
}
h1, h2, h3, h4, h5, h6 { color: ${c.on_surface} !important; }
:focus-visible { outline-color: ${c.primary} !important; }
* { scrollbar-color: ${c.outline_variant} transparent; }`;

const named = (prefix, groups) =>
  Object.fromEntries(
    groups.flatMap(([colour, names]) => names.split(" ").map((name) => [`${prefix}${name}`, colour])),
  );

const arr = (c) =>
  named("--", [
    [c.surface, "pageBackground paper modalBackgroundColor popoverBodyBackgroundColor chartBackgroundColor"],
    [
      c.surface_container_low,
      "paperWarm sidebarBackgroundColor pageHeaderBackgroundColor pageHeaderAccentColor toolbarBackgroundColor pageFooterBackground pageFooterBackgroud movieBackgroundColor addMovieBackgroundColor seriesBackgroundColor addSeriesBackgroundColor seasonBackgroundColor episodesBackgroundColor logEventsBackgroundColor calendarBackgroundColor popoverArrowBorderColor",
    ],
    [
      c.surface_container,
      "paperCard cardBackgroundColor cardAlternateBackgroundColor cardCenterBackgroundColor inputBackgroundColor inputReadOnlyBackgroundColor searchInputBackgroundColor searchInputFocusBackgroundColor pageHeaderSearchBackgroundColor pageHeaderSearchFocusBackgroundColor defaultBackgroundColor searchIconContainerBackgroundColor collapseButtonBackgroundColor calendarTodayBackgroundColor",
    ],
    [
      c.surface_container_high,
      "sidebarActiveBackgroundColor toolbarMenuItemBackgroundColor popoverTitleBackgroundColor defaultButtonBackgroundColor inputHoverBackgroundColor inputSelectedBackgroundColor tableRowHoverBackgroundColor progressBarBackgroundColor pageHeaderHoverBackgroundColor pageHeaderSearchHoverBackgroundColor",
    ],
    [
      c.surface_container_highest,
      "toolbarMenuItemHoverBackgroundColor menuItemHoverBackgroundColor defaultHoverBackgroundColor scrollbarBackgroundColor",
    ],
    [
      c.on_surface,
      "textColor defaultColor ink inkSoft sidebarColor toolbarColor menuItemColor defaultButtonTextColor pageHeaderColor pageHeaderBrandColor alertDangerColor alertInfoColor alertSuccessColor alertWarningColor iconButtonHoverColor iconButtonHoverLightColor defaultLinkHoverColor progressBarBackTextColor",
    ],
    [
      c.on_surface_variant,
      "inkMuted inkFaint dimColor helpTextColor disabledColor toolbarLabelColor pageHeaderMutedColor pageHeaderSearchFocusPlaceholderColor calendarTextDim calendarTextDimAlternate modalCloseButtonHoverColor scrollbarHoverBackgroundColor disabledInputColor",
    ],
    [
      c.outline_variant,
      "hairline borderColor inputBorderColor defaultBorderColor popoverTitleBorderColor pageHeaderBorderColor calendarBorderColor cardShadowColor",
    ],
    [c.outline, "hairlineStrong defaultHoverBorderColor"],
    [
      c.primary,
      "accent accentDeep accentGlow selectedColor themeBlue themeAlternateBlue sonarrBlue linkColor linkHoverColor menuItemHoverColor toobarButtonHoverColor toobarButtonSelectedColor toolbarButtonHoverColor inputFocusBorderColor primaryBackgroundColor primaryBorderColor sliderAccentColor infoColor",
    ],
    [mix(c.primary, 85, c.on_surface), "primaryHoverBackgroundColor primaryHoverBorderColor"],
    [mix(c.primary, 40, "transparent"), "inputFocusBoxShadowColor"],
    [c.on_primary, "primaryButtonColor"],
  ]);

const servarr = (c) => ({ ...arr(c), "--primaryColor": c.primary });

const arrRules = (c) => `
[class*="PageHeader-header"] { --white: ${c.on_surface} !important; }`;

const actual = (c) =>
  named("--color-", [
    [
      c.surface,
      "pageBackground pageBackgroundTopLeft pageBackgroundBottomRight pageBackgroundLineTop pageBackgroundLineMid pageBackgroundLineBottom mobilePageBackground budgetOtherMonth",
    ],
    [c.surface_container_low, "tableBackground sidebarBackground mobileNavBackground calendarBackground pillBackgroundLight"],
    [
      c.surface_container,
      "cardBackground modalBackground menuBackground menuAutoCompleteBackground formInputBackground buttonNormalBackground calendarItemBackground pillBackground",
    ],
    [
      c.surface_container_high,
      "tableHeaderBackground tableRowHeaderBackground tableRowBackgroundHover sidebarItemBackgroundHover formInputBackgroundSelected",
    ],
    [c.surface_container_highest, "menuItemBackgroundHover menuAutoCompleteBackgroundHover checkboxToggleBackground"],
    [
      c.on_surface,
      "pageText pageTextDark tableText tableRowHeaderText menuItemText menuAutoCompleteText sidebarItemText sidebarBudgetName sidebarHeaderText formInputText buttonNormalText calendarText pillText reportsLabel",
    ],
    [
      c.on_surface_variant,
      "pageTextLight pageTextSubdued tableTextLight tableTextSubdued tableTextInactive tableHeaderText numberNeutral sidebarTextSubdued sidebarTextMuted settingsCardTextSubdued formInputTextPlaceholder formInputTextPlaceholderSelected mobileNavItem buttonNormalDisabledText",
    ],
    [
      c.outline_variant,
      "tableBorder tableBorderSeparator modalBorder menuBorder formInputBorder buttonNormalBorder pillBorder pillBorderDark cardShadow",
    ],
    [
      c.primary,
      "accent pageTextLink pageTextLinkLight sidebarItemTextSelected sidebarItemAccentSelected buttonPrimaryBackground buttonPrimaryBorder formInputBorderSelected checkboxBackgroundSelected checkboxBorderSelected menuAutoCompleteTextHover mobileNavItemSelected",
    ],
    [mix(c.primary, 85, c.on_surface), "buttonPrimaryBackgroundHover"],
    [c.on_primary, "buttonPrimaryText buttonPrimaryTextHover"],
  ]);

const homeAssistant = (c) => ({
  ...Object.fromEntries(
    ["05", 10, 20, 30, 40, 50, 60, 70, 80, 90, 95].map((n) => [
      `--ha-color-primary-${n}`,
      n <= 40 ? mix(c.primary, n * 2.5, "black") : mix(c.primary, Math.round((100 - n) / 0.6), "white"),
    ]),
  ),
  ...named("--", [
    [
      c.surface,
      "primary-background-color lovelace-background ha-color-surface-lower app-header-background-color",
    ],
    [
      c.surface_container_low,
      "sidebar-background-color ha-color-surface-low table-row-alternative-background-color",
    ],
    [
      c.surface_container,
      "card-background-color ha-card-background ha-color-surface-default ha-dialog-surface-background input-fill-color ha-color-form-background",
    ],
    [
      c.surface_container_high,
      "secondary-background-color ha-color-form-background-hover ha-color-fill-neutral-quiet-resting ha-color-fill-neutral-quiet-hover",
    ],
    [c.surface_container_highest, "ha-color-fill-neutral-normal-resting ha-color-fill-neutral-normal-hover"],
    [
      c.on_surface,
      "primary-text-color ha-color-text-primary ha-color-on-surface-default sidebar-text-color app-header-text-color input-ink-color",
    ],
    [
      c.on_surface_variant,
      "secondary-text-color ha-color-text-secondary sidebar-icon-color input-label-ink-color state-icon-color ha-color-on-neutral-quiet ha-color-on-neutral-normal",
    ],
    [
      c.outline_variant,
      "divider-color ha-card-border-color outline-color input-idle-line-color ha-color-border-neutral-quiet ha-color-border-neutral-normal scrollbar-thumb-color",
    ],
    [
      c.primary,
      "primary-color accent-color light-primary-color sidebar-selected-text-color sidebar-selected-icon-color ha-color-text-link ha-color-fill-primary-loud-resting ha-color-focus",
    ],
    [c.on_primary, "text-primary-color ha-color-on-primary-loud"],
    [rgb(c.primary), "rgb-primary-color rgb-accent-color"],
    [rgb(c.on_surface), "rgb-primary-text-color"],
    [rgb(c.on_surface_variant), "rgb-secondary-text-color"],
    [rgb(c.surface_container), "rgb-card-background-color"],
  ]),
});

const authelia = (c) =>
  named("--", [
    [c.surface, "background"],
    [c.surface_container, "card popover"],
    [c.surface_container_high, "accent muted"],
    [
      c.on_surface,
      "foreground card-foreground popover-foreground accent-foreground custom-icon custom-loading-bar",
    ],
    [c.on_surface_variant, "muted-foreground"],
    [c.outline_variant, "border input divider"],
    [c.primary, "primary ring"],
    [c.on_primary, "primary-foreground"],
    [c.error, "destructive"],
    [c.on_error, "destructive-foreground"],
  ]);

const opencloud = (c) =>
  Object.fromEntries([
    ...Object.entries(c).map(([role, colour]) => [
      `--oc-role-${role.replaceAll("_", "-")}`,
      colour,
    ]),
    ["--oc-role-chrome", c.surface_container_low],
    ["--oc-role-on-chrome", c.on_surface],
    ["--oc-role-surface-tint", c.primary],
  ]);

const mealie = (c) =>
  named("--v-theme-", [
    [rgb(c.surface), "background"],
    [rgb(c.surface_container), "surface"],
    [rgb(c.surface_container_high), "surface-light surface-bright"],
    [rgb(c.on_surface_variant), "surface-variant"],
    [rgb(c.surface), "on-surface-variant"],
    [rgb(c.on_surface), "on-background on-surface on-surface-light on-surface-bright"],
    [rgb(c.primary), "primary accent"],
    [rgb(c.on_primary), "on-primary on-accent"],
    [rgb(c.primary_container), "primary-darken-1"],
    [rgb(c.on_primary_container), "on-primary-darken-1"],
    [rgb(c.secondary), "secondary"],
    [rgb(c.on_secondary), "on-secondary"],
    [rgb(c.error), "error"],
    [rgb(c.on_error), "on-error"],
  ]);

const homepageRules = (c) =>
  "#__next { background-color: transparent !important; }" +
  readFileSync(new URL("./homepage.css", import.meta.url), "utf8").replace(
    /var\(--shelltint-([a-z-]+)\)/g,
    (_, role) => c[role.replaceAll("-", "_")],
  );

const isDark = (c) => Math.max(...channels(c.surface)) < 128;
const beforeInvert = (hex) => {
  const [r, g, b] = channels(hex);
  const luma = 2 * (0.213 * r + 0.715 * g + 0.072 * b);
  return `rgb(${[r, g, b].map((v) => Math.round(Math.min(255, Math.max(0, 255 - luma + v)))).join(", ")})`;
};

const blackboard = (c) => ({
  "--bb-theme-primary-color": isDark(c) ? beforeInvert(c.primary) : c.primary,
});

const blackboardChrome =
  'header[class*="makeStylesheader-"], [class*="makeStylestoolbar-"], [class*="makeStylescourseBanner-"]';
const blackboardRules = (c) => `
@media screen {
  :root { background-color: #fff !important; }
  :root::after {
    content: "" !important;
    position: fixed !important;
    inset: 0 !important;
    z-index: 2147483647 !important;
    pointer-events: none !important;
    mix-blend-mode: multiply !important;
    background-color: ${isDark(c) ? beforeInvert(c.surface) : c.surface} !important;
  }${
    isDark(c)
      ? `
  :root,
  :is(img, video, canvas, iframe, .MuiBackdrop-root, ${blackboardChrome}, [style*="background-image"]) {
    filter: invert(1) hue-rotate(180deg) !important;
  }
  :is(${blackboardChrome}, [style*="background-image"]) :is(img, video, canvas, iframe, ${blackboardChrome}, [style*="background-image"]) {
    filter: none !important;
  }
  :is(${blackboardChrome}) {
    --bb-theme-primary-color: ${c.primary} !important;
  }
  :is(${blackboardChrome}) .themed-background-primary-fill { color: ${c.on_primary} !important; }`
      : ""
  }
}`;

const variables = {
  telegram,
  discord,
  aurral,
  paseo,
  hermes,
  forgejo,
  miniflux,
  jellyfin,
  grafana: () => ({}),
  sonarr: arr,
  radarr: servarr,
  prowlarr: servarr,
  actual,
  homeassistant: homeAssistant,
  authelia,
  opencloud,
  mealie,
  start: () => ({}),
  blackboard,
};
const rules = { jellyfin: jellyfinRules, grafana: grafanaRules, start: homepageRules, blackboard: blackboardRules, sonarr: arrRules, radarr: arrRules, prowlarr: arrRules };
const selectors = { mealie: ', [class*="v-theme--"]' };

export const siteStyles = (colours) =>
  Object.entries(variables).map(([id, of]) => ({
    id,
    name: id[0].toUpperCase() + id.slice(1),
    blocks: [
      {
        matchers: [{ t: "domain", v: hosts[id] }],
        css: `:root, :root body${selectors[id] ?? ""} {\n${Object.entries(of(colours))
          .map(([name, value]) => `  ${name}: ${value} !important;`)
          .join("\n")}\n}${rules[id]?.(colours) ?? ""}`,
      },
    ],
  }));
