# Styx

Perpetuals on Elysium at up to 1000x, traded against a house vault, priced by Hyperliquid and settled
in USDC. The coin is `$STYX`. The site is [styxperps.online](https://styxperps.online), and the project
posts on X as [@Styx_perps](https://x.com/Styx_perps).

**Status: live on Elysium mainnet (chain 99901) since 7 December 2026.** The contracts have not been
audited by an outside firm. Leverage this high usually ends in liquidation; read the risks below before
you trade.

## How it works

- **Trading.** Deposit USDC, or pay in HYPE and it is swapped to USDC on the way in. Open a long or a
  short with up to 1000x leverage. The exchange's relayer fills orders a moment after they are placed,
  at Hyperliquid's price signed by the exchange's price signer; the contract checks every signed price.
- **The house.** The vault is the other side of every trade. Losses stay in it and pay the winners. When
  it holds too little, unpaid profit waits in a first-in, first-out queue and is paid as new losses
  arrive. Margin is never queued, only profit.
- **Fees.** 2% of the profit on a win, 2% of the loss on a loss. Half goes to `$STYX` stakers in USDC,
  streamed over 24 hours. Of the other half, 30% funds the hourly jackpot and the rest goes to the team.
- **Loss rewards.** A losing trade earns `$STYX` from a separate reserve (`LossMining`). The reserve has
  no owner and no withdrawal: coin sent to it can only go to losing traders. It started empty and is
  topped up by plain `$STYX` transfers. About half of whatever it holds is paid out by $5M of losses.
- **Obol Jackpot.** Every lost dollar is a ticket. Each hour one ticket wins the pot, in USDC, drawn
  from an Elysium block hash that nobody knows when the round closes.
- **Staking.** Stake `$STYX` for 50% of every exchange fee, plus vault cash above its $5M cap. No lockup.

## The coin

`$STYX` launched on [Montra](https://montramarkets.xyz) with a fixed supply of 1 billion, the whole
supply in a Uniswap v4 pool against HYPE with the launch liquidity locked for good. The project holds no
allocation. Trades of the coin itself pay Montra's 3% fee.

## Contracts on Elysium

| Contract | Address |
| --- | --- |
| Exchange | [`0x273D077d34BA3e6e17571ff6Fc8f2dCeC1fC02D9`](https://elysium.kinetiq.xyz/address/0x273D077d34BA3e6e17571ff6Fc8f2dCeC1fC02D9) |
| $STYX | [`0x8CAd7de14BF734B4E955d9AFFe59a4Fd2166763E`](https://elysium.kinetiq.xyz/address/0x8CAd7de14BF734B4E955d9AFFe59a4Fd2166763E) |
| Loss rewards (LossMining) | [`0x185E89D084088aC0E9C8b861bF7587FDA9995344`](https://elysium.kinetiq.xyz/address/0x185E89D084088aC0E9C8b861bF7587FDA9995344) |
| Staking | [`0x772B5aCd656f404fa0467E10738de098C4C369Ca`](https://elysium.kinetiq.xyz/address/0x772B5aCd656f404fa0467E10738de098C4C369Ca) |
| Obol Jackpot | [`0x62914f8cab6a61613c3912870fDFc016B2399f77`](https://elysium.kinetiq.xyz/address/0x62914f8cab6a61613c3912870fDFc016B2399f77) |
| HYPE deposits | [`0xBd2c0Cf6Af4b6Dc979e4d68827Fb1a71698E7b30`](https://elysium.kinetiq.xyz/address/0xBd2c0Cf6Af4b6Dc979e4d68827Fb1a71698E7b30) |
| USDC deposits | [`0x0cAcD94b628C476AB193FC5dca817B6814FAD012`](https://elysium.kinetiq.xyz/address/0x0cAcD94b628C476AB193FC5dca817B6814FAD012) |
| Price oracle | [`0x862b75B83C4C898a80273941Ae4ab25c757ebeee`](https://elysium.kinetiq.xyz/address/0x862b75B83C4C898a80273941Ae4ab25c757ebeee) |
| Upgrade controller | [`0x2f5468ECdF85C8f0C6e8A6B199B84e0CCFEaDA79`](https://elysium.kinetiq.xyz/address/0x2f5468ECdF85C8f0C6e8A6B199B84e0CCFEaDA79) |

The full record, with every helper contract, is in [`deployments/`](deployments/) (`99901*.json`).

## Who can do what

- **Owner** sets market caps, depth, minimum trade sizes, operators, the price signer and the fee
  recipient, and attaches the reward contracts once.
- **Upgrade owner** can replace the exchange's code through the upgrade controller. This is the largest
  trust assumption in the system.
- **Guardian** can stop new positions or retire a market. Retired positions settle at a frozen price.
- **Operators** (the relayer) fill orders, closes and liquidations at signed prices. They cannot move
  funds anywhere but where the contract allows.

## Risks

- At 500x to 1,000x, a move of 0.1% to 0.2% against a position liquidates it.
- Winnings can wait in the payout queue for a long time, or never be paid.
- Orders, closes and payouts depend on the relayer, the price signer and Hyperliquid's data.
- The exchange is upgradeable and has no outside audit. A bug or a stolen key can lose funds.
- `$STYX` can fall to nothing; a loss reward is not a refund.
- Leveraged derivatives are restricted or banned in many countries.

## Layout

```
src/        Solidity: exchange, vault, oracle, loss rewards, staking, jackpot, deposits
script/     Foundry deployment scripts
test/       Foundry tests, including Elysium fork tests
relayer/    Node: order intake, keeper, indexer, price signer, API
edge/       Cloudflare Worker in front of the relayer
web/        The site (React, Vite)
tools/      Deployment, launch and maintenance scripts
```

## Run it locally

Needs [Foundry](https://getfoundry.sh) and Node 22.

```
forge install                         # libraries pinned in foundry.lock
forge build
forge test
npm --prefix relayer ci && npm --prefix web ci
node --test web/test/*.test.mjs
node --test relayer/test/*.test.mjs
```

`ELYSIUM_RPC_URL=https://rpc.elysium.kinetiq.xyz forge test --match-contract Fork` runs the tests
against a copy of Elysium. `bash tools/rehearse-elysium.sh` runs the whole launch on a local fork.

## Security

See [SECURITY.md](SECURITY.md) to report a vulnerability.

## License

MIT. See [LICENSE](LICENSE).
