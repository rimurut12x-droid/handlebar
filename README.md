# Handlebar

**Your GitHub account, linked to your Gno address.** One link, verified by both sides, readable by every realm.

Live on gno.land testnet `onyx-1`:

- Realm: [`gno.land/r/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handlebar`](https://onyx.testnets.gno.land/r/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handlebar)
- Package: [`gno.land/p/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handle`](https://onyx.testnets.gno.land/p/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handle)

## Why

On gno.land an author, a voter or a tipper is a `g1…` address. People know each other by their GitHub, X or Discord names. gno.land issue [#4937](https://github.com/gnolang/gno/issues/4937) asks for exactly this: handles like `kouteki@github` bound to an address, unique, deterministic, linkable and unlinkable. The older `r/gnoland/ghverify` example needs an oracle agent that nobody runs, and it is not deployed on onyx-1 or mainnet.

Handlebar is a working version you can use today:

- `Resolve("alice@github")` returns the address. `Display(addr)` returns `alice@github`, or the address if there is no link.
- Both sides consent. The address signs a claim. The GitHub account proves itself by opening an issue, which GitHub authenticates.
- No server. The attester is a public GitHub Action in this repo; its log for every link is public.
- The attester cannot act alone. It can only confirm a claim the address made itself, within ~7 days.
- Every link stores GitHub's numeric user id and a proof URL, so a renamed or recycled login is detectable and anyone can re-check a link.

## Link your GitHub (about one minute)

1. Open the [realm page](https://onyx.testnets.gno.land/r/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handlebar), click **Claim a handle**, enter `yourname@github`, and sign with Adena. Or use gnokey:

   ```bash
   gnokey maketx call -pkgpath gno.land/r/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handlebar \
     -func Claim -args "yourname@github" \
     -gas-fee 1000000ugnot -gas-wanted 20000000 -broadcast \
     -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 YOURKEY
   ```

2. Open your handle page (`…/handlebar:github/yourname`) and click **open the link issue**. It opens an issue in this repo titled `link <your address>`. Submit it while signed in as `yourname`.
3. The `attest` workflow checks your claim, signs `Attest`, comments with the transaction hash and closes the issue. Your page now shows a verified card.

To remove a link, call `Unlink("yourname@github")` from the linked address.

## Use it from your realm

```go
import "gno.land/r/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handlebar"

addr := handlebar.Resolve("alice@github")   // address("") if not linked
h := handlebar.HandleOf(addr, "github")     // "alice@github" or ""
all := handlebar.HandlesOf(addr)            // every linked handle
label := handlebar.Display(addr)            // best label for a list or a board
link, ok := handlebar.GetLink("alice@github") // ExtID, Proof, Attester, Height
```

Only parsing? Import the stateless package instead:

```go
import "gno.land/p/g1vullr422ajvfc66erg77fg0hez8txrmgdvz92z/handle"

h, err := handle.Parse(" @Alice@GitHub ") // h.String() == "alice@github"
```

`handle` knows the name rules of `github`, `x` and `discord`, and normalization is idempotent: the same account always gives the same string.

## How it works

```
address owner                    realm                         GitHub + Action (attester)
     |  Claim("alice@github")      |                                  |
     |---------------------------->| open claim (addr, handle, height)|
     |  opens issue "link g1…" as alice ----------------------------->| GitHub authenticates author
     |                             |<---- HasOpenClaim? (query) ------|
     |                             |<---- Attest(handle, addr, id, proof URL) -- signed by attester key
     |                             | link stored, claim consumed      |
     |                             |------ Linked event ------------->| comment + close issue
```

Rules enforced by the realm:

| Rule | Why |
|---|---|
| `Attest` needs an open claim from that exact address | the attester can never bind an address that did not ask |
| Claims expire after `ClaimTTL` = 168,000 blocks (~7 days) | stale claims cannot be finished later |
| Attesters are per provider; only the admin adds them | a GitHub attester cannot attest X handles |
| One handle per provider per address; newest proof of a handle wins | `Resolve` and `HandleOf` always have one answer |
| Proof must be an `https://` URL, external id ≤ 32 chars | no script links rendered on the page |
| `Revoke` by the provider's attester or the admin | removes links to deleted accounts |

Events: `Claimed`, `ClaimCancelled`, `Linked`, `Unlinked`, `Revoked`, `AttesterAdded`, `AttesterRemoved`.

## Trust model

- The attester key lives only in this repo's Actions secrets. It can confirm or revoke links but cannot create a link without the address's own claim.
- The workflow treats the issue title as untrusted: it reaches the script only through an environment variable and must match `^link g1[bech32]{38}$`. Bot accounts are rejected.
- What you trust: GitHub's authentication of the issue author, and the integrity of this workflow. Both are public and auditable.
- Adding X or Discord needs only a new attester for that provider. The realm and package already accept those handles.

## Repository layout

```
gno/p/handle/          stateless parsing and validation package (+ tests)
gno/r/handlebar/       the realm: claims, links, attesters, read API, gnoweb pages (+ tests)
.github/workflows/     attest.yml, the GitHub attester
scripts/attest.sh      what the workflow runs
```

## Develop

Requires Go and the gno toolchain at the version onyx-1 runs (`v1.8.0-rc.1`).

```bash
git clone --depth 1 --branch v1.8.0-rc.1 https://github.com/gnolang/gno.git
(cd gno && go install ./gnovm/cmd/gno ./gno.land/cmd/gnokey)
cd gno && export GNOROOT=$PWD && cd -
cd handlebar/gno && gno test ./...
```

## Deploy your own

1. Change the address in the two `gnomod.toml` files, `realmPath`, the admin address and `GitHubVerifyRepo`.
2. `gnokey maketx addpkg` the package, then the realm (`-gas-wanted 20000000` was enough).
3. Call `AddAttester("github", <attester address>)` from the admin key.
4. Put the attester mnemonic in the repo secret `ATTESTER_MNEMONIC`.

## License

MIT
