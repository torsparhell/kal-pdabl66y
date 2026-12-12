// Rettelser for nettsteder der Dark Reader trenger hjelp. Kopiert fra Dark Readers
// dynamic-theme-fixes.config (MIT, se vendor/darkreader/LICENSE). Nøkkel = vertsnavn.
// Google Docs tegner teksten på et lerret (canvas), så lerretet snus (invert) i stedet for å fargelegges.
globalThis.TV_MORK_RETTELSER = {
  "docs.google.com": {
    "invert": [
      ".docs-icon",
      ".punch-filmstrip-controls-icon",
      "#docs-editor canvas",
      ".docs-homescreen-icon",
      ".kix-equation-toolbar-icon",
      ".kix-equation-toolbar-palette-icon",
      ".cell-input",
      ".formula-content",
      ".docs-instant-button-bubble-icon-container",
      ".docs-gm .docs-dialog .modal-dialog-title-close::after",
      ".docs-preview-palette-item",
      ".goog-menuitem-checkbox",
      ".goog-dimension-picker-unhighlighted",
      ".goog-dimension-picker-highlighted",
      "#docs-star",
      ".rs-role-icon",
      ".toggle-link-icon",
      ".link-management-drop-down-icon",
      ".vs-icon",
      ".vpc-icon",
      ".docs-analytics-img",
      ".share-butter-copy-icon",
      ".doc-previews-indicator-popover .docs-link-bubble-mime-icon",
      "img[src$=\"googlelogo_dark_clr_74x24px.svg\"]",
      ".exportUnderline",
      ".freebirdMaterialIconIconEl",
      ".quantumWizTogglePapercheckboxCheckMark",
      "#docs-titlebar-share-client-button .scb-button-icon:not([class*=\"white\"])",
      "body[itemtype*=\"PresentationObject\"] #docs-titlebar-share-client-button .scb-button-icon",
      "g.punch-filmstrip-indicator > image",
      ".docs-gm .docos-icon-overflow-three-dots-size",
      ".docs-grille-gm3 .docs-sheet-status-avs .goog-flat-menu-button-dropdown"
    ],
    "css": ".docs-preview-palette-item {\n    border: transparent !important;\n}\n#t-formula-bar-input .cell-input {\n    --darkreader-background-ffffff: white !important;\n    --darkreader-bg--gm3-sys-color-surface: white !important;\n    --darkreader-text--gm3-sys-color-on-surface: #1f1f1f !important;\n    --darkreader-text-1f1f1f: #1f1f1f !important;\n}\n.kix-cursor-caret {\n    border-color: ${black} !important;\n}\n.kix-selection-overlay {\n    background-color: var(--darkreader-selection-background) !important;\n    border: var(--darkreader-selection-background) !important;\n}\n.ia-invite-controls-area {\n    background-color: transparent !important;\n}\n.docs-gm .docs-revisions-switch .apps-ui-material-slide-toggle-thumb {\n    background-color: rgb(43, 46, 48) !important;\n}\n.docs-gm .docs-revisions-switch.apps-ui-material-slide-toggle-container-checked .apps-ui-material-slide-toggle-thumb {\n    background-color: rgb(9, 64, 155) !important;\n}\n.docs-text-ui-cursor-blink {\n    fill: ${black} !important;\n}\n.docs-title-input-label:not([style*=\"pointer-events: auto\"]) > #docs-title-input-label-inner {\n    visibility: hidden !important;\n}\ninput.docs-title-input {\n    background-color: var(--darkreader-neutral-background) !important;\n    color: var(--darkreader-neutral-text) !important;\n}\n.sketchy-text-background + g g rect {\n    fill: var(--darkreader-selection-background) !important;\n}\n.gb_Ha.gb_1a.gb_Nd {\n    background-color: var(--darkreader-neutral-background) !important;\n}\n.docs-material-colorpalette-cell.docs-material-colorpalette-cell-selected .docs-material-colorpalette-colorswatch:not(.docs-material-colorpalette-colorswatch-dark) {\n    background-image: url(data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIxNiIgaGVpZ2h0PSIxNiIgdmlld0JveD0iMCAwIDQ4IDQ4Ij48cGF0aCBkPSJNMTkgMzIuMzQgMTAuNjYgMjRsLTIuODMgMi44M0wxOSAzOGwyNC0yNC0yLjgzLTIuODN6Ii8+PC9zdmc+);\n}",
    "ignoreInlineStyle": [
      ".cell-input",
      ".cell-input > span",
      ".docs-material-colorpalette-colorswatch"
    ]
  }
};
