# Deployments

`script/Deploy.s.sol` writes one record here per chain it deploys to, named by chain id. The server reads it to find the token and the vault, and its indexer starts reading the chain at `startBlock`.

| File | Chain | Kept in Git |
|---|---|---|
| `31337.json` | a local Anvil chain | no: it is gone when Anvil stops |
| `46630.json` | Robinhood Chain Testnet | yes, once milestone 10b deploys there |

A record holds only public facts: addresses, roles, limits and block numbers. It never holds a key.
