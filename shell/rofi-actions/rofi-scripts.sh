#!/usr/bin/env bash
# NukaOS Rofi Scripts, CLI Tools & Inline Math Provider (`scripts` mode)
# - Discovers executable scripts in ~/.local/bin, ~/.config/nuka/scripts, ~/scripts, ~/bin
# - Exposes first-party /usr/bin/nuka-* utilities
# - Supports instant inline calculation (`= 1920 / 16`) and quick command (`> <cmd>`)
set -euo pipefail

if [[ $# -eq 0 ]]; then
  shopt -s nullglob
  declare -A seen=()

  # 1. User executable scripts (highest priority)
  for dir in "${HOME}/.config/nuka/scripts" "${HOME}/.local/bin" "${HOME}/scripts" "${HOME}/bin"; do
    [[ -d "${dir}" ]] || continue
    for f in "${dir}"/*; do
      [[ -f "${f}" && -x "${f}" ]] || continue
      name="$(basename "${f}")"
      [[ -n "${seen[${name}]:-}" ]] && continue
      seen["${name}"]=1
      short_dir="${dir/#$HOME/\~}"
      printf '%s  [%s]\0icon\x1fnuka-terminal\x1finfo\x1f%s\n' "${name}" "${short_dir}" "${f}"
    done
  done

  # 2. First-party NukaOS system & workstation tools
  for f in /usr/bin/nuka-*; do
    [[ -f "${f}" && -x "${f}" ]] || continue
    name="$(basename "${f}")"
    [[ -n "${seen[${name}]:-}" ]] && continue
    seen["${name}"]=1
    icon="nuka-terminal"
    case "${name}" in
      *files*) icon="nuka-files" ;;
      *mail*) icon="nuka-mail" ;;
      *player*) icon="nuka-player" ;;
      *settings*|*theme*|*proxy*) icon="nuka-settings" ;;
      *ai*|*oobe*) icon="nuka-oobe" ;;
    esac
    printf '%s  [NukaOS]\0icon\x1f%s\x1finfo\x1f%s\n' "${name}" "${icon}" "${f}"
  done
  exit 0
fi

INPUT="$1"
INFO_PATH="${ROFI_INFO:-}"

# Inline calculator: `= 2560 * 1440` -> copy result & show notification
if [[ "${INPUT}" == =* ]]; then
  EXPR="${INPUT#=}"
  RESULT="$(python3 - "${EXPR}" <<'PY' 2>/dev/null || true
import ast, math, operator, sys
expr = sys.argv[1].strip()
ops = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul, ast.Div: operator.truediv,
       ast.FloorDiv: operator.floordiv, ast.Mod: operator.mod, ast.Pow: operator.pow, ast.USub: operator.neg, ast.UAdd: operator.pos}
def ev(node):
    if isinstance(node, ast.Expression): return ev(node.body)
    if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)): return node.value
    if isinstance(node, ast.BinOp) and type(node.op) in ops: return ops[type(node.op)](ev(node.left), ev(node.right))
    if isinstance(node, ast.UnaryOp) and type(node.op) in ops: return ops[type(node.op)](ev(node.operand))
    if isinstance(node, ast.Name) and node.id in ("pi", "e"): return getattr(math, node.id)
    raise ValueError("unsupported")
val = ev(ast.parse(expr, mode="eval"))
print(int(val) if isinstance(val, float) and val.is_integer() else round(val, 6))
PY
)"
  if [[ -n "${RESULT}" ]]; then
    command -v wl-copy >/dev/null 2>&1 && printf '%s' "${RESULT}" | wl-copy || true
    command -v notify-send >/dev/null 2>&1 && notify-send -a "Calculator" "${EXPR} = ${RESULT}" "Copied to clipboard" || true
  fi
  exit 0
fi

# Direct shell command: `> <cmd>`
if [[ "${INPUT}" == \>* ]]; then
  CMD="${INPUT#>}"
  coproc ( ghostty -e bash -lc "${CMD}; echo; read -n1 -r -p 'Press any key to close...'" >/dev/null 2>&1 )
  exit 0
fi

TARGET="${INFO_PATH:-${INPUT%%  *}}"
if [[ -z "${TARGET}" ]]; then
  exit 0
fi

case "$(basename "${TARGET}")" in
  *-gui|nuka-ai-drawer|nuka-shot|nuka-shot-bar|nuka-quicklook|nuka-cheatsheet|nuka-wallpaper-sync|nuka-osd)
    coproc ( "${TARGET}" >/dev/null 2>&1 )
    ;;
  *)
    coproc ( ghostty --title="$(basename "${TARGET}")" -e bash -lc "\"${TARGET}\"; echo; read -n1 -r -p 'Press any key to close...'" >/dev/null 2>&1 )
    ;;
esac
