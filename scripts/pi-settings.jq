# Only shared preferences are managed. Keep Pi's device state and extra packages.
.[0] as $defaults | (.[1] // {}) as $local |
if ($defaults | keys - ["$schema", "packages", "defaultProvider", "defaultModel", "enabledModels", "defaultTools", "theme"]) != []
then error("Unexpected key in scripts/pi-settings.json; keep private settings local")
else $local + $defaults |
  # Retire the old Claude provider on machines that already installed it.
  .packages = ($defaults.packages + (($local.packages // []) - $defaults.packages
    - ["https://github.com/earendil-works/pi-claude-code"]))
end
