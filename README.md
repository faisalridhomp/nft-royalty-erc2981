# nft-royalty-erc2981

A minimal ERC-721 NFT with EIP-2981 royalty signalling and ERC-165 interface
detection, written from scratch in Solidity with Foundry. No external
dependencies — not even forge-std (the tests declare the few cheatcodes
they use themselves).

## What's inside

`src/RoyaltyNFT.sol`:

- **ERC-721 core** — sequential token ids starting at 1, `mint`,
  `ownerOf`, `balanceOf`, `approve`, `transferFrom`. Approvals are cleared
  on transfer, as the standard requires.
- **EIP-2981** — `royaltyInfo(tokenId, salePrice)` returns
  `(receiver, salePrice * feeBps / 10_000)`. One collection-wide rate
  (basis points, so 500 = 5%), set at deployment and adjustable by the
  contract owner via `setRoyalty`. Fees above 100% are rejected.
- **ERC-165** — `supportsInterface` returns true for ERC-165
  (`0x01ffc9a7`), ERC-721 (`0x80ac58cd`) and ERC-2981 (`0x2a55205a`),
  false for `0xffffffff` and anything unknown.

One thing worth knowing about EIP-2981: it only *signals* the royalty.
Nothing on-chain forces a marketplace to pay it — that's how the standard
is designed, and this contract doesn't pretend otherwise.

## Run it

```bash
forge test        # 16 tests
forge test -vv    # with logs/gas
```

Requires Foundry. Solidity 0.8.26 is pinned in `foundry.toml`.

## Test results

Verified locally with forge 1.9.0:

```
Ran 1 test suite: 16 tests passed, 0 failed, 0 skipped
```

Coverage includes minting/ownership, owner and approved transfers (including
that a stale approval can't move a token twice), unauthorized transfers,
royalty math (5% of 10 ether, floor rounding on odd wei amounts, a fuzz test
that the royalty never exceeds the sale price), royalty updates and who may
make them, and the ERC-165 interface ids.

## Limitations — read before copying

- **Not audited. Learning/portfolio code, not production code.**
- Not a complete ERC-721: no `safeTransferFrom` receiver check (tokens can
  be sent to contracts that can't handle them), no operator approvals
  (`setApprovalForAll`), no enumeration, no metadata/`tokenURI`.
- `mint` is permissionless and free by design here; a real collection would
  gate or price it.
- Royalty is collection-wide, not per-token.
