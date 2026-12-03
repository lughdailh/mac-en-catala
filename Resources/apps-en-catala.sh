#!/bin/bash
# macOS: inventari i ajust d'idioma per app; no toca la configuració global.
set -u
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
mode=${1:---report}
[ "$#" -eq 0 ] || shift
fail() { printf '%s\n' "$*" >&2; exit 1; }
case "$mode" in
  --report|--apply) ;;
  --restore) [ "$#" -eq 1 ] || fail "Ús: bash $0 --restore /ruta/a/la/copia.tsv";;
  *) fail "Ús: bash $0 [--report | --apply [ID…] | --restore FITXER]";;
esac
[ "$(uname -s)" = Darwin ] || fail "Aquest script només funciona al Mac."
[ "$(id -u)" -ne 0 ] || fail "Executa'l com a usuari normal, sense sudo."

allowed_id() {
  [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9.-]+$ ]] || return 1
  case "$1" in
    com.apple.systempreferences|com.apple.SystemSettings|com.apple.finder|com.apple.dock|com.apple.SystemUIServer|com.apple.controlcenter|com.apple.loginwindow|com.apple.Siri*|com.apple.siri*|com.apple.campo|com.apple.FinalCut|com.apple.GenerativePlaygroundApp|com.apple.apps.launcher|com.apple.exposelauncher|com.apple.screenshot.launcher|com.apple.backup.launcher|NSGlobalDomain|AppleGlobalDomain|.GlobalPreferences) return 1;;
  esac
}

if [ "$mode" = --restore ]; then
  [ -f "$1" ] || fail "No trobo la còpia: $1"
  IFS= read -r header < "$1"
  [ "$header" = "mac-en-catala-apps-v1" ] || fail "No és una còpia creada per aquest script."
  errors=0
  while IFS=$'\t' read -r id present encoded; do
    allowed_id "$id" || { errors=1; continue; }
    [ "$present" = absent ] && [[ "$encoded" =~ ^ca([_-][[:alnum:]@_-]+)?$ ]] || { errors=1; continue; }
    if current=$(defaults read "$id" AppleLanguages 2>/dev/null); then
      simplified=$(printf '%s' "$current" | tr -d ' "[:space:]')
      if [ "$simplified" = "($encoded)" ]; then
        defaults delete "$id" AppleLanguages || errors=1
      else
        printf 'S’ha conservat una preferència posterior: %s\n' "$id" >&2
        errors=1
      fi
    fi
  done < <(tail -n +2 "$1")
  [ "$errors" -eq 0 ] || fail "La restauració no s'ha completat."
  printf 'Preferències restaurades. Torna a obrir les aplicacions afectades.\n'
  exit 0
fi
requested=("$@")
seen=$(mktemp -d "${TMPDIR:-/tmp}/apps-cat-seen.XXXXXX") || exit 1
trap 'rm -rf -- "$seen"' EXIT
roots=(/System/Applications /Applications)
[ ! -d "$HOME/Applications" ] || roots+=("$HOME/Applications")
: > "$seen/plan"
scanned=0; supported=0; changed=0; errors=0
while IFS= read -r -d '' app; do
  plist="$app/Contents/Info.plist"
  id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist" 2>/dev/null) || continue
  allowed_id "$id" || continue
  bundle_type=$(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$plist" 2>/dev/null)
  [ "$bundle_type" = APPL ] || continue
  [ ! -e "$seen/$id" ] || continue
  : > "$seen/$id"
  scanned=$((scanned+1))
  probe=$(find "$app/Contents/Resources" -maxdepth 1 -type d \( -name 'ca.lproj' -o -name 'ca-*.lproj' -o -name 'ca_*.lproj' -o -name 'Catalan.lproj' \) -print -quit 2>/dev/null)
  if [ -z "$probe" ]; then
    /usr/libexec/PlistBuddy -c 'Print :CFBundleLocalizations' "$plist" 2>/dev/null |
      grep -Eq '^[[:space:]]+(ca([-_][A-Za-z0-9]+)*|Catalan)[[:space:]]*$' || continue
  fi
  supported=$((supported+1))
  language=ca
  case "${probe##*/}" in ca-*|ca_*) language=${probe##*/}; language=${language%.lproj};; esac
  if [ "$#" -gt 0 ]; then
    matched=0
    for wanted in "${requested[@]}"; do [ "$wanted" != "$id" ] || matched=1; done
    [ "$matched" -eq 1 ] || continue
    : > "$seen/wanted.$id"
  fi
  if old=$(defaults read "$id" AppleLanguages 2>/dev/null); then
    first=$(printf '%s\n' "$old" | sed -n '2{s/[[:space:]",]//g;p;}')
    case "$first" in ca|ca-*|ca_*) status='Ja en català';; *) status='Conserva l’ajust existent';; esac
  else
    status='Candidata a canviar'
    printf '%s\t%s\t%s\n' "$id" "$language" "${app##*/}" >> "$seen/plan"
  fi
  printf '%s\t%s\t%s\n' "${app##*/}" "$id" "$status"
done < <(find "${roots[@]}" -type d -name '*.app' -prune -print0)
for wanted in "$@"; do
  if ! allowed_id "$wanted" || [ ! -f "$seen/wanted.$wanted" ]; then
    fail "App no compatible o no trobada: $wanted. No s’ha escrit cap preferència."
  fi
done
if [ "$mode" = --apply ]; then
  backup_dir="$HOME/Library/Application Support/Mac en català/Beta/Aplicacions"
  mkdir -p "$backup_dir" || fail "No es pot crear la carpeta de còpies."
  backup=$(mktemp "$backup_dir/idioma.XXXXXX") || fail "No es pot crear la còpia."
  printf 'mac-en-catala-apps-v1\n' > "$backup" || fail "No es pot iniciar la còpia."
fi

if [ "$mode" = --apply ]; then
  while IFS=$'\t' read -r id language app_name; do
    if defaults read "$id" AppleLanguages >/dev/null 2>&1; then
      printf 'Es conserva un ajust afegit després de l’inventari: %s\n' "$id"
      continue
    fi
    printf '%s\tabsent\t%s\n' "$id" "$language" >> "$backup" || fail "No es pot escriure la còpia."
  if defaults write "$id" AppleLanguages -array "$language" &&
    defaults read "$id" AppleLanguages 2>/dev/null | grep -Eq "^[[:space:]]+\"?$language\"?,?$"; then
    changed=$((changed+1))
    printf 'Ajust guardat: %s (%s)\n' "$app_name" "$id"
  else
    printf 'No s’ha pogut verificar: %s\n' "$id" >&2
    errors=1
  fi

  done < "$seen/plan"
fi

printf '%s apps revisades; %s amb català detectat.\n' "$scanned" "$supported"
if [ "$mode" = --apply ]; then
  printf '%s ajustos canviats. No s’ha tancat cap app.\nCòpia per desfer: %s\n' "$changed" "$backup"
fi
exit "$errors"
