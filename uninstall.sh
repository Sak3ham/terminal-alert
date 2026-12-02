#!/bin/bash
# terminal-alert uninstaller. Removes everything the installer added.
#
#   curl -fsSL https://terminal-alert.vercel.app/uninstall | bash
#
# Works on its own: it does not need ~/.terminal-alert or the terminal-alert
# command to still be there, so it also cleans up a half-removed install.

DIR="${TERMINAL_ALERT_HOME:-$HOME/.terminal-alert}"
SETTINGS="${CLAUDE_SETTINGS:-$HOME/.claude/settings.json}"
CLAUDE_MD="${CLAUDE_MD:-$HOME/.claude/CLAUDE.md}"

bold() { printf '\033[1m%s\033[0m\n' "$1"; }
removed=""

# ---- hooks in Claude Code's settings.json ----------------------------------
# Drops every hook whose command runs $DIR/alert.sh, and any group or list left
# empty. Everything else in the file is written back unchanged, after a backup.
if [ -f "$SETTINGS" ] && grep -q "$DIR/alert.sh" "$SETTINGS"; then
  js=$(mktemp)
  cat > "$js" <<'JS'
ObjC.import("Foundation");
function run(argv) {
  var path = argv[0], script = argv[1];
  var raw = ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null));
  var settings;
  try { settings = JSON.parse(raw); }
  catch (e) { throw new Error(path + " is not valid JSON, so it was left untouched."); }
  var hooks = settings.hooks || {};
  Object.keys(hooks).forEach(function (name) {
    if (!Array.isArray(hooks[name])) return;
    hooks[name] = hooks[name].filter(function (group) {
      if (!group || !Array.isArray(group.hooks)) return true;
      var before = group.hooks.length;
      group.hooks = group.hooks.filter(function (h) {
        return !(h && typeof h.command === "string" && h.command.indexOf(script) !== -1);
      });
      return group.hooks.length > 0 || before === 0;
    });
    if (hooks[name].length === 0) delete hooks[name];
  });
  if (settings.hooks && Object.keys(settings.hooks).length === 0) delete settings.hooks;
  $(raw).writeToFileAtomicallyEncodingError(path + ".terminal-alert-backup", true, $.NSUTF8StringEncoding, null);
  if (!$(JSON.stringify(settings, null, 2) + "\n").writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null)) {
    throw new Error("Could not write " + path);
  }
  return "ok";
}
JS
  if osascript -l JavaScript "$js" "$SETTINGS" "$DIR/alert.sh" > /dev/null; then
    removed="$removed\n  alert hooks in $SETTINGS"
  else
    echo "Could not update $SETTINGS. Remove the hooks that mention terminal-alert by hand." >&2
  fi
  rm -f "$js"
fi

# ---- the ask-first rule, if the installer added it --------------------------
if grep -q 'terminal-alert:ask-first' "$CLAUDE_MD" 2>/dev/null; then
  sed -i '' '/<!-- terminal-alert:ask-first -->/,/<!-- \/terminal-alert:ask-first -->/d' "$CLAUDE_MD"
  removed="$removed\n  ask-first rule in $CLAUDE_MD"
fi

# ---- the command and the files ---------------------------------------------
if [ -L "$HOME/.local/bin/terminal-alert" ] || [ -e "$HOME/.local/bin/terminal-alert" ]; then
  rm -f "$HOME/.local/bin/terminal-alert"
  removed="$removed\n  the terminal-alert command"
fi
if [ -d "$DIR" ]; then
  rm -rf "$DIR"
  removed="$removed\n  $DIR (script, sounds, settings)"
fi

echo
if [ -z "$removed" ]; then
  bold "terminal-alert is not installed. Nothing to remove."
else
  bold "terminal-alert is gone."
  printf "Removed:$removed\n"
  echo
  echo "Restart Claude Code to stop any alerts in sessions already open."
fi
