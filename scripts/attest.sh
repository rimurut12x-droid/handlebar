#!/usr/bin/env bash
# Attest one "link <address>" issue. Run by .github/workflows/attest.yml.
# Inputs come from env vars only; see the workflow for the list.
set -euo pipefail

PKG="gno.land/r/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handlebar"
REALM_URL_PATH="/r/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handlebar"
GNOKEY="${GNOKEY:-gnokey}"

comment() { # $1 = markdown body; posts on the issue
  jq -n --arg body "$1" '{body: $body}' |
    curl -fsS -X POST -H "Authorization: Bearer $GITHUB_TOKEN" \
      -H "Accept: application/vnd.github+json" \
      "https://api.github.com/repos/$REPO/issues/$ISSUE_NUMBER/comments" -d @- >/dev/null
}

close_issue() { # $1 = completed | not_planned
  jq -n --arg r "$1" '{state: "closed", state_reason: $r}' |
    curl -fsS -X PATCH -H "Authorization: Bearer $GITHUB_TOKEN" \
      -H "Accept: application/vnd.github+json" \
      "https://api.github.com/repos/$REPO/issues/$ISSUE_NUMBER" -d @- >/dev/null
}

fail() { # $1 = message for the user
  echo "::warning::$1"
  comment "$1"
  close_issue not_planned
  exit 0
}

# 1. Validate untrusted input.
if [[ ! "$ISSUE_TITLE" =~ ^link[[:space:]]+(g1[02-9ac-hj-np-z]{38})[[:space:]]*$ ]]; then
  fail "Title must be exactly \`link <your g1 address>\`."
fi
ADDR="${BASH_REMATCH[1]}"

if [[ "$AUTHOR_TYPE" != "User" ]]; then
  fail "Only personal GitHub accounts can be linked."
fi
if [[ ! "$AUTHOR_ID" =~ ^[0-9]{1,20}$ ]]; then
  fail "Unexpected GitHub user id."
fi
LOGIN="$(printf '%s' "$AUTHOR_LOGIN" | tr '[:upper:]' '[:lower:]')"
if [[ ! "$LOGIN" =~ ^[a-z0-9-]{1,39}$ ]]; then
  fail "Unexpected GitHub login."
fi
HANDLE="$LOGIN@github"
HANDLE_PAGE="$GNOWEB$REALM_URL_PATH:github/$LOGIN"

# 2. The address must have claimed this handle on-chain first.
q="$("$GNOKEY" query vm/qeval -remote "$GNO_REMOTE" \
  -data "$PKG.HasOpenClaim(\"$HANDLE\", \"$ADDR\")" 2>&1 || true)"
if ! grep -q "(true bool)" <<<"$q"; then
  fail "No open claim from \`$ADDR\` for \`$HANDLE\`. Sign [Claim]($GNOWEB$REALM_URL_PATH\$help&func=Claim&id=$HANDLE) with that address first, then reopen this issue."
fi

# 3. Sign Attest with the attester key.
home="$(mktemp -d)"
trap 'rm -rf "${home:?}"' EXIT
pass="$(openssl rand -hex 16)"
# Collapse whitespace: a pasted secret often ends with a newline, which
# gnokey would read as the password.
mnemonic="$(printf '%s' "$ATTESTER_MNEMONIC" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')"
printf '%s\n%s\n%s\n' "$mnemonic" "$pass" "$pass" |
  "$GNOKEY" add --recover -insecure-password-stdin -home "$home" attester >/dev/null 2>&1 || true
unset mnemonic
att="$("$GNOKEY" list -home "$home" 2>/dev/null | grep -o 'g1[02-9ac-hj-np-z]\{38\}' | head -1 || true)"
if [[ -z "$att" ]]; then
  comment "The attester key could not be loaded. A maintainer needs to check the \`ATTESTER_MNEMONIC\` secret."
  exit 1
fi
echo "attester: $att"

out="$(printf '%s\n' "$pass" | "$GNOKEY" maketx call \
  -pkgpath "$PKG" -func Attest \
  -args "$HANDLE" -args "$ADDR" -args "$AUTHOR_ID" -args "$ISSUE_URL" \
  -gas-fee 2000000ugnot -gas-wanted 20000000 \
  -broadcast -chainid "$GNO_CHAIN_ID" -remote "$GNO_REMOTE" \
  -insecure-password-stdin -home "$home" attester 2>&1)" || {
  echo "$out" | tail -20
  why="$(grep -m1 -E 'Msg Traces|panic|error' -A1 <<<"$out" | tail -1 | cut -c1-300 || true)"
  comment "The attestation transaction failed: \`${why:-unknown error}\`. Reopen this issue to retry."
  exit 1
}
hash="$(sed -n 's/^TX HASH:[[:space:]]*//p' <<<"$out" | head -1)"
echo "$out" | tail -8

# 4. Tell the user.
comment "Linked \`$HANDLE\` to \`$ADDR\` on \`$GNO_CHAIN_ID\` (tx \`${hash:-unknown}\`).

See it here: $HANDLE_PAGE"
close_issue completed
